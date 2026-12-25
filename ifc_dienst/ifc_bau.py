# -*- coding: utf-8 -*-
"""Gebaeude umbauen: Waende verschieben, dicker/laenger machen, zeichnen, loeschen; Tueren, Fenster und Durchgaenge anlegen, aendern, loeschen.

Grundgedanke: Bewegt sich eine Wandflaeche, bewegen sich die Raumkanten und die anstossenden Waende an dieser Flaeche mit.
Alles laeuft ueber den Grundriss (rechtwinklig). Daraus entstehen die Koerper neu; unter Dachschraegen folgt die Oberkante der Schraege."""
import datetime, math, re
import ifcopenshell.api, ifcopenshell.geom
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

api = ifcopenshell.api.run
def stock_von(e):
    """Geschoss eines Bauteils; Moebel anderer Programme stehen oft in einem Raum statt im Geschoss"""
    c = U.get_container(e)
    while c is not None and c.is_a('IfcSpace'): c = U.get_aggregate(c)
    return c
TOL = 0.04            # so weit darf eine Raumkante vor der Wand liegen (Putz, Messfehler)
SEITE = {'N': 'Nord', 'S': 'Süd', 'O': 'Ost', 'W': 'West'}
WANDART = {'massiv': ('Kalksandstein', 'Mauerwerk'), 'leichtbau': ('Leichtbau', 'Leichtbau'), 'holz': ('Holz', 'Holz')}
def _fehler(*a, **k):
    from ifc_kern import Fehler
    return Fehler(*a, **k)
def _zahl(*a):
    from ifc_kern import zahl
    return zahl(*a)
def _k(v): return f'{v:.2f}'.replace('.', ',')
def _teile(g): return [g] if g.geom_type == 'Polygon' else [p for q in getattr(g, 'geoms', ()) for p in _teile(q)]
def _ring(p): return [tuple(c) for c in orient(p, 1.0).exterior.coords[:-1]]

def glaetten(p, stufe=0.03):
    """Rechtwinkligen Umriss saeubern: Punkte auf Geraden weg, kleine Stufen angleichen"""
    r = _ring(p)
    for _ in range(200):
        n = len(r); weg = None
        if n < 4: return None
        for i in range(n):
            a, b, c = r[i - 1], r[i], r[(i + 1) % n]
            if math.dist(a, b) < 1e-5 or abs((b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])) < 1e-7 * max(1, math.dist(a, c)): weg = i; break
        if weg is not None: r.pop(weg); continue
        for i in range(n):
            a, b, c, d = r[i - 1], r[i], r[(i + 1) % n], r[(i + 2) % n]
            if math.dist(b, c) < stufe and n > 4:
                ax = 0 if abs(b[0] - c[0]) > abs(b[1] - c[1]) else 1          # Stufe laeuft in Richtung ax
                gleich = (b[0] - a[0]) * (d[0] - c[0]) + (b[1] - a[1]) * (d[1] - c[1]) > 0
                if not gleich or abs((b if ax else a)[1 - ax] - (a if ax else b)[1 - ax]) < 0: continue
                var = []                                                       # kleinere Flaeche: der Raum ragt nie in eine Wand
                for z in (b[ax], c[ax]):
                    k = list(r)
                    for j in (i - 1, i, (i + 1) % n, (i + 2) % n): q = list(k[j]); q[ax] = z; k[j] = tuple(q)
                    var.append(k)
                r = min(var, key=lambda k: abs(Polygon(k).area))
                weg = i; break
        if weg is None: break
    g = Polygon(r)
    return orient(g, 1.0) if g.is_valid and g.area > 1e-4 else None

def kante_schieben(poly, ax, c, a, b, richtung, d, tol=TOL):
    """Kanten eines Umrisses, die auf der Flaeche ax = c zwischen a und b liegen und nach 'richtung' zeigen, um d verschieben.
    Reicht die Kante ueber die Flaeche hinaus, entsteht dort eine Stufe. Liefert (neuer Umriss, Treffer)"""
    r = _ring(poly); n = len(r); neu = []; schub = [0.0] * n; extra = {}; treffer = 0
    for i in range(n):
        p, q = r[i], r[(i + 1) % n]
        if abs(p[ax] - q[ax]) > 1e-4: continue
        nx = (q[1] - p[1], p[0] - q[0]); L = math.hypot(*nx)
        if L < 1e-6 or nx[ax] / L * richtung < 0.5 or abs(p[ax] - c) > tol: continue
        lo, hi = sorted((p[1 - ax], q[1 - ax])); l2, h2 = max(lo, a), min(hi, b)
        if h2 - l2 < 0.02: continue
        treffer += 1; vor, zur = (l2, h2) if p[1 - ax] < q[1 - ax] else (h2, l2)     # in Laufrichtung
        for j, z in ((i, vor), ((i + 1) % n, zur)):
            if abs(r[j][1 - ax] - z) <= tol: schub[j] = d
            else: extra.setdefault(i, []).append(z)
    for i in range(n):
        q = list(r[i]); q[ax] += schub[i]; neu.append(tuple(q))
        for z in extra.get(i, []):                                                     # Stufe: erst alt, dann verschoben (oder umgekehrt)
            alt = [0, 0]; alt[ax] = r[i][ax]; alt[1 - ax] = z; vs = list(alt); vs[ax] += d; neu += [tuple(vs), tuple(alt)] if schub[i] else [tuple(alt), tuple(vs)]
        if len(extra.get(i, [])) == 2:                                                 # Wand mitten in der Kante: alt, neu, neu, alt
            x, y = extra[i]; pt = lambda z, dd: tuple((r[i][ax] + dd if k == ax else z) for k in (0, 1)); neu = neu[:-4] + [pt(x, 0), pt(x, d), pt(y, d), pt(y, 0)]
    g = Polygon(neu)
    return (orient(g, 1.0) if g.is_valid else None), treffer


class Bau:
    # ---- Grundlagen
    def _voll(s, e):
        """Netz ohne Tuer- und Fensteroeffnungen"""
        if not hasattr(s, '_vn'): s._vn = {}
        if e.GlobalId not in s._vn:
            from ifc_kern import _einst, _netz
            st = _einst(); st.set('disable-opening-subtractions', True); s._vn[e.GlobalId] = _netz(e, st)
        return s._vn[e.GlobalId]
    def _umriss(s, e):
        """Grundriss eines Bauteils (auch aus mehreren Koerpern), Unterkante, Oberkante"""
        from ifc_kern import raumgrundriss
        if not hasattr(s, '_um'): s._um = {}
        if e.GlobalId in s._um: return s._um[e.GlobalId]
        v, f = s._voll(e)
        try: p, z = raumgrundriss(e, netz=(v, f))
        except ValueError: raise _fehler(f'{e.Name} hat keinen rechtwinkligen Grundriss und lässt sich hier nicht bearbeiten')
        s._um[e.GlobalId] = (p, z, float(v[:, 2].max())); return s._um[e.GlobalId]
    def _veraendert(s, *el):
        for e in el:
            g = e if isinstance(e, str) else e.GlobalId
            for c in ('_formen', '_vn', '_wn', '_um', '_gr'):
                if hasattr(s, c): getattr(s, c).pop(g, None); getattr(s, c).pop(g + '/s', None)
        s._raeume = None; s._sicht = None
    def _stock(s, e):
        c = stock_von(e) or U.get_aggregate(e)
        if not c or not c.is_a('IfcBuildingStorey'): raise _fehler(f'{e.Name} gehört zu keinem Geschoss')
        return c
    def _stockraeume(s, st): return [r for r in s.raeume.values() if r['geschoss'] == st.Name]
    def _bauteile(s, st, klassen): return [e for k in klassen for e in s.f.by_type(k) if e.Representation and getattr(stock_von(e), 'Name', None) == st.Name and not (k == 'IfcWall' and s._nur_ansicht(e))]

    def _decke(s, st):
        """Hoehenverlauf der Decke ueber y, wenn das Geschoss Dachschraegen hat, sonst None"""
        if s._daecher(st): return None                                       # selbst gezeichnetes Dach: _kappen schneidet
        pkt = {}; schraeg = False
        for r in s._stockraeume(st):
            v, f = s.netz(r['ifc']); t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); ob = (L > 1e-9) & (n[:, 2] > 0.05 * L)
            if ((n[ob, 2] / L[ob]) < 0.98).any(): schraeg = True
            for q in t[ob].reshape(-1, 3): y = round(float(q[1]), 3); pkt[y] = max(pkt.get(y, -9), float(q[2]))
        if not schraeg: return None
        ys = np.array(sorted(pkt)); return ys, np.array([pkt[y] for y in ys])

    def _loesung(s, poly, st, hoehe, z0):
        """Koerper zu einem Grundriss: [IfcExtrudedAreaSolid], lokal zum Geschoss (z = 0 ist OKFF)"""
        f = s.f; okff = float(st.Elevation); D = lambda *x: f.createIfcDirection(tuple(float(q) for q in x)); aus = []
        def profil(pts): c = [f.createIfcCartesianPoint((round(float(a), 5), round(float(b), 5))) for a, b in pts]; return f.createIfcArbitraryClosedProfileDef('AREA', None, f.createIfcPolyline(c + [c[0]]))
        H = s._decke(st); r = _ring(poly)
        if H is None: return s._kappen(st, poly, [f.createIfcExtrudedAreaSolid(profil(r), f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., float(z0 - okff))), None, None), D(0, 0, 1), float(hoehe))])
        ys, hs = H; xs = sorted({round(p[0], 5) for p in r})
        for x0, x1 in zip(xs, xs[1:]):
            if x1 - x0 < 1e-4: continue
            sch = LineString([((x0 + x1) / 2, -50), ((x0 + x1) / 2, 50)]).intersection(poly)
            for l in getattr(sch, 'geoms', [sch]):
                if l.is_empty or l.length < 1e-4: continue
                y0, y1 = sorted((l.coords[0][1], l.coords[-1][1])); yy = [y0, *[y for y in ys if y0 + 1e-4 < y < y1 - 1e-4], y1]; top = [min(float(np.interp(y, ys, hs)), z0 + hoehe) for y in yy]
                kn = []                                                     # Knick, wo die feste Hoehe die Schraege trifft
                for (ya, yb) in zip(yy, yy[1:]):
                    ha, hb = float(np.interp(ya, ys, hs)), float(np.interp(yb, ys, hs)); g = z0 + hoehe
                    if (ha - g) * (hb - g) < -1e-9: kn.append((ya + (yb - ya) * (g - ha) / (hb - ha), g))
                o = sorted([*zip(yy, top), *kn]); o = [(y, max(z, z0 + 0.001)) for y, z in o]
                q = [(y0, z0 - okff), (y1, z0 - okff)] + [(y, z - okff) for y, z in reversed(o)]
                aus.append(f.createIfcExtrudedAreaSolid(profil(q), f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((float(x0), 0., 0.)), D(1, 0, 0), D(0, 1, 0)), D(0, 0, 1), float(x1 - x0)))
        if not aus: raise _fehler('Daraus lässt sich kein Körper bilden')
        return aus

    def _koerper(s, e, st, soll, stil_von=None):
        """Darstellung ersetzen, Farbe behalten"""
        f = s.f; stil = None; q = stil_von or e
        if q.Representation:
            for i in q.Representation.Representations[0].Items:
                for y in f.get_inverse(i):
                    if y.is_a('IfcStyledItem') and y.Styles: stil = y.Styles
        alt = list(e.Representation.Representations[0].Items) if e.Representation else []
        if e.Representation: rep = e.Representation.Representations[0]; rep.Items = soll; rep.RepresentationType = 'Clipping' if soll[0].is_a('IfcBooleanResult') else 'SweptSolid'
        else: e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'Clipping' if soll[0].is_a('IfcBooleanResult') else 'SweptSolid', soll)])
        for i in soll:
            if stil: f.createIfcStyledItem(i, stil, None)
        for i in alt:
            for y in list(f.get_inverse(i)):
                if y.is_a('IfcStyledItem'): f.remove(y)
            U.remove_deep2(f, i)
        m = np.eye(4); m[2, 3] = float(st.Elevation)
        api('geometry.edit_object_placement', f, product=e, matrix=m, should_transform_children=False); s._veraendert(e)

    def _wand(s, guid):
        w = s.hole(guid)
        if not w.is_a('IfcWall'): raise _fehler('Das ist keine Wand')
        return w
    def _aussen(s, w, p, st, alle=None):
        """Welche Seiten liegen am Gebaeuderand?"""
        B = [s._umriss(x)[0].bounds for x in (s._bauteile(st, ['IfcWall']) if alle is None else alle)]; b = [min(q[0] for q in B), min(q[1] for q in B), max(q[2] for q in B), max(q[3] for q in B)]; q = p.bounds
        nach = {(-1, 0): 0, (0, -1): 1, (1, 0): 2, (0, 1): 3}; R = s.richt
        return {k for k in 'NOSW' for i in [nach[tuple(int(x) for x in R[k])]] if abs(b[i] - q[i]) < 0.12}
    def _quer(s, la):
        """Himmelsrichtungen quer zu einer Wand, die entlang x (0) oder y (1) laeuft"""
        return {k for k in 'NOSW' if s.richt[k][1 - la]}
    def _innen(s, w, p, st, tat):
        n = (w.Name or '').lower()
        if s.auto(st): return
        if n.startswith(('fassade', 'haustrennwand', 'kniestock')) or s._aussen(w, p, st) & s._quer(s._laengs(p)): raise _fehler(f'„{w.Name}“ ist eine Außenwand und lässt sich nicht {tat}. An ihr hängen Decken und Dach.')
    def _laengs(s, p): x0, y0, x1, y1 = p.bounds; return 0 if x1 - x0 >= y1 - y0 else 1        # Achse, in der die Wand laeuft
    def _flaechen(s, p, ax, richtung):
        """Kanten des Wandgrundrisses, die in +ax/-ax zeigen: [(Lage, von, bis)]"""
        r = _ring(p); aus = []
        for a, b in zip(r, r[1:] + r[:1]):
            if abs(a[ax] - b[ax]) < 1e-4 and ((b[1] - a[1], a[0] - b[0])[ax]) * richtung > 0: aus.append((a[ax], *sorted((a[1 - ax], b[1 - ax]))))
        return aus

    # ---- Einbauten und Leitungen mitnehmen
    def _einbauten_bei(s, st):
        codes = {r['code'] for r in s._stockraeume(st)}; aus = []
        for e in s.f.by_type('IfcElement'):
            p = U.get_psets(e, psets_only=True).get(s.PSET)
            if p and p.get('Raum') in codes: aus.append((e, p))
        return aus
    def _mitnehmen(s, eb, ax, flaechen, d):
        """Einbauten und Leitungspunkte an den bewegten Flaechen verschieben"""
        def an(p): return any(abs(p[ax] - c) <= TOL + 0.005 and a - TOL <= p[1 - ax] <= b + TOL for c, a, b in flaechen)
        for e, p in eb:
            if 'Abstand_links' in p:
                m = PL.get_local_placement(e.ObjectPlacement)
                if an(m[:3, 3]): m[ax, 3] += d; api('geometry.edit_object_placement', s.f, product=e, matrix=m, should_transform_children=False); s._veraendert(e)
            else:
                for i in e.Representation.Representations[0].Items if e.Representation else ():
                    if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline'):
                        for q in i.Directrix.Points:
                            c = list(q.Coordinates)
                            if an(c): c[ax] += d; q.Coordinates = tuple(c); s._veraendert(e)
    def _nachfuehren(s, eb):
        """Raum, Wandkuerzel und Abstand der Einbauten nach dem Umbau neu bestimmen"""
        from ifc_kern import _r
        for e, p in eb:
            o = PL.get_local_placement(e.ObjectPlacement)[:3, 3]; st = stock_von(e); ra = s._stockraeume(st)
            if 'Abstand_links' in p:
                R = PL.get_local_placement(e.ObjectPlacement)[:3, 1]; best = None
                for r in ra:
                    for w in r['waende']:
                        if np.dot(w['normale'], R[:2]) < 0.9: continue
                        t = np.array(w['rechts']) - np.array(w['links']); t = t / w['laenge']; q = o[:2] - np.array(w['links']); l = float(q @ t); ab = abs(float(q @ np.array(w['normale'])))
                        if -0.02 <= l <= w['laenge'] + 0.02 and ab < TOL + 0.02 and (best is None or ab < best[0]): best = (ab, r, w, min(max(l, 0), w['laenge']))
                if not best: raise _fehler(f'„{e.Name}“ hätte danach keine Wand mehr. Bitte zuerst versetzen oder löschen.', einbau=e.GlobalId)
                _, r, w, l = best; s._pset(e, s.PSET, dict(Ort=w['code'], Raum=r['code'], Abstand_links=_r(l), Hoehe=_r(o[2] - r['z0'])))
            elif 'Abstand_Nord' in p:
                r = next((r for r in ra if r['poly'].buffer(0.01).contains(Point(o[0], o[1]))), None)
                if not r: raise _fehler(f'„{e.Name}“ läge danach nicht mehr in einem Raum. Bitte zuerst versetzen oder löschen.', einbau=e.GlobalId)
                x0, y0, x1, y1 = r['poly'].bounds; s._pset(e, s.PSET, dict(Raum=r['code'], Ort=f"{r['code']}-{str(p.get('Ort', 'x-DECKE')).split('-')[-1]}", **dict(zip(('Abstand_Nord', 'Abstand_West'), s.abstand_nw(r, o)))))
            elif e.Representation:
                i = next((i for i in e.Representation.Representations[0].Items if i.is_a('IfcSweptDiskSolid')), None)
                if i and i.Directrix.is_a('IfcPolyline'):
                    P = [q.Coordinates for q in i.Directrix.Points]; r = next((r for r in ra if r['poly'].buffer(0.05).contains(Point(P[0][0], P[0][1]))), None)
                    s._pset(e, s.PSET, dict(Laenge=_r(sum(math.dist(a, b) for a, b in zip(P, P[1:]))), **(dict(Raum=r['code']) if r else {})))

    # ---- Pruefen und schreiben
    def _raum_setzen(s, r, poly, st):
        v, _ = s.netz(r['ifc']); h = (s._gw(st)['hoehe'] if s._daecher(st) else float(v[:, 2].max()) - r['z0']) if s._decke(st) is None else 9.0
        s._koerper_spaeter.append((r['ifc'], st, poly, h, r['z0']))
        s._koerper_flaeche.append((r['ifc'], round(poly.area, 2)))
    def _anwenden(s, was):
        """Erst alles rechnen, dann schreiben: der Deckenverlauf stammt aus dem Stand vor dem Umbau"""
        for e, st, poly, h, z0 in s._koerper_spaeter: s._fertig.append((e, st, s._loesung(poly, st, h, z0)))
        for e, st, l in s._fertig: s._koerper(e, st, l)
        for e, a in s._koerper_flaeche: s._pset(e, s.P, dict(Flaeche_Modell=a))
    def _beginn(s): s._koerper_spaeter, s._koerper_flaeche, s._fertig = [], [], []
    def _pruefe_lage(s, st, wneu, raeume_neu, weg=()):
        """wneu = {Wand: neuer Umriss}, raeume_neu = {Code: Umriss}. Keine neuen Ueberschneidungen."""
        fest = [(e, s._umriss(e)[0], *s._umriss(e)[1:]) for e in s._bauteile(st, ['IfcWall', 'IfcChimney', 'IfcColumn'])]; z0 = float(st.Elevation)
        treppen = []
        for e in (q for q in s.f.by_type('IfcStair') if s.heil(q)):
            v, f = s.netz(e)
            if v[:, 2].max() < z0 + 0.05 or v[:, 2].min() > z0 + 2.2: continue
            t = v[f]; t = t[(t[:, :, 2].min(1) < z0 + 2.0) & (t[:, :, 2].max(1) > z0 + 0.02)]; treppen.append((e, unary_union([Polygon(q[:, :2]) for q in t if Polygon(q[:, :2]).area > 1e-6])))
        alt = {e: p for e, p, *_ in fest}
        for w, p in wneu.items():
            if p is None or p.area < 0.001: raise _fehler(f'„{w.Name}“ würde dadurch verschwinden')
            v0 = alt.get(w)
            for e, q, u, o in fest:
                if e == w or e in weg: continue
                q2 = wneu.get(e, q); neu = p.intersection(q2).area; vor = v0.intersection(q).area if v0 is not None else 0
                if neu > vor + 0.004: raise _fehler(f'Dort steht schon „{e.Name}“', bauteil=e.GlobalId)
            for e, q in treppen:
                if p.intersection(q).area > (v0.intersection(q).area if v0 is not None else 0) + 0.01: raise _fehler(f'Dort ist die Treppe („{e.Name}“)', bauteil=e.GlobalId)
        alle = {r['code']: raeume_neu.get(r['code'], r['poly']) for r in s._stockraeume(st) if raeume_neu.get(r['code'], 1) is not None}; alle.update({k: p for k, p in raeume_neu.items() if p is not None})
        for c, p in raeume_neu.items():
            if p is None: continue
            if not p.is_valid or p.area < 0.2: raise _fehler(f'Raum {c} hätte danach keine sinnvolle Form mehr')
            if p.buffer(-0.1).is_empty: raise _fehler(f'Raum {c} wäre danach zu schmal')
            for d, q in alle.items():
                r0 = s.raeume.get(c); q0 = s.raeume.get(d)
                if d != c and p.intersection(q).area > (r0['poly'].intersection(q0['poly']).area if r0 and q0 else 0) + 0.004: raise _fehler(f'Räume {c} und {d} würden sich überschneiden')
            for w in [e for e, *_ in fest if e not in weg]:
                q = wneu.get(w, alt[w]); r0 = s.raeume.get(c)
                if p.intersection(q).area > (r0['poly'].intersection(alt[w]).area if r0 else 0) + 0.01: raise _fehler(f'Raum {c} würde in „{w.Name}“ hineinragen')
    def _wand_setzen(s, w, p, st, z0, zo, notiz):
        s._koerper_spaeter.append((w, st, p, zo - z0, z0)); x0, y0, x1, y1 = p.bounds; d = min(x1 - x0, y1 - y0)
        s._pset(w, s.P, dict(Dicke=round(d, 3), Dicke_Mitte=round(d, 3), Laenge=round(max(x1 - x0, y1 - y0), 3)))
        if notiz: s._pset(w, s.P + '_Notiz', dict(Notiz=notiz, Datum=datetime.date.today().isoformat()))

    def _flaechen_bewegen(s, w, ax, d, seiten, wandneu, notiz, oeff):
        """Kern von Verschieben, Dicke und Laenge. seiten = Vorzeichen der bewegten Flaechen entlang ax"""
        st = s._stock(w); p, z0, zo = s._umriss(w); eb = s._einbauten_bei(st); s._beginn(); raeume, waende = {}, {w: wandneu}; andere = [e for e in s._bauteile(st, ['IfcWall']) if e != w]; umr = {e: s._umriss(e) for e in andere}; bewegt = []
        for v in seiten:
            for c, a, b in s._flaechen(p, ax, v):
                if b - a < 0.02: continue
                bewegt.append((c, a, b))
                for r in s._stockraeume(st):
                    q, n = kante_schieben(raeume.get(r['code'], r['poly']), ax, c, a, b, -v, d)
                    if n:
                        if q is None: raise _fehler(f"Raum {r['code']} würde dadurch geteilt oder verschwinden. Zum Abtrennen bitte eine neue Wand zeichnen.")
                        raeume[r['code']] = q
                for e in andere:                                          # stossen stumpf an diese Flaeche: mitziehen
                    q0 = waende.get(e, umr[e][0])
                    if s._laengs(umr[e][0]) != ax: continue
                    q, n = kante_schieben(q0, ax, c, a, b, -v, d)
                    if n and q is not None and q.area > 0.002: waende[e] = q
                    elif n: raise _fehler(f'„{e.Name}“ wäre dadurch weg')
        if ax == s._laengs(p) and not raeume: raise _fehler('Dieses Ende steht an einer anderen Wand an und ist nicht frei')
        # Auch Einbauten an Raumkanten, die vor der Wandflaeche liegen (Putz), wandern mit
        for c in list(raeume): raeume[c] = glaetten(raeume[c], 0.012) or raeume[c]
        s._pruefe_lage(st, waende, raeume)
        for r in s._stockraeume(st):
            if r['code'] in raeume: s._raum_setzen(r, raeume[r['code']], st)
        for e, q in waende.items():
            if e == w: s._wand_setzen(w, q, st, z0, zo, notiz)
            else: s._wand_setzen(e, q, st, umr[e][1], umr[e][2], None)
        if oeff: oeff()
        s._mitnehmen(eb, ax, bewegt, d); s._anwenden(w); s._veraendert(w, *[o.RelatedOpeningElement for o in w.HasOpenings]); s._nachfuehren(eb); return w.GlobalId

    # ---- Befehle: Waende
    def wand_verschieben(s, b):
        w = s._wand(b.get('guid')); ri = str(b.get('richtung', '')).upper(); um = _zahl(b.get('um'), 'um', 0.001, 5)
        if ri not in ('N', 'O', 'S', 'W'): raise _fehler('Richtung N, O, S oder W angeben')
        st = s._stock(w); p, z0, zo = s._umriss(w); s._innen(w, p, st, 'verschieben'); quer = 1 - s._laengs(p); t = s.richt[ri]
        if t[quer] == 0: raise _fehler('Eine Wand lässt sich nur quer zu ihrer Richtung verschieben', moeglich=sorted(s._quer(1 - quer)))
        d = t[quer] * um; r = [((x + d, y) if quer == 0 else (x, y + d)) for x, y in _ring(p)]
        def oeff():
            for h in w.HasOpenings:
                o = h.RelatedOpeningElement
                for e in [o, *[f.RelatedBuildingElement for f in o.HasFillings]]:
                    m = PL.get_local_placement(e.ObjectPlacement); m[quer, 3] += d; api('geometry.edit_object_placement', s.f, product=e, matrix=m, should_transform_children=False); s._veraendert(e); q = U.get_psets(e).get(s.P, {}); k = 'XY'[quer]
                    if 'Anschlag_X' in q: s._pset(e, s.P, {f'Anschlag_{k}': round(q[f'Anschlag_{k}'] + d, 3), f'Offen_{k}': round(q[f'Offen_{k}'] + d, 3)})
        return s._flaechen_bewegen(w, quer, d, (1, -1), Polygon(r), f'verschoben um {um:.3f} m nach {SEITE[ri]}'.replace('.', ','), oeff)

    def _seite_bewegen(s, w, seite, d, notiz):
        """Eine Wandseite (N/O/S/W) um d nach aussen (+) oder innen (-) setzen"""
        st = s._stock(w); p, z0, zo = s._umriss(w); t = s.richt[seite]; ax = 0 if t[0] else 1; v = t[ax]; fl = s._flaechen(p, ax, v)
        if len(fl) != 1: raise _fehler(f'„{w.Name}“ hat auf der {SEITE[seite]}seite Vorsprünge und lässt sich dort nicht bewegen')
        c, a, e_ = fl[0]; q, _ = kante_schieben(p, ax, c, a, e_, v, d * v)
        if q is None or min(q.bounds[2] - q.bounds[0], q.bounds[3] - q.bounds[1]) < 0.02: raise _fehler('Die Wand wäre danach dünner als 2 cm')
        quer = 1 - s._laengs(p); off = [(h.RelatedOpeningElement, s._oeff_masse(h.RelatedOpeningElement)) for h in w.HasOpenings] if ax == quer else []
        g = s._flaechen_bewegen(w, ax, d * v, (v,), q, notiz, None)
        for o, m in off: s._oeffnung_bauen(w, o, m)                         # Laibung folgt der neuen Dicke
        if ax != quer:
            for h in w.HasOpenings:
                m = s._oeff_masse(h.RelatedOpeningElement); L = q.bounds[s._laengs(p)], q.bounds[2 + s._laengs(p)]
                if m['a'] < L[0] + 0.03 or m['b'] > L[1] - 0.03: raise _fehler('An diesem Wandende sitzt eine Tür oder ein Fenster')
        return g

    def wand_dicke(s, b):
        """dicke in m; seite = Seite, die sich bewegt (N/O/S/W), oder 'mitte'"""
        w = s._wand(b.get('guid')); st = s._stock(w); p, *_ = s._umriss(w); quer = 1 - s._laengs(p); alt = p.bounds[2 + quer] - p.bounds[quer]; neu = _zahl(b.get('dicke'), 'dicke', 0.02, 1.0); se = str(b.get('seite', 'mitte')).upper(); m = tuple(sorted(s._quer(1 - quer)))
        if abs(neu - alt) < 0.0005: raise _fehler('Die Wand hat schon diese Dicke')
        if se != 'MITTE' and se not in m: raise _fehler('Seite passt nicht zur Wand', moeglich=[*m, 'mitte'])
        aus = s._aussen(w, p, st); no = f'Dicke {_k(alt * 100)} auf {_k(neu * 100)} cm geändert'
        for x in m if se == 'MITTE' else (se,):
            if x in aus: raise _fehler(f'Die {SEITE[x]}seite ist die Außenkante des Hauses. Bitte die andere Seite bewegen.', moeglich=[y for y in m if y not in aus])
        if se == 'MITTE': s._seite_bewegen(w, m[0], (neu - alt) / 2, no); return s._seite_bewegen(w, m[1], (neu - alt) / 2, no)
        return s._seite_bewegen(w, se, neu - alt, no)

    def wand_ende(s, b):
        """Wandende (N/O/S/W) um 'um' verlaengern (+) oder kuerzen (-)"""
        w = s._wand(b.get('guid')); st = s._stock(w); p, *_ = s._umriss(w); la = s._laengs(p); se = str(b.get('seite', '')).upper(); m = tuple(sorted(s._quer(1 - la))); um = _zahl(b.get('um'), 'um', -10, 10)
        if se not in m: raise _fehler('Die Wand hat dort kein Ende', moeglich=list(m))
        if abs(um) < 0.001: raise _fehler('Bitte ein Maß angeben')
        if se in s._aussen(w, p, st): raise _fehler('Dieses Ende liegt an der Außenkante des Hauses')
        if p.bounds[2 + la] - p.bounds[la] + um < 0.05: raise _fehler('Die Wand wäre danach kürzer als 5 cm')
        # frei stehendes Ende: der Raum umschliesst es. Sonst haengt dort eine andere Wand.
        return s._seite_bewegen(w, se, um, f'Ende {SEITE[se]} um {_k(um)} m ' + ('verlängert' if um > 0 else 'gekürzt'))

    def wand_hoehe(s, b):
        w = s._wand(b.get('guid')); st = s._stock(w); p, z0, zo = s._umriss(w); h = _zahl(b.get('hoehe'), 'hoehe', 0.1, 5); s._innen(w, p, st, 'in der Höhe ändern'); mx = max((float(s.netz(r['ifc'])[0][:, 2].max()) for r in s._stockraeume(st)), default=zo) - z0
        if h > mx + 0.02: raise _fehler(f'Höher als die Decke geht nicht ({_k(mx)} m)')
        for o in w.HasOpenings:
            if s._oeff_masse(o.RelatedOpeningElement)['oben'] > z0 + h - 0.01: raise _fehler('Eine Tür oder ein Fenster reicht höher')
        s._beginn(); s._wand_setzen(w, p, st, z0, z0 + h, f'Höhe auf {_k(h)} m geändert'); s._anwenden(w); return w.GlobalId

    def _material(s, art):
        such, name = WANDART[art]
        return next((m for m in s.f.by_type('IfcMaterial') if such.lower() in (m.Name or '').lower()), None) or s.f.createIfcMaterial(name, None, None)
    def _kuerzel(s, wunsch, name, dazu=()):
        da = set(s.raeume) | set(dazu) | {x.Name for x in s.f.by_type('IfcSpace')}; w = re.sub('[^A-ZÄÖÜ0-9]', '', str(wunsch or '').upper())
        if wunsch:
            if not re.fullmatch('[A-ZÄÖÜ][A-ZÄÖÜ0-9]', w) or w != str(wunsch).strip().upper(): raise _fehler('Das Raumkürzel besteht aus genau zwei Zeichen, das erste ist ein Buchstabe')
            if w in da: raise _fehler(f'Das Kürzel {w} gibt es schon', 409)
            return w
        n = re.sub('[^A-ZÄÖÜ]', '', name.upper()); vor = [n[0] + x for x in n[1:]] if n else []
        return next(k for k in [*vor, *[a + b for a in ((n or 'R')[0] + 'XYZQABCDEFGHIJKLMNOPRSTUVW') for b in '123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ']] if k not in da and len(k) == 2)
    def _neuer_raum(s, st, vorlage, poly, name, kz):
        e = s._neu('IfcSpace', kz, 'INTERNAL', None); e.LongName = name; api('aggregate.assign_object', s.f, products=[e], relating_object=st); v, _ = s.netz(vorlage['ifc']); s._pset(e, s.P, dict(Kuerzel=kz, Flaeche_Modell=round(poly.area, 2)))
        s._fertig.append((e, st, s._loesung(poly, st, float(v[:, 2].max()) - vorlage['z0'] if s._decke(st) is None else 9.0, vorlage['z0']))); s._stil.append((e, vorlage['ifc'])); return e

    def wand_anlegen(s, b):
        """geschoss, von [x, y], nach [x, y] (Achse), dicke, art, optional hoehe, raumname/raumkuerzel fuer den abgetrennten Raum"""
        from ifc_zeichnen import KURZ
        st = s._geschoss(b.get('geschoss'))
        art = str(b.get('art', 'leichtbau')).lower()
        if art not in WANDART: raise _fehler('Wandart unbekannt', moeglich=list(WANDART))
        try: A, B = ([_zahl(q, 'Punkt', -50, 50) for q in b[k]] for k in ('von', 'nach')); assert len(A) == len(B) == 2
        except (KeyError, TypeError, ValueError, AssertionError): raise _fehler('Anfang und Ende der Wand angeben')
        d = _zahl(b.get('dicke', 0.1), 'dicke', 0.02, 0.6); la = 0 if abs(A[0] - B[0]) >= abs(A[1] - B[1]) else 1; qu = 1 - la
        if math.dist(A, B) < 0.05: raise _fehler('Die Wand ist kürzer als 5 cm')
        if abs(A[qu] - B[qu]) > 0.05 or not any(r['poly'].intersection(LineString([A, B]).buffer(d / 2, cap_style=2)).area > 1e-4 for r in s._stockraeume(st)): return s.wand_frei(st, A, B, d, art, b)
        c = (A[qu] + B[qu]) / 2; lo, hi = sorted((A[la], B[la])); mk = lambda x, y: box(*((x, c - d / 2, y, c + d / 2) if la == 0 else (c - d / 2, x, c + d / 2, y)))
        fest = [(e, s._umriss(e)[0]) for e in s._bauteile(st, ['IfcWall', 'IfcChimney', 'IfcColumn'])]; raeume = s._stockraeume(st)
        # Enden an vorhandene Waende anschliessen: bis 12 cm verlaengern oder Ueberstand abschneiden
        for ende in (0, 1):
            z = lo if ende == 0 else hi; f1 = -1 if ende == 0 else 1; kand = []
            for e, q in fest:
                for k, x, y in s._flaechen(q, la, -f1):
                    if x - 0.02 <= c - d / 2 and y + 0.02 >= c + d / 2 and abs(k - z) < 0.12 + (0.6 if q.buffer(0.001).intersects(Point(*((z, c) if la == 0 else (c, z)))) else 0): kand.append(k)
            if kand: z = min(kand, key=lambda k: abs(k - z)); lo, hi = (z, hi) if ende == 0 else (lo, z)
        if hi - lo < 0.1: raise _fehler('Die Wand ist kürzer als 10 cm')
        W = mk(lo, hi); s._beginn(); s._stil = []; neu = {}; rest = []; z0 = float(st.Elevation)
        betroffen = [r for r in raeume if r['poly'].intersection(W).area > 1e-4]
        if not betroffen: raise _fehler('Dort ist kein Raum')
        H = s._decke(st); hoch = max(float(s.netz(r['ifc'])[0][:, 2].max()) - r['z0'] for r in betroffen); h = _zahl(b['hoehe'], 'hoehe', 0.1, 5) if b.get('hoehe') else hoch
        if h > hoch + 0.02: raise _fehler(f'Höher als die Decke geht nicht ({_k(hoch)} m)')
        voll = h > hoch - 0.3
        for r in betroffen:
            t = [q for q in (glaetten(x, 0.012) for x in _teile(r['poly'].difference(W))) if q is not None and q.area > 0.05]
            t = sorted((q for q in t if not q.buffer(-0.03).is_empty), key=lambda q: -q.area)
            if not t: raise _fehler(f"Raum {r['code']} wäre danach weg")
            if not voll: continue                                            # halbhohe Wand teilt den Raum nicht
            neu[r['code']] = t[0]; rest += [(r, q) for q in t[1:]]
        if len(rest) > 1: raise _fehler('Die Wand würde mehr als einen Raum abtrennen. Bitte in Schritten zeichnen.')
        if rest and rest[0][1].area < 0.2: raise _fehler('Das abgetrennte Stück wäre kleiner als 0,2 m²')
        eb = s._einbauten_bei(st)
        name = str(b.get('name') or '').strip() or f"Wand {KURZ.get(st.Name, st.Name)}-{1 + sum(1 for x in s._bauteile(st, ['IfcWall'])):02d} neu"; w = s._neu('IfcWall', name, 'PARTITIONING' if art != 'massiv' else 'SOLIDWALL', b.get('schluessel'))
        fz = lambda q: q.intersection(W).area
        for e, q in fest:
            if fz(q) > 0.004: raise _fehler(f'Dort steht schon „{e.Name}“', bauteil=e.GlobalId)
        s._pruefe_lage(st, {w: W}, {})
        api('spatial.assign_container', s.f, products=[w], relating_structure=st); api('material.assign_material', s.f, products=[w], material=s._material(art)); vor = next((e for e, _ in fest if e.is_a('IfcWall') and U.get_material(e) == s._material(art)), None)
        s._fertig.append((w, st, s._loesung(W, st, h, z0)))
        if vor: s._stil.append((w, vor))
        x0, y0, x1, y1 = W.bounds; s._pset(w, s.P, dict(Herkunft=str(b.get('herkunft', 'gemessen')), Dicke=round(d, 3), Dicke_Mitte=round(d, 3), Laenge=round(hi - lo, 3), Richtung='quer' if la == 0 else 'längs', Erfasst_am=datetime.date.today().isoformat()))
        for r in betroffen:
            if r['code'] in neu: s._raum_setzen(r, neu[r['code']], st)
        for r, q in rest: nm = str(b.get('raumname') or '').strip() or 'Neuer Raum'; s._neuer_raum(st, r, q, nm, s._kuerzel(b.get('raumkuerzel'), nm))
        stil = dict(s._stil)
        for e, x, y, z, zz in s._koerper_spaeter: s._fertig.append((e, x, s._loesung(y, x, z, zz)))
        for e, x, l in s._fertig: s._koerper(e, x, l, stil.get(e))
        for e, a in s._koerper_flaeche: s._pset(e, s.P, dict(Flaeche_Modell=a))
        s._raeume = None; s._nachfuehren(eb); return w.GlobalId

    def wand_loeschen(s, b, behalten=False):
        w = s._wand(b.get('guid')); st = s._stock(w); p, z0, zo = s._umriss(w); s._innen(w, p, st, 'löschen'); eb = s._einbauten_bei(st); ra = s._stockraeume(st)
        nah = [r for r in ra if r['poly'].distance(p) < TOL and r['poly'].buffer(TOL).intersection(p).area > 0.004]
        halb = zo - z0 < 1.9 and not nah
        an = [e for e, q in eb if 'Abstand_links' in q and Point(*PL.get_local_placement(e.ObjectPlacement)[:2, 3]).distance(p) < TOL + 0.005]
        if an: da = s._da(); alt = [e for e in an if not da(e.GlobalId)]; eb = [x for x in eb if x[0] not in alt]; an = [e.Name for e in an if e not in alt]      # nur in anderen Baustaenden vorhanden
        if an and not halb: raise _fehler('An der Wand sitzen noch Einbauten: ' + ', '.join(an[:6]) + '. Bitte zuerst versetzen oder löschen.')
        s._beginn(); fest = unary_union([s._umriss(e)[0] for e in s._bauteile(st, ['IfcWall', 'IfcChimney', 'IfcColumn']) if e != w])
        if nah:
            g = min(max((r['poly'].distance(p) for r in nah)), TOL); M = unary_union([r['poly'] for r in nah] + [p.buffer(g + 0.004, join_style=2).difference(fest.buffer(g * 0.9, join_style=2))]).buffer(0.002, join_style=2).buffer(-0.002, join_style=2)
            t = sorted(_teile(M), key=lambda q: -q.area); gross = max(nah, key=lambda r: r['poly'].area)
            verb = [r for r in nah if t[0].buffer(0.01).contains(r['poly'].representative_point())]
            if gross not in verb: raise _fehler('Die Räume daneben lassen sich nicht zusammenfassen')
            q = Polygon(t[0].exterior) if sum(Polygon(i).area for i in t[0].interiors) < 0.01 else t[0]; q = glaetten(q, 0.03)
            if q is None or t[0].interiors and sum(Polygon(i).area for i in t[0].interiors) >= 0.01: raise _fehler('Der Raum hätte danach ein Loch in der Mitte. Das kann die App noch nicht.')
            weg = [r for r in verb if r is not gross]; s._pruefe_lage(st, {}, {gross['code']: q, **{r['code']: None for r in weg}}, weg=(w,)); s._raum_setzen(gross, q, st)
        else: weg = []
        for h in () if behalten else list(w.HasOpenings):
            o = h.RelatedOpeningElement
            for x in list(o.HasFillings): s._veraendert(x.RelatedBuildingElement); api('root.remove_product', s.f, product=x.RelatedBuildingElement)
            api('feature.remove_feature', s.f, feature=o)
        g = w.GlobalId; s._veraendert(w)
        if behalten: s._pset(w, 'Strom_Bauzeit', dict(Nur_Ansicht=True))      # STROM186: bleibt in frueheren Baustaenden sichtbar
        else: api('root.remove_product', s.f, product=w)
        s._anwenden(None)
        for r in weg: s._veraendert(r['ifc']); api('root.remove_product', s.f, product=r['ifc'])
        s._raeume = None; s._nachfuehren(eb); return g

    # ---- Oeffnungen
    def _oeff_masse(s, o):
        """Lage einer Oeffnung in ihrer Wand: a, b laengs der Wand, unten, oben, Achse"""
        from ifc_kern import _netz
        w = o.VoidsElements[0].RelatingBuildingElement; v, _ = _netz(o, s.geo); lo, hi = v.min(0), v.max(0); la = s._laengs(s._umriss(w)[0]); return dict(a=float(lo[la]), b=float(hi[la]), unten=float(lo[2]), oben=float(hi[2]), la=la)
    def _oeffnung_bauen(s, w, o, m, fuell=None, anschlag=None):
        """Oeffnung und Fuellung neu aufbauen. m wie _oeff_masse"""
        st = s._stock(w); p, *_ = s._umriss(w); la = m['la']; st_ = box(*((m['a'], -50, m['b'], 50) if la == 0 else (-50, m['a'], 50, m['b']))); q = p.intersection(st_)
        if q.is_empty: raise _fehler('Dort ist keine Wand')
        lo, hi = q.bounds[1 - la], q.bounds[3 - la]; c = (lo + hi) / 2; f = s.f; H = m['oben'] - m['unten']
        def quader(u0, u1): x0, y0, x1, y1 = (m['a'], u0, m['b'], u1) if la == 0 else (u0, m['a'], u1, m['b']); pr = f.createIfcArbitraryClosedProfileDef('AREA', None, f.createIfcPolyline([f.createIfcCartesianPoint((round(a, 5), round(b, 5))) for a, b in ((x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0))])); return f.createIfcExtrudedAreaSolid(pr, f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., 0.)), None, None), f.createIfcDirection((0., 0., 1.)), float(H))
        def setze(e, k, vorl=None):
            s._koerper(e, st, [k], vorl); M = np.eye(4); M[2, 3] = m['unten']; api('geometry.edit_object_placement', f, product=e, matrix=M, should_transform_children=False); s._veraendert(e)
        setze(o, quader(lo - 0.003, hi + 0.003)); fu = [x.RelatedBuildingElement for x in o.HasFillings]
        for e in fu:
            t = min(0.03, (hi - lo) / 2); setze(e, quader(c - t, c + t), next((x for x in f.by_type(e.is_a()) if x != e and x.Representation), None) if not e.Representation else None); e.OverallHeight, e.OverallWidth = float(H), float(m['b'] - m['a'])
        s._veraendert(w, o); return lo, hi, c
    def _host(s, ort, u, z):
        """Wandbauteil hinter einem Punkt einer Raumwand"""
        r, w, M = s.punkt(ort, u, z); n = np.array(w['normale'], float); q = M[:2, 3]; st = U.get_aggregate(r['ifc'])
        for t in (0.02, 0.045):
            for e in s._bauteile(st, ['IfcWall']):
                if s._umriss(e)[0].buffer(0.001).contains(Point(*(q + n * t))): return r, w, M, e
        raise _fehler(f'Bei {ort}, {_k(u)} m ist keine Wand')
    def _oeff_pruefen(s, w, m, ohne=None):
        p, z0, zo = s._umriss(w); la = m['la']; st = s._stock(w); q = p.intersection(box(*((m['a'], -50, m['b'], 50) if la == 0 else (-50, m['a'], 50, m['b']))))
        if m['b'] - m['a'] < 0.2: raise _fehler('Die Öffnung ist schmaler als 20 cm')
        if q.is_empty or q.geom_type != 'Polygon' or q.bounds[2 + la] - q.bounds[la] < m['b'] - m['a'] - 0.004 or p.bounds[la] > m['a'] - 0.02 or p.bounds[2 + la] < m['b'] + 0.02: raise _fehler(f'Dort endet die Wand „{w.Name}“')
        if m['unten'] < z0 - 0.01: raise _fehler('Die Öffnung liegt unter dem Fußboden')
        H = s._decke(st); ob = zo
        for _, da, db, dc, _, _ in s._daecher(st):
            zz = [da * x + db * y + dc for x, y in q.exterior.coords]
            if min(zz) < ob: ob = min(ob, *zz)
        if H is not None: ob = min(ob, *(float(np.interp(y, *H)) for y in ((m['a'], m['b']) if la == 1 else (q.bounds[1], q.bounds[3]))))
        if m['oben'] > ob + 0.002: raise _fehler(f'Die Öffnung ist höher als die Wand, möglich sind {_k(ob - z0)} m über dem Fußboden')
        for h in w.HasOpenings:
            o = h.RelatedOpeningElement
            if o == ohne: continue
            k = s._oeff_masse(o)
            if k['a'] < m['b'] + 0.02 and m['a'] < k['b'] + 0.02 and k['unten'] < m['oben'] and m['unten'] < k['oben']: raise _fehler(f"Dort sitzt schon „{next((x.RelatedBuildingElement.Name for x in o.HasFillings), 'ein Durchgang')}“")
        for e, x in s._einbauten_bei(st):
            if 'Abstand_links' in x:
                c = PL.get_local_placement(e.ObjectPlacement)[:3, 3]
                if Point(c[0], c[1]).distance(p) < TOL + 0.005 and m['a'] - 0.03 < c[la] < m['b'] + 0.03 and m['unten'] - 0.03 < c[2] < m['oben'] + 0.03: raise _fehler(f'Dort sitzt „{e.Name}“. Bitte zuerst versetzen.', einbau=e.GlobalId)
    def _anschlag(s, e, m, lo, hi, r, w, band, auf):
        """Drehpunkt und offene Lage; band links/rechts beim Blick aus Raum r, auf 'raum' oder 'hinaus'"""
        la = m['la']; n = np.array(w['normale'], float); re_ = np.array([n[1], -n[0]]); li, rk = (m['a'], m['b']) if re_[la] > 0 else (m['b'], m['a']); A = [0., 0.]; A[la] = li if band == 'links' else rk; vorn, hint = (lo, hi) if n[1 - la] > 0 else (hi, lo); A[1 - la] = vorn if auf == 'raum' else hint
        O = list(A); O[1 - la] += (m['b'] - m['a']) * (-n[1 - la] if auf == 'raum' else n[1 - la]); s._pset(e, s.P, dict(Anschlag_X=round(A[0], 3), Anschlag_Y=round(A[1], 3), Offen_X=round(O[0], 3), Offen_Y=round(O[1], 3), Band=band, Oeffnet='in ' + r['code'] if auf == 'raum' else 'aus ' + r['code']))
    def _bez(s, e, m, st):
        b, h, u = m['b'] - m['a'], m['oben'] - m['unten'], m['unten'] - float(st.Elevation)
        if e.is_a('IfcDoor'): e.Description = f'Tür {b:.3f} x {h:.3f} m'.replace('.', ','); return dict(Oeffnung_Breite=round(b, 3), Lichte_Hoehe=round(h, 3), Schwelle=round(u, 3), Sturz=round(u + h, 3), Quelle_Hoehe='in der App eingetragen')
        e.Description = f'Fenster {b:.3f} x {h:.3f} m, BRH {u:.3f}'.replace('.', ','); return dict(Breite_innen=round(b, 3), Hoehe=round(h, 3), Bruestung=round(u, 3), Sturz=round(u + h, 3))

    def oeffnung_anlegen(s, b):
        """art tuer/fenster/durchgang, ort (Raumwand), links (bis Kante), breite, hoehe, bruestung, band, oeffnet"""
        art = str(b.get('art', '')).lower()
        if art not in ('tuer', 'fenster', 'durchgang'): raise _fehler('Art fehlt', moeglich=['tuer', 'fenster', 'durchgang'])
        ort = str(b.get('ort', '')).upper(); li, br, ho = _zahl(b.get('links'), 'links', 0, 20), _zahl(b.get('breite'), 'breite', 0.2, 6), _zahl(b.get('hoehe'), 'hoehe', 0.2, 4); bru = _zahl(b.get('bruestung', 0.9 if art == 'fenster' else 0), 'bruestung', 0, 3)
        r, wa, M, w = s._host(ort, li + br / 2, min(bru + 0.05, 1.0))
        if li + br > wa['laenge'] + 0.005: raise _fehler(f"{ort} ist nur {_k(wa['laenge'])} m lang")
        n = np.array(wa['normale'], float); re_ = np.array([n[1], -n[0]]); la = s._laengs(s._umriss(w)[0])
        if abs(re_[la]) < 0.5: raise _fehler('Das ist die Stirnseite einer Wand')
        x = (np.array(wa['links']) + re_ * li)[la], (np.array(wa['links']) + re_ * (li + br))[la]; m = dict(a=float(min(x)), b=float(max(x)), unten=r['z0'] + bru, oben=r['z0'] + bru + ho, la=la); s._oeff_pruefen(w, m); st = s._stock(w); f = s.f
        o = s._neu('IfcOpeningElement', 'Öffnung', 'OPENING', None); api('feature.add_feature', f, feature=o, element=w); e = None
        if art != 'durchgang':
            kl, v = ('IfcDoor', 'T') if art == 'tuer' else ('IfcWindow', 'F'); nr = 1 + max([int(q[1]) for q in (re.fullmatch(v + r'(\d+)', x.Name or '') for x in f.by_type(kl)) if q] or [0]); e = s._neu(kl, str(b.get('name') or '').strip() or f'{v}{nr:02d}', 'DOOR' if art == 'tuer' else 'WINDOW', b.get('schluessel'))
            api('spatial.assign_container', f, products=[e], relating_structure=st); api('feature.add_filling', f, opening=o, element=e); o.Name = 'Öffnung ' + e.Name
        else: o.Name = 'Durchgang ' + ort
        lo, hi, c = s._oeffnung_bauen(w, o, m)
        if e:
            s._pset(e, s.P, dict(s._bez(e, m, st), Herkunft=str(b.get('herkunft', 'gemessen')), Erfasst_am=datetime.date.today().isoformat()))
            if art == 'tuer': s._anschlag(e, m, lo, hi, r, wa, 'rechts' if str(b.get('band', 'links')).lower() == 'rechts' else 'links', 'hinaus' if str(b.get('oeffnet', 'raum')).lower() == 'hinaus' else 'raum')
        return (e or o).GlobalId

    def _oeffnung_von(s, guid):
        e = s.hole(guid)
        o = e if e.is_a('IfcOpeningElement') else next((r.RelatingOpeningElement for r in getattr(e, 'FillsVoids', ())), None)
        if not o or not o.VoidsElements or not o.VoidsElements[0].RelatingBuildingElement.is_a('IfcWall'): raise _fehler('Das geht nur bei Türen, Fenstern und Durchgängen in Wänden')
        return (None if e == o else e), o, o.VoidsElements[0].RelatingBuildingElement

    def oeffnung_aendern(s, b):
        """breite, hoehe, bruestung; mit ort und links neue Lage, sonst bleibt die Mitte; band, oeffnet, name"""
        e, o, w = s._oeffnung_von(b.get('guid')); m = s._oeff_masse(o); st = s._stock(w); p = s._umriss(w)[0]; z0 = float(st.Elevation); alt = dict(m); hat = lambda k: b.get(k) not in (None, '')
        psa = U.get_psets(e).get(s.P, {}) if e else {}; br = _zahl(b['breite'], 'breite', 0.2, 6) if hat('breite') else m['b'] - m['a']; un = z0 + _zahl(b['bruestung'], 'bruestung', 0, 3) if hat('bruestung') else m['unten']; ho = _zahl(b['hoehe'], 'hoehe', 0.2, 4) if hat('hoehe') else m['oben'] - m['unten']
        la = m['la']; r = wa = None
        if hat('ort'):
            r, wa = s.wand(str(b['ort'])); n = np.array(wa['normale'], float); re_ = np.array([n[1], -n[0]])
            if abs(re_[la]) < 0.5: raise _fehler('Diese Raumwand gehört nicht zur Öffnung')
        if r and hat('links'): li = _zahl(b['links'], 'links', 0, 20); x = (np.array(wa['links']) + re_ * li)[la], (np.array(wa['links']) + re_ * (li + br))[la]; a, c = min(x), max(x)
        else: mi = (m['a'] + m['b']) / 2; a, c = mi - br / 2, mi + br / 2
        m.update(a=float(a), b=float(c), unten=un, oben=un + ho); s._oeff_pruefen(w, m, ohne=o); form = any(abs(m[k] - alt[k]) > 5e-4 for k in ('a', 'b', 'unten', 'oben')); lo, hi = p.bounds[1 - la], p.bounds[3 - la]
        if form: lo, hi, _ = s._oeffnung_bauen(w, o, m)
        else: q = p.intersection(box(*((m['a'], -50, m['b'], 50) if la == 0 else (-50, m['a'], 50, m['b'])))); lo, hi = q.bounds[1 - la], q.bounds[3 - la]
        if e:
            if form: s._pset(e, s.P, {**s._bez(e, m, st), **({'Blatt_Breite': round(br, 3), 'Blatt_Hoehe': round(ho, 3)} if 'Blatt_Breite' in psa else {})})
            if str(b.get('name') or '').strip(): e.Name = str(b['name']).strip()[:60]; o.Name = 'Öffnung ' + e.Name
            if e.is_a('IfcDoor') and r and (hat('band') or hat('oeffnet')): s._anschlag(e, m, lo, hi, r, wa, 'rechts' if b.get('band') == 'rechts' else 'links', 'hinaus' if b.get('oeffnet') == 'hinaus' else 'raum')
            elif form and 'Anschlag_X' in psa:                                # Blatt behaelt Seite und Richtung
                k, q = 'XY'[la], 'XY'[1 - la]; am_a = abs(psa['Anschlag_' + k] - alt['a']) < abs(psa['Anschlag_' + k] - alt['b']); z = m['a'] if am_a else m['b']; vz = math.copysign(1, psa['Offen_' + q] - psa['Anschlag_' + q]); s._pset(e, s.P, {f'Anschlag_{k}': round(z, 3), f'Offen_{k}': round(z, 3), f'Offen_{q}': round(psa['Anschlag_' + q] + vz * br, 3)})
        s._veraendert(w, o, *([e] if e else [])); return (e or o).GlobalId

    def oeffnung_loeschen(s, b):
        e, o, w = s._oeffnung_von(b.get('guid')); g = (e or o).GlobalId; s._veraendert(w, o, *([e] if e else []))
        if e: api('root.remove_product', s.f, product=e)
        api('feature.remove_feature', s.f, feature=o); return g

    BAU = ('wand_verschieben', 'wand_dicke', 'wand_ende', 'wand_hoehe', 'wand_anlegen', 'wand_loeschen', 'oeffnung_anlegen', 'oeffnung_aendern', 'oeffnung_loeschen')
