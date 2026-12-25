# -*- coding: utf-8 -*-
"""STROM184: Zeichnen im IFC. Leeres Modell, Geschosse, Raeume, Aussenwand, Aussparung, Treppe, Dach, Verschieben, Kopieren.

Alle Punkte sind Modellkoordinaten in Metern. Geschosse mit dem Merkmal 'Automatik' (selbst gezeichnete Haeuser) bekommen ihren
Boden von selbst; dort duerfen auch Aussenwaende bewegt werden. In eingelesenen Modellen bleibt beides, wie es ist.
"""
import datetime, json, math, re
import ifcopenshell, ifcopenshell.api, ifcopenshell.guid
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely import set_precision
from shapely.affinity import translate
from shapely.geometry import LineString, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
from ifc_bau import TOL, _fehler, _k, _ring, _teile, _zahl, stock_von

api = ifcopenshell.api.run
GEWERKE = (('EL', 'Elektro', 'ELECTRICAL'), ('PV', 'Photovoltaik', 'ELECTRICAL'), ('DA', 'Daten', 'DATA'), ('KW', 'Kaltwasser', 'DOMESTICCOLDWATER'), ('WW', 'Warmwasser', 'DOMESTICHOTWATER'), ('AW', 'Abwasser', 'WASTEWATER'), ('HZ', 'Heizung', 'HEATING'), ('LU', 'Lüftung', 'VENTILATION'), ('GA', 'Gas', 'GAS'))
KURZ = {'Kellergeschoss': 'KG', 'Untergeschoss': 'UG', 'Erdgeschoss': 'EG', 'Obergeschoss': 'OG', 'Dachgeschoss': 'DG', 'Spitzboden': 'SP'}
FARBEN = {'IfcWall': (.86, .85, .82), 'IfcSlab': (.72, .73, .75), 'IfcStair': (.80, .70, .56), 'IfcRoof': (.62, .36, .29), 'IfcSpace': (.95, .85, .45), 'IfcDoor': (.62, .45, .30), 'IfcWindow': (.60, .78, .90)}

def kurz(name):
    n = str(name or '?')
    if n in KURZ: return KURZ[n]
    m = re.fullmatch(r'(\d+)\.?\s*Obergeschoss', n)
    if m: return m[1] + '.OG'
    return n if len(n) <= 5 else (''.join(w[0] for w in re.findall(r'[A-Za-zÄÖÜäöü0-9]+', n))[:4].upper() or n[:4])

def leeres_ifc(name, geschosse=None, nord=(0., 1.)):
    """Gueltiges IFC4 mit Projekt, Grundstueck, Gebaeude und mindestens einem Geschoss"""
    f = ifcopenshell.file(schema='IFC4'); p = api('root.create_entity', f, ifc_class='IfcProject', name=str(name or 'Haus')[:120]); api('unit.assign_unit', f, length={'is_metric': True, 'raw': 'METERS'})
    c = api('context.add_context', f, context_type='Model'); api('context.add_context', f, context_type='Model', context_identifier='Body', target_view='MODEL_VIEW', parent=c)
    c.TrueNorth = f.createIfcDirection(tuple(float(x) for x in nord)); c.Precision = 1e-5
    g, b = api('root.create_entity', f, ifc_class='IfcSite', name='Grundstück'), api('root.create_entity', f, ifc_class='IfcBuilding', name=str(name or 'Haus')[:120])
    api('aggregate.assign_object', f, products=[g], relating_object=p); api('aggregate.assign_object', f, products=[b], relating_object=g)
    for e in (g, b): api('geometry.edit_object_placement', f, product=e, matrix=np.eye(4))
    q = api('pset.add_pset', f, product=b, name='Strom'); api('pset.edit_pset', f, pset=q, properties=dict(Angelegt_in='Stromnetze-App', Angelegt_am=datetime.date.today().isoformat()))
    for kz, n, pt in GEWERKE: s = api('root.create_entity', f, ifc_class='IfcDistributionSystem', name=n, predefined_type=pt); s.ObjectType = kz
    z = 0.
    for i, x in enumerate(geschosse or [dict(name='Erdgeschoss')]):
        h, d = float(x.get('hoehe') or 2.5), float(x.get('boden') if x.get('boden') is not None else 0.2)
        if 'okff' in x: z = float(x['okff'])
        elif i: z += d
        _geschoss_neu(f, b, str(x.get('name') or f'Ebene {i + 1}'), z, h, d); z += h
    return f

def _geschoss_neu(f, b, name, z, h, d):
    s = api('root.create_entity', f, ifc_class='IfcBuildingStorey', name=name[:60]); s.Elevation = float(round(z, 4)); api('aggregate.assign_object', f, products=[s], relating_object=b); m = np.eye(4); m[2, 3] = s.Elevation; api('geometry.edit_object_placement', f, product=s, matrix=m)
    q = api('pset.add_pset', f, product=s, name='Strom_Geschoss'); api('pset.edit_pset', f, pset=q, properties=dict(Hoehe=round(h, 4), Bodendicke=round(d, 4), Automatik=True)); return s


class Zeichnen:
    # ---- Geschosse
    def _geschoss(s, g):
        g = str(g or ''); st = next((x for x in s.f.by_type('IfcBuildingStorey') if g and g in (x.Name, x.GlobalId, kurz(x.Name))), None)
        if not st: raise _fehler('Geschoss fehlt oder ist unbekannt', moeglich=[x.Name for x in s.f.by_type('IfcBuildingStorey')])
        return st
    def _gw(s, st):
        """Hoehe (licht), Bodendicke, Automatik eines Geschosses"""
        p = U.get_pset(st, 'Strom_Geschoss') or {}; h = p.get('Hoehe')
        if not h:
            z = [float(s.netz(r['ifc'])[0][:, 2].max()) - r['z0'] for r in s._stockraeume(st)]; h = max(z) if z else 2.5
        return dict(hoehe=float(h), boden=float(p.get('Bodendicke') or 0), auto=bool(p.get('Automatik')))
    def auto(s, st): return bool(st is not None and st.is_a('IfcBuildingStorey') and (U.get_pset(st, 'Strom_Geschoss') or {}).get('Automatik'))
    def _stapel(s): return sorted(s.f.by_type('IfcBuildingStorey'), key=lambda x: x.Elevation or 0)
    def _haus(s): return next(iter(s.f.by_type('IfcBuilding')), None)
    def _inhalt(s, st):
        l = [e for r in getattr(st, 'ContainsElements', ()) for e in r.RelatedElements] + [e for r in st.IsDecomposedBy for e in r.RelatedObjects if e.is_a('IfcSpace')]; aus = list(l)
        for e in l: aus += [x for r in getattr(e, 'IsDecomposedBy', ()) for x in r.RelatedObjects] + [h.RelatedOpeningElement for h in getattr(e, 'HasOpenings', ())]
        return list(dict.fromkeys(aus))

    def geschoss_anlegen(s, b):
        """name, hoehe, boden, lage oben/unten oder okff"""
        name = str(b.get('name') or '').strip()[:60]; l = s._stapel(); H = s._haus()
        if not name: raise _fehler('Das Geschoss braucht einen Namen')
        if any(x.Name == name for x in l): raise _fehler(f'„{name}“ gibt es schon', 409)
        h, d = _zahl(b.get('hoehe', 2.5), 'hoehe', 0.5, 12), _zahl(b.get('boden', 0.2), 'boden', 0, 1.5)
        if b.get('okff') not in (None, ''): z = _zahl(b['okff'], 'okff', -60, 200)
        elif not l: z = 0.
        elif str(b.get('lage', 'oben')) == 'unten': z = float(l[0].Elevation) - s._gw(l[0])['boden'] - h
        else: z = float(l[-1].Elevation) + s._gw(l[-1])['hoehe'] + d
        if any(abs(float(x.Elevation) - z) < 0.3 for x in l): raise _fehler('Auf dieser Höhe gibt es schon ein Geschoss')
        g = _geschoss_neu(s.f, H, name, z, h, d); s._raeume = None; return g.GlobalId

    def _heben(s, st, dz):
        """Geschoss samt Inhalt um dz verschieben"""
        if abs(dz) < 1e-6: return
        inh = s._inhalt(st); vor = {e: PL.get_local_placement(e.ObjectPlacement).copy() for e in inh if e.ObjectPlacement}; m = PL.get_local_placement(st.ObjectPlacement); m[2, 3] += dz
        api('geometry.edit_object_placement', s.f, product=st, matrix=m, should_transform_children=False); st.Elevation = float(round((st.Elevation or 0) + dz, 4))
        for e, q in vor.items():
            disk = [i for w in (e.Representation.Representations if getattr(e, 'Representation', None) else ()) for i in w.Items if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline')]
            if disk and np.allclose(q, np.eye(4)):
                for i in disk:
                    for p in i.Directrix.Points: c = list(p.Coordinates); c[2] += dz; p.Coordinates = tuple(c)
                n = q
            else: n = q.copy(); n[2, 3] += dz
            api('geometry.edit_object_placement', s.f, product=e, matrix=n, should_transform_children=False)
        s._veraendert(*inh)

    def geschoss_aendern(s, b):
        """name, hoehe, boden, okff; hebt=True schiebt die Geschosse darueber mit"""
        st = s._geschoss(b.get('guid') or b.get('geschoss')); w = s._gw(st); n = str(b.get('name') or '').strip()[:60]
        if n and n != st.Name:
            if any(x.Name == n for x in s._stapel()): raise _fehler(f'„{n}“ gibt es schon', 409)
            st.Name = n; s._veraendert()
        hat = lambda k: b.get(k) not in (None, ''); l = s._stapel(); i = l.index(st); dz = 0.
        if hat('hoehe'):
            h = _zahl(b['hoehe'], 'hoehe', 0.5, 12); z0 = float(st.Elevation)
            if abs(h - w['hoehe']) > 5e-4:
                if s._decke(st) is not None: raise _fehler('Dieses Geschoss hat Dachschrägen aus dem eingelesenen Modell. Die Höhe lässt sich hier nicht ändern.')
                for r in list(s._stockraeume(st)):
                    if r['z0'] + float(s.netz(r['ifc'])[0][:, 2].max()) - r['z0'] > z0 + w['hoehe'] - 0.02 or s._daecher(st): s._spaeter(r['ifc'], st, r['poly'], h, r['z0'])
                for e in s._bauteile(st, ['IfcWall']):
                    p, u, o = s._umriss(e)
                    if abs(o - z0 - w['hoehe']) < 0.02 or s._daecher(st): s._spaeter(e, st, p, z0 + h - u, u)
                for e in s._bauteile(st, ['IfcDoor', 'IfcWindow']):
                    if float(s.netz(e)[0][:, 2].max()) > z0 + h - 0.01: raise _fehler(f'„{e.Name}“ wäre dann höher als die Wand')
                s._setzen(); dz += h - w['hoehe']; s._pset(st, 'Strom_Geschoss', dict(Hoehe=round(h, 4)))
        if hat('boden'):
            d = _zahl(b['boden'], 'boden', 0, 1.5)
            if abs(d - w['boden']) > 5e-4:
                s._pset(st, 'Strom_Geschoss', dict(Bodendicke=round(d, 4)))
                if i and b.get('hebt', True) and w['auto']: s._heben(st, d - w['boden']); dz += d - w['boden']
        if hat('okff'):
            d = _zahl(b['okff'], 'okff', -60, 200) - float(st.Elevation)
            if abs(d) > 5e-4: s._heben(st, d); dz += d
        if dz and b.get('hebt', True):
            for x in l[i + 1:]: s._heben(x, dz)
        z = [x.Elevation for x in l]
        if z != sorted(z): raise _fehler('Die Reihenfolge der Geschosse würde sich ändern')
        return st.GlobalId

    def nullhoehe(s, b):
        """Dieses Geschoss auf Hoehe 0 legen, alle anderen wandern mit"""
        st = s._geschoss(b.get('guid')); d = -float(st.Elevation)
        for x in s._stapel(): s._heben(x, d)
        for e in s.f.by_type('IfcElement'):                                      # nicht einem Geschoss zugeordnet, z. B. Gelaende
            c = stock_von(e)
            if c is not None and not c.is_a('IfcBuildingStorey') and e.ObjectPlacement: m = PL.get_local_placement(e.ObjectPlacement); m[2, 3] += d; api('geometry.edit_object_placement', s.f, product=e, matrix=m); s._veraendert(e)
        return st.GlobalId

    def geschoss_loeschen(s, b):
        st = s._geschoss(b.get('guid') or b.get('geschoss')); inh = s._inhalt(st)
        if len(s.f.by_type('IfcBuildingStorey')) < 2: raise _fehler('Das letzte Geschoss bleibt')
        if inh and not b.get('inhalt'): raise _fehler(f'In „{st.Name}“ liegen noch {len(inh)} Bauteile', anzahl=len(inh))
        g = st.GlobalId
        for e in inh:
            try: e.is_a()
            except Exception: continue
            if e.is_a('IfcOpeningElement') and not e.VoidsElements: continue
            s._weg(e)
        s._veraendert(); api('root.remove_product', s.f, product=st); s._raeume = None; return g

    def _weg(s, e):
        """Bauteil mit Oeffnungen und Fuellungen entfernen"""
        for h in list(getattr(e, 'HasOpenings', ())):
            o = h.RelatedOpeningElement
            for x in list(o.HasFillings): s._veraendert(x.RelatedBuildingElement); api('root.remove_product', s.f, product=x.RelatedBuildingElement)
            api('feature.remove_feature', s.f, feature=o)
        for x in [x for r in getattr(e, 'IsDecomposedBy', ()) for x in r.RelatedObjects] + [x for r in getattr(e, 'IsNestedBy', ()) for x in r.RelatedObjects]: api('root.remove_product', s.f, product=x)
        s._veraendert(e); api('root.remove_product', s.f, product=e)

    # ---- Flaechen
    def _punkte(s, l, name='punkte', klein=0.05):
        try: p = [(round(_zahl(q[0], name, -1e4, 1e4), 4), round(_zahl(q[1], name, -1e4, 1e4), 4)) for q in l]; g = Polygon(p)
        except (TypeError, ValueError, IndexError, KeyError): raise _fehler('Die Form braucht mindestens drei Punkte')
        if not g.is_valid: raise _fehler('Die Linien der Form kreuzen sich')
        if g.area < klein: raise _fehler(f'Die Form ist kleiner als {_k(klein)} m²')
        return orient(g.simplify(0.0005), 1.0)
    def _belegt(s, st, ohne=()): return [(e, s._umriss(e)[0]) for e in s._bauteile(st, ['IfcWall', 'IfcChimney', 'IfcColumn']) if e not in ohne]
    def _glatt(s, g):
        """Millimeterraster, Splitter weg; None, wenn nichts Brauchbares bleibt"""
        t = [q for q in _teile(set_precision(g.buffer(-0.002, join_style=2).buffer(0.002, join_style=2, mitre_limit=8), 0.001)) if q.area > 1e-3]
        if not t: return None
        p = max(t, key=lambda q: q.area).simplify(0.0015); return orient(Polygon(p.exterior), 1.0) if not p.interiors else orient(p, 1.0)
    def _zerlegen(s, R, ringe, d, min_f=0.003, ueber=1.6, rest_ringe=()):
        """Flaeche R (Ring um Raeume) in Waende je Raumkante teilen. ringe = Polygone, deren Kanten nach aussen zeigen"""
        kanten = []
        for P in ringe:
            r = _ring(P)
            for a, b in zip(r, r[1:] + r[:1]):
                L = math.dist(a, b)
                if L > 0.005: kanten.append((L, a, b))
        kanten.sort(key=lambda k: -round(k[0], 3)); rest = R; aus = []
        for L, a, b in kanten:
            t = ((b[0] - a[0]) / L, (b[1] - a[1]) / L); n = (t[1], -t[0]); e = d * ueber; g = lambda u, v: (a[0] + t[0] * u + n[0] * v, a[1] + t[1] * u + n[1] * v)
            q = Polygon([g(-e, 0), g(L + e, 0), g(L + e, d + 0.001), g(-e, d + 0.001)]).intersection(rest); seg = LineString([a, b])
            for x in _teile(q):
                if x.area < min_f or x.buffer(0.004).intersection(seg).length < min(0.02, L / 2): continue
                y = s._glatt(x)
                if y is None or y.buffer(-min(0.008, d / 5)).is_empty: continue
                aus.append(y); rest = rest.difference(y)
        for x in _teile(rest):                                                 # Ecken, die keiner Kante gehoeren
            if x.area < min_f or x.buffer(-0.008).is_empty: continue
            if rest_ringe and x.area > 0.6: aus += s._zerlegen(x, rest_ringe, d, min_f, ueber); continue      # laengere Stuecke der Aussenwand ohne Raum davor
            voll = lambda i: (lambda q: q.area / max(q.minimum_rotated_rectangle.area, 1e-9) if q.geom_type == 'Polygon' else 0)(unary_union([aus[i].buffer(0.001, join_style=2), x.buffer(0.001, join_style=2)]))
            k = max((i for i in range(len(aus)) if aus[i].buffer(0.003).intersection(x).area > 1e-6), key=voll, default=None)
            u = s._glatt(unary_union([aus[k].buffer(0.001, join_style=2), x.buffer(0.001, join_style=2)]).buffer(-0.001, join_style=2)) if k is not None and aus[k].buffer(0.003).intersects(x) else None
            if u is not None: aus[k] = u
            else:
                y = s._glatt(x)
                if y is not None: aus.append(y)
        return aus
    def _breite(s, p):
        """Dicke und Laenge eines Wandgrundrisses in beliebiger Richtung"""
        r = list(p.minimum_rotated_rectangle.exterior.coords); k = sorted((math.dist(r[0], r[1]), math.dist(r[1], r[2]))); return k[0], k[1]
    def _stil(s, klasse, rgb=None, t=0.):
        n = 'Strom ' + klasse if rgb is None else 'Strom ' + '%02x%02x%02x' % tuple(round(255 * x) for x in rgb) + (f' {t:g}' if t else ''); rgb = rgb or FARBEN.get(klasse, (.75, .75, .75))
        y = next((q for q in s.f.by_type('IfcSurfaceStyle') if q.Name == n), None)
        if not y: f = s.f; y = f.createIfcSurfaceStyle(n, 'BOTH', [f.createIfcSurfaceStyleRendering(f.createIfcColourRgb(None, *(float(x) for x in rgb)), float(t), None, None, None, None, None, None, 'NOTDEFINED')])
        return y
    def _faerben(s, e, klasse=None, rgb=None, t=0.):
        if not e.Representation: return
        for i in e.Representation.Representations[0].Items:
            if not any(y.is_a('IfcStyledItem') for y in s.f.get_inverse(i)): s.f.createIfcStyledItem(i, [s._stil(klasse or e.is_a(), rgb, t)], None)
    def _spaeter(s, e, st, p, h, z0):
        if not hasattr(s, '_warte'): s._warte = []
        s._warte.append((e, st, p, h, z0))
    def _setzen(s):
        """Vorgemerkte Koerper schreiben"""
        w, s._warte = getattr(s, '_warte', []), []; fertig = [(e, st, s._loesung(p, st, h, z0), p) for e, st, p, h, z0 in w]
        for e, st, l, p in fertig:
            s._koerper(e, st, l); s._faerben(e, t=.75 if e.is_a('IfcSpace') else 0.)
            if e.is_a('IfcSpace'): s._pset(e, s.P, dict(Flaeche_Modell=round(p.area, 2)))
            elif e.is_a('IfcWall'): d, L = s._breite(p); s._pset(e, s.P, dict(Dicke=round(d, 3), Laenge=round(L, 3)))
        s._raeume = None
    def _wand_neu(s, st, p, h, art=None, name=None, herkunft='gemessen', schluessel=None, z0=None, aussen=None):
        from ifc_bau import WANDART
        d, L = s._breite(p); art = art or ('massiv' if d > 0.16 else 'leichtbau'); z0 = float(st.Elevation) if z0 is None else z0; nr = 1 + sum(1 for x in s.f.by_type('IfcWall') if (x.Name or '').startswith(f'Wand {kurz(st.Name)}-'))
        if art not in WANDART: raise _fehler('Wandart unbekannt', moeglich=list(WANDART))
        w = s._neu('IfcWall', name or f'Wand {kurz(st.Name)}-{nr:02d}', 'SOLIDWALL' if art == 'massiv' else 'PARTITIONING', schluessel)
        api('spatial.assign_container', s.f, products=[w], relating_structure=st); api('material.assign_material', s.f, products=[w], material=s._material(art))
        s._pset(w, s.P, dict(Herkunft=herkunft, Dicke=round(d, 3), Laenge=round(L, 3), Erfasst_am=datetime.date.today().isoformat())); s._pset(w, 'Pset_WallCommon', dict(IsExternal=bool(aussen))); s._spaeter(w, st, p, h, z0); return w
    def _raum_neu(s, st, p, h, name, code, treppe=False, schluessel=None):
        e = s._neu('IfcSpace', code, 'INTERNAL', schluessel); e.LongName = name[:80]; api('aggregate.assign_object', s.f, products=[e], relating_object=st)
        s._pset(e, s.P, dict(Kuerzel=code, Flaeche_Modell=round(p.area, 2), **(dict(Treppenraum=True) if treppe else {}))); s._spaeter(e, st, p, h, float(st.Elevation)); return e

    # ---- Raeume und Aussenwand
    def raum_anlegen(s, b):
        """geschoss, punkte, name, kuerzel, dicke (0 = ohne Waende), art, treppe"""
        st = s._geschoss(b.get('geschoss')); P = s._punkte(b.get('punkte')); d = _zahl(b.get('dicke', 0.115), 'dicke', 0, 1.0); ra = s._stockraeume(st); bel = s._belegt(st); w = s._gw(st); h = w['hoehe']; F0 = P.area
        hart = unary_union([q for _, q in bel]) if bel else Polygon(); alt = unary_union([r['poly'] for r in ra]) if ra else Polygon()
        if P.intersection(alt).area > max(0.004, 0.03 * F0): raise _fehler('Dort ist schon der Raum ' + max(ra, key=lambda r: r['poly'].intersection(P).area)['name'])
        Q = s._glatt(P.difference(unary_union([hart, alt])))
        if Q is None or Q.area < 0.05: raise _fehler('Dort steht schon eine Wand')
        if Q.interiors: raise _fehler('In der Fläche steht eine frei stehende Wand. Bitte den Raum darum herum zeichnen.')
        name = str(b.get('name') or '').strip() or ('Treppenraum' if b.get('treppe') else f'Raum {len(s.raeume) + 1}'); code = s._kuerzel(b.get('kuerzel'), name); eb = s._einbauten_bei(st)
        if d > 0.01:
            R = Q.buffer(d, join_style=2, mitre_limit=4).difference(unary_union([Q, hart, alt]))
            for p in s._zerlegen(R, [Q], d): s._wand_neu(st, p, h, b.get('art'), herkunft=str(b.get('herkunft', 'gemessen')))
        e = s._raum_neu(st, Q, h, name, code, bool(b.get('treppe')), b.get('schluessel')); s._setzen(); s._nachfuehren(eb); return e.GlobalId

    def aussenwand_anlegen(s, b):
        """punkte = Aussenkante, dicke nach innen; raum=True legt das Innere als Raum an"""
        st = s._geschoss(b.get('geschoss')); O = s._punkte(b.get('punkte')); d = _zahl(b.get('dicke', 0.3), 'dicke', 0.03, 1.0); I = s._glatt(O.buffer(-d, join_style=2, mitre_limit=8)); h = s._gw(st)['hoehe']
        if I is None: raise _fehler('Die Fläche ist für diese Wanddicke zu klein')
        ra = s._stockraeume(st); bel = s._belegt(st); hart = unary_union([q for _, q in bel] + [r['poly'] for r in ra]) if bel or ra else Polygon(); R = O.difference(unary_union([I, hart])); neu = s._zerlegen(R, [I], d * 1.45)
        if not neu: raise _fehler('Dort stehen schon Wände')
        g = [s._wand_neu(st, p, h, b.get('art') or 'massiv', f'Außenwand {kurz(st.Name)}-{i + 1:02d}' if not any((e.Name or '').startswith('Außenwand') for e, _ in bel) else None, aussen=True).GlobalId for i, p in enumerate(neu)]
        if b.get('raum'):
            Q = s._glatt(I.difference(hart))
            if Q is not None: n = str(b.get('name') or 'Innenraum'); s._raum_neu(st, Q, h, n, s._kuerzel(None, n))
        s._setzen(); return g[0]

    def raeume_erkennen(s, b):
        """Von Waenden umschlossene Flaechen ohne Raum bekommen einen"""
        st = s._geschoss(b.get('geschoss')); ra = s._stockraeume(st); W = unary_union([q.buffer(0.012, join_style=2) for _, q in s._belegt(st)]).buffer(-0.012, join_style=2); alt = unary_union([r['poly'].buffer(0.02, join_style=2) for r in ra]) if ra else Polygon(); h = s._gw(st)['hoehe']; neu = []
        for t in _teile(W):
            for i in t.interiors:
                for q in _teile(Polygon(i).difference(unary_union([W, alt]))):
                    q = s._glatt(q)
                    if q is not None and not q.interiors and q.area > float(b.get('min', 0.3)) and not q.buffer(-0.2).is_empty: n = f'Raum {len(s.raeume) + len(neu) + 1}'; c = s._kuerzel(None, n, {x.Name for x in neu}); neu.append(s._raum_neu(st, q, h, n, c))
        if not neu: raise _fehler('Keine umschlossene Fläche ohne Raum gefunden')
        s._setzen(); return neu[0].GlobalId

    def aussparung_anlegen(s, b):
        """Flaeche aus einem Raum herausnehmen: Wandvorsprung, Schacht oder leere Nische. fuellung wand/leer"""
        r = s.raeume.get(str(b.get('raum') or b.get('code') or '').upper()); R = s._punkte(b.get('punkte'))
        if not r: raise _fehler('Raum fehlt')
        st = U.get_aggregate(r['ifc']) or stock_von(r['ifc']); V = s._glatt(R.intersection(r['poly'])); t = [q for q in _teile(r['poly'].difference(R)) if q.area > 0.05]
        if V is None or V.area < 0.002: raise _fehler(f"Die Aussparung liegt nicht in {r['name']}")
        if len(t) != 1 or t[0].interiors: raise _fehler('Die Aussparung würde den Raum teilen oder ein Loch bilden. Sie muss an einer Wand liegen.')
        eb = s._einbauten_bei(st); Q = s._glatt(t[0]); h = s._gw(st)['hoehe'] if s._decke(st) is None else 9.; s._spaeter(r['ifc'], st, Q, h, r['z0']); g = r['ifc']; hv = _zahl(b['hoehe'], 'hoehe', 0.05, 12) if b.get('hoehe') else h
        if str(b.get('fuellung', 'wand')) == 'wand': g = s._wand_neu(st, V, hv, 'massiv' if min(s._breite(V)) > 0.16 else 'leichtbau', str(b.get('name') or '').strip() or f"Vorsprung {r['code']}", z0=r['z0'])
        s._setzen(); s._nachfuehren(eb); return g.GlobalId

    def _eigene(s, st, codes):
        """Waende, die nur an diese Raeume grenzen"""
        ra = s._stockraeume(st); aus = []
        for e in s._bauteile(st, ['IfcWall']):
            p = s._umriss(e)[0].buffer(TOL, join_style=2); n = {r['code'] for r in ra if r['poly'].intersection(p).area > 0.002}
            if n and n <= set(codes): aus.append(e)
        return aus

    def raum_loeschen(s, b):
        """code; waende=True nimmt die Waende mit, die sonst niemand braucht"""
        r = s.raeume.get(str(b.get('code') or '').upper())
        if not r: raise _fehler('Raum fehlt')
        st = U.get_aggregate(r['ifc']) or stock_von(r['ifc']); g = r['ifc'].GlobalId; eb = [(e, p) for e, p in s._einbauten_bei(st) if p.get('Raum') == r['code']]
        if eb and not b.get('einbauten'): raise _fehler(f"In {r['name']} sitzen noch {len(eb)} Einbauten", anzahl=len(eb))
        if b.get('waende'):
            for e in s._eigene(st, [r['code']]):
                if s.auto(st) or not s._aussen(e, s._umriss(e)[0], st): s._weg(e)
        for e, _ in eb: s._weg(e)
        s._weg(r['ifc']); s._raeume = None; return g

    def _schieben(s, e, dx, dy, alle):
        """Ein Bauteil samt Oeffnungen, Fuellungen und Teilen waagrecht verschieben"""
        l = [e] + [h.RelatedOpeningElement for h in getattr(e, 'HasOpenings', ())]; l += [x.RelatedBuildingElement for o in l[1:] for x in o.HasFillings] + [x for r in getattr(e, 'IsDecomposedBy', ()) for x in r.RelatedObjects] + [x for r in getattr(e, 'IsNestedBy', ()) for x in r.RelatedObjects]
        for x in dict.fromkeys(l):
            if x in alle: continue
            alle.add(x); disk = [i for w in (x.Representation.Representations if getattr(x, 'Representation', None) else ()) for i in w.Items if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline')]
            if disk:
                for i in disk:
                    for p in i.Directrix.Points: c = list(p.Coordinates); c[0] += dx; c[1] += dy; p.Coordinates = tuple(c)
            elif x.ObjectPlacement: m = PL.get_local_placement(x.ObjectPlacement); m[0, 3] += dx; m[1, 3] += dy; api('geometry.edit_object_placement', s.f, product=x, matrix=m, should_transform_children=False)
            p = U.get_pset(x, s.P) or {}
            if 'Anschlag_X' in p: s._pset(x, s.P, dict(Anschlag_X=round(p['Anschlag_X'] + dx, 3), Offen_X=round(p['Offen_X'] + dx, 3), Anschlag_Y=round(p['Anschlag_Y'] + dy, 3), Offen_Y=round(p['Offen_Y'] + dy, 3)))
            s._veraendert(x)

    def verschieben(s, b):
        """guids (Raeume, Waende, Treppen, Objekte), dx, dy, dz. Raeume nehmen ihre eigenen Waende, Einbauten und Treppen mit; fehlende Waende entstehen neu"""
        el = [s.hole(g) for g in b.get('guids') or []]; dx, dy, dz = (_zahl(b.get(k, 0), k, -500, 500) for k in ('dx', 'dy', 'dz'))
        if not el or not (dx or dy or dz): raise _fehler('Nichts zu verschieben')
        if dz:
            for e in el:
                if e.is_a('IfcSpace') or e.is_a('IfcWall'): raise _fehler('Räume und Wände stehen auf dem Geschossboden. Die Höhe ändert sich über das Geschoss.')
        fest = [e for e in el if e.is_a('IfcSlab') or e.is_a('IfcRoof') or e.is_a('IfcDoor') or e.is_a('IfcWindow')]
        if fest and not b.get('trotzdem'): raise _fehler(f'„{fest[0].Name}“ lässt sich so nicht verschieben')
        codes = {s.code_von(e) for e in el if e.is_a('IfcSpace')}; ra = [r for c, r in s.raeume.items() if c in codes]; ge = {}
        for r in ra: ge.setdefault(r['geschoss'], []).append(r)
        alle = set(); mit = set(el); naehte = []
        for g, l in ge.items():
            st = next(x for x in s.f.by_type('IfcBuildingStorey') if x.Name == g); cs = {r['code'] for r in l}
            if not s.auto(st) and any(s._aussen(e, s._umriss(e)[0], st) for e in s._eigene(st, cs)) and not b.get('trotzdem'): raise _fehler('Der Raum grenzt an eine Außenwand des eingelesenen Hauses und lässt sich nicht verschieben')
            eig = s._eigene(st, cs); mit |= set(eig); alt = unary_union([r['poly'] for r in l]); d = float(np.median([s._breite(s._umriss(e)[0])[0] for e in eig])) if eig else 0.115
            mit |= {e for e, p in s._einbauten_bei(st) if p.get('Raum') in cs} | {e for e in s._bauteile(st, ['IfcStair']) if alt.buffer(0.05).contains(Polygon(s._flach(e)).centroid if len(s._flach(e)) > 2 else Point(1e6, 0))}; naehte.append((st, cs, d))
        for e in list(mit):
            if e.is_a('IfcWall') and e in el and not any(e in s._eigene(s._stock(e), c) for _, c, _ in naehte): s._innen(e, s._umriss(e)[0], s._stock(e), 'verschieben')
        for e in mit: s._schieben(e, dx, dy, alle)
        for e in mit:
            if not e.is_a('IfcSpace') and not e.is_a('IfcWall'): s._leitungen_nachziehen(e.GlobalId)
        if dz:
            for e in mit: m = PL.get_local_placement(e.ObjectPlacement); m[2, 3] += dz; api('geometry.edit_object_placement', s.f, product=e, matrix=m); s._veraendert(e)
        s._raeume = None
        for st, cs, d in naehte:                                               # neue Lage pruefen, Wandstuecke anpassen, Luecken schliessen
            l = [r for r in s._stockraeume(st) if r['code'] in cs]; rest = [r for r in s._stockraeume(st) if r['code'] not in cs]; M = unary_union([r['poly'] for r in l]); eig = [e for e in mit if e.is_a('IfcWall') and s._stock(e) == st]
            for r in rest:
                if r['poly'].intersection(M).area > 0.004: raise _fehler(f"Dort ist schon der Raum {r['name']}")
            for e, q in s._belegt(st, eig):
                if q.intersection(M).area > 0.004: raise _fehler(f'Dort steht schon „{e.Name}“', bauteil=e.GlobalId)
            fremd = unary_union([q for _, q in s._belegt(st, eig)] + [r['poly'] for r in rest]) if rest or s._belegt(st, eig) else Polygon()
            for e in eig:
                p, u, o = s._umriss(e)
                if p.intersection(fremd).area > 0.002:
                    q = s._glatt(p.difference(fremd))
                    if q is None or q.area < 0.004:
                        if e.HasOpenings: raise _fehler(f'„{e.Name}“ mit Tür oder Fenster läge in einer vorhandenen Wand')
                        s._weg(e)
                    else: s._spaeter(e, st, q, o - u, u)
            s._setzen(); hart = unary_union([q for _, q in s._belegt(st)] + [r['poly'] for r in s._stockraeume(st)]); h = s._gw(st)['hoehe']
            if s.auto(st) and d > 0.01:
                R = M.buffer(d, join_style=2, mitre_limit=4).difference(hart)
                for p in s._zerlegen(R, [r['poly'] for r in l], d, 0.01): s._wand_neu(st, p, h)
                s._setzen()
            s._nachfuehren(s._einbauten_bei(st))
        for e in el:
            if e.is_a('IfcWall') and not e.is_a('IfcSpace') and e not in {x for st, c, _ in naehte for x in s._eigene(st, c)}:
                p = s._umriss(e)[0]; st = s._stock(e)
                for x, q in s._belegt(st, [e]):
                    if q.intersection(p).area > 0.004: raise _fehler(f'Dort steht schon „{x.Name}“', bauteil=x.GlobalId)
        return el[0].GlobalId
    def _flach(s, e):
        v, _ = s.netz(e); from shapely.geometry import MultiPoint
        h = MultiPoint([tuple(x) for x in v[:, :2]]).convex_hull; return list(h.exterior.coords) if h.geom_type == 'Polygon' else []

    def raumkante_verschieben(s, b):
        """code, kante (Nummer im Umriss), um (+ = Raum wird groesser). Bewegt die Waende dahinter mit"""
        r = s.raeume.get(str(b.get('code') or '').upper())
        if not r: raise _fehler('Raum fehlt')
        um = _zahl(b.get('um'), 'um', -20, 20); c = list(r['poly'].exterior.coords)[:-1]; i = int(_zahl(b.get('kante'), 'kante', 0, len(c) - 1)); A, B = c[i], c[(i + 1) % len(c)]; L = math.dist(A, B); n = ((B[1] - A[1]) / L, -(B[0] - A[0]) / L); st = U.get_aggregate(r['ifc'])
        ax = 0 if abs(n[0]) > 0.999 else 1 if abs(n[1]) > 0.999 else None; seg = LineString([A, B])
        an = [e for e, q in s._belegt(st) if e.is_a('IfcWall') and q.buffer(TOL).intersection(seg).length > 0.05 and (ax is None or s._laengs(q) != ax)] if ax is not None else []
        if ax is not None and an:
            ri = next(k for k in 'NOSW' if np.allclose(s.richt[k], np.array([round(n[0]), round(n[1])]) * math.copysign(1, um)))
            for g in [e.GlobalId for e in an]: s.wand_verschieben(dict(guid=g, um=abs(um), richtung=ri))
            return r['ifc'].GlobalId
        q = list(c); v = (n[0] * um, n[1] * um); q[i] = (A[0] + v[0], A[1] + v[1]); q[(i + 1) % len(c)] = (B[0] + v[0], B[1] + v[1]); return s._raumform(r, st, Polygon(q))
    def _raumform(s, r, st, P):
        """Neuer Umriss fuer einen Raum; eigene Waende werden neu gezogen, wo sie nicht mehr passen"""
        if not P.is_valid or P.area < 0.05: raise _fehler('So hätte der Raum keine sinnvolle Form')
        P = orient(P, 1.0); eb = s._einbauten_bei(st); ra = [x for x in s._stockraeume(st) if x['code'] != r['code']]
        for x in ra:
            if x['poly'].intersection(P).area > 0.004: raise _fehler(f"Dort ist schon der Raum {x['name']}")
        eig = [e for e in s._eigene(st, [r['code']])]; stoert = [e for e in eig if s._umriss(e)[0].intersection(P).area > 0.002 or s._umriss(e)[0].distance(P) > 0.02]
        for e in stoert:
            if e.HasOpenings: raise _fehler(f'In „{e.Name}“ sitzt eine Tür oder ein Fenster. Bitte zuerst versetzen oder löschen.')
        for e, q in s._belegt(st, stoert):
            if q.intersection(P).area > 0.004: raise _fehler(f'Dort steht schon „{e.Name}“', bauteil=e.GlobalId)
        d = float(np.median([s._breite(s._umriss(e)[0])[0] for e in eig])) if eig else 0
        for e in stoert: s._weg(e)
        h = s._gw(st)['hoehe'] if s._decke(st) is None else 9.
        if d > 0.01:
            hart = unary_union([q for _, q in s._belegt(st)] + [x['poly'] for x in ra] + [P]); R = P.buffer(d, join_style=2, mitre_limit=4).difference(hart)
            for p in s._zerlegen(R, [P], d): s._wand_neu(st, p, h)
        s._spaeter(r['ifc'], st, P, h, r['z0']); s._setzen(); s._nachfuehren(eb); return r['ifc'].GlobalId
    def raum_form(s, b):
        r = s.raeume.get(str(b.get('code') or '').upper())
        if not r: raise _fehler('Raum fehlt')
        return s._raumform(r, U.get_aggregate(r['ifc']), s._punkte(b.get('punkte')))

    def wand_frei(s, st, A, B, d, art, b):
        """Wand in beliebiger Richtung oder ausserhalb von Raeumen; teilt Raeume, die sie ganz durchquert"""
        L = math.dist(A, B); t = ((B[0] - A[0]) / L, (B[1] - A[1]) / L); n = (t[1], -t[0]); q = d / 2; bel = s._belegt(st); hart = unary_union([x for _, x in bel]) if bel else Polygon()
        g = lambda u, v: (A[0] + t[0] * u + n[0] * v, A[1] + t[1] * u + n[1] * v); e = 0.15 if bel and hart.distance(Point(A)) < 0.05 else 0; e2 = 0.15 if bel and hart.distance(Point(B)) < 0.05 else 0
        W = Polygon([g(-e, -q), g(L + e2, -q), g(L + e2, q), g(-e, q)]).difference(hart); mitte = LineString([A, B]); W = s._glatt(max(_teile(W), key=lambda x: x.intersection(mitte).length, default=Polygon())) if not W.is_empty else None
        if W is None or W.area < 0.004: raise _fehler('Dort steht schon eine Wand')
        h = _zahl(b['hoehe'], 'hoehe', 0.1, 12) if b.get('hoehe') else s._gw(st)['hoehe']; voll = h > s._gw(st)['hoehe'] - 0.3; eb = s._einbauten_bei(st); hr = s._gw(st)['hoehe'] if s._decke(st) is None else 9.
        for r in list(s._stockraeume(st)):
            if not voll or r['poly'].intersection(W).area < 1e-4: continue
            l = sorted((x for x in (s._glatt(y) for y in _teile(r['poly'].difference(W.buffer(0.003, join_style=2)).buffer(0.003, join_style=2).intersection(r['poly']).difference(W))) if x is not None and x.area > 0.05), key=lambda x: -x.area)
            if not l or any(x.interiors for x in l): raise _fehler('Eine Wand mitten im Raum muss an eine andere Wand anschließen')
            s._spaeter(r['ifc'], st, l[0], hr, r['z0'])
            for i, x in enumerate(l[1:]): nm = str(b.get('raumname') or '').strip() or 'Neuer Raum'; s._raum_neu(st, x, hr, nm, s._kuerzel(b.get('raumkuerzel') if not i else None, nm))
        w = s._wand_neu(st, W, h, art, str(b.get('name') or '').strip() or None, str(b.get('herkunft', 'gemessen')), b.get('schluessel')); s._setzen(); s._nachfuehren(eb); return w.GlobalId

    # ---- Treppen
    def treppe_anlegen(s, b):
        """geschoss (unten), stufen [{nr, punkte}], steigungen, optional hoehe, form, name, offen"""
        st = s._geschoss(b.get('geschoss')); l = b.get('stufen') or []; w = s._gw(st); s_ = s._stapel(); i = s_.index(st); H = _zahl(b['hoehe'], 'hoehe', 0.2, 12) if b.get('hoehe') else float(s_[i + 1].Elevation) - float(st.Elevation) if i + 1 < len(s_) else w['hoehe'] + 0.2; n = int(_zahl(b.get('steigungen', len(l) + 1), 'steigungen', 2, 60)); r = H / n
        if not l: raise _fehler('Die Treppe hat keine Stufen')
        if not 0.1 <= r <= 0.3: raise _fehler(f'Die Steigung wäre {_k(r * 100)} cm. Bitte die Zahl der Stufen ändern.')
        f = s.f; e = s._neu('IfcStair', str(b.get('name') or '').strip() or f'Treppe {kurz(st.Name)}' + (f'-{kurz(s_[i + 1].Name)}' if i + 1 < len(s_) else ''), str(b.get('form') or 'NOTDEFINED'), b.get('schluessel'))
        api('spatial.assign_container', f, products=[e], relating_structure=st); s._stufen_bauen(e, st, b, l, n, r, H); s._faerben(e); return e.GlobalId
    def _stufen_bauen(s, e, st, b, l, n, r, H):
        f = s.f; k = []
        for q in l:
            nr = int(_zahl(q.get('nr'), 'nr', 1, 60)); p = s._punkte(q.get('punkte'), klein=0.008); oben = nr * r; dick = min(0.05 if b.get('offen') else r + 0.03, oben); c = [f.createIfcCartesianPoint((float(x), float(y))) for x, y in _ring(p)]
            k.append(f.createIfcExtrudedAreaSolid(f.createIfcArbitraryClosedProfileDef('AREA', None, f.createIfcPolyline(c + [c[0]])), f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., float(oben - dick))), None, None), f.createIfcDirection((0., 0., 1.)), float(dick)))
        s._koerper(e, st, k); s._pset(e, s.P, dict(Steigungen=n, Steigung=round(r, 4), Stufen=len(l), Hoehe=round(H, 3), Herkunft=str(b.get('herkunft', 'gemessen'))))
        m = b.get('mass')
        if isinstance(m, dict): s._pset(e, 'Strom_Treppe', dict(Mass=json.dumps({k: v for k, v in m.items() if k in ('form', 'breite', 'tiefe', 'lauf', 'steigungen', 'wendel', 'spiegeln', 'dreh', 'umkehren', 'offen') and isinstance(v, (str, int, float, bool))}, ensure_ascii=False)[:1000]))
    def treppe_aendern(s, b):
        """Treppe nach neuen Angaben aufbauen, Name und GUID bleiben: stufen, steigungen, mass, form, offen, name"""
        e = s.hole(b.get('guid'))
        if not e.is_a('IfcStair'): raise _fehler('Das ist keine Treppe')
        if str(b.get('name') or '').strip(): e.Name = str(b['name']).strip()[:120]
        l = b.get('stufen')
        if not l: return e.GlobalId
        st = s._stock(e); v = None
        try: v = s.netz(e)[0]
        except RuntimeError: pass
        s_ = s._stapel(); i = s_.index(st); H = float((U.get_pset(e, s.P) or {}).get('Hoehe') or 0); r0 = float((U.get_pset(e, s.P) or {}).get('Steigung') or 0)
        if not 0.3 < H < 12 or r0 == 0: H = float(s_[i + 1].Elevation) - float(st.Elevation) if i + 1 < len(s_) else float(v[:, 2].max()) - float(st.Elevation)
        n = int(_zahl(b.get('steigungen', len(l) + 1), 'steigungen', 2, 60)); r = H / n
        if not 0.1 <= r <= 0.3: raise _fehler(f'Die Steigung wäre {_k(r * 100)} cm. Bitte die Zahl der Stufen ändern.')
        for x in [x for q in getattr(e, 'IsDecomposedBy', ()) for x in q.RelatedObjects]: api('root.remove_product', s.f, product=x)      # Laeufe eingelesener Treppen
        if e.is_a('IfcStair') and b.get('form'):
            try: e.PredefinedType = str(b['form'])
            except Exception: pass
        s._stufen_bauen(e, st, b, l, n, r, H); return e.GlobalId

    # ---- Dach
    def _daecher(s, st):
        """Dachebenen eines Geschosses: [(e, a, b, c, codes)] mit z = a x + b y + c (Weltkoordinaten)"""
        aus = []
        for e in s.f.by_type('IfcRoof'):
            p = U.get_pset(e, 'Strom_Dach')
            if not p or stock_von(e) != st: continue
            r, t = math.radians(p['Richtung']), math.tan(math.radians(p['Neigung'])); a, b = math.cos(r) * t, math.sin(r) * t
            aus.append((e, a, b, float(st.Elevation) + p['Hoehe'] - a * p['X'] - b * p['Y'], [c for c in str(p.get('Raeume') or '').split(',') if c], p))
        return aus
    def _kappen(s, st, poly, koerper):
        """Koerper unter die Dachebenen des Geschosses schneiden"""
        f = s.f
        for e, a, b, c, codes, p in s._daecher(st):
            if codes:
                nah = [r['code'] for r in s._stockraeume(st) if r['poly'].buffer(TOL).intersection(poly).area > 0.002]
                if nah and not set(nah) & set(codes): continue
            x0, y0, x1, y1 = poly.bounds
            if min(a * x + b * y + c for x in (x0, x1) for y in (y0, y1)) > float(st.Elevation) + s._gw(st)['hoehe'] + 0.005: continue
            z = c - float(st.Elevation); L = math.sqrt(a * a + b * b + 1); n = (-a / L, -b / L, 1 / L); mx, my = (x0 + x1) / 2, (y0 + y1) / 2
            eb = f.createIfcPlane(f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((float(mx), float(my), float(a * mx + b * my + z))), f.createIfcDirection(tuple(float(q) for q in n)), None))
            koerper = [f.createIfcBooleanClippingResult('DIFFERENCE', k, f.createIfcHalfSpaceSolid(eb, False)) for k in koerper]
        return koerper
    def dach_anlegen(s, b):
        """geschoss, von/nach (Startlinie), neigung in Grad, hoehe der Startlinie ueber dem Fussboden, richtung in Grad (sonst nach innen), dicke, raeume"""
        st = s._geschoss(b.get('geschoss')); f = s.f
        if s._decke(st) is not None: raise _fehler('Dieses Geschoss hat schon Dachschrägen aus dem eingelesenen Modell')
        try: A, B = ([_zahl(q, 'Punkt', -1e4, 1e4) for q in b[k]] for k in ('von', 'nach')); L = math.dist(A, B); assert L > 0.03
        except (KeyError, TypeError, ValueError, AssertionError): raise _fehler('Startlinie des Dachs fehlt')
        ne, ho, d = _zahl(b.get('neigung', 35), 'neigung', 0, 80), _zahl(b.get('hoehe', 1.0), 'hoehe', -15, 15), _zahl(b.get('dicke', 0.25), 'dicke', 0.02, 1); codes = [str(c).upper() for c in b.get('raeume') or [] if str(c).upper() in s.raeume]; ra = [r for r in s._stockraeume(st) if not codes or r['code'] in codes]
        if not ra: raise _fehler('Das Geschoss hat noch keine Räume')
        G = unary_union([r['poly'] for r in ra]); n = (-(B[1] - A[1]) / L, (B[0] - A[0]) / L); c = G.centroid; mx, my = (A[0] + B[0]) / 2, (A[1] + B[1]) / 2
        ri = _zahl(b['richtung'], 'richtung', -720, 720) if b.get('richtung') not in (None, '') else math.degrees(math.atan2(*(n[::-1] if n[0] * (c.x - mx) + n[1] * (c.y - my) >= 0 else (-n[1], -n[0]))))
        e = s._neu('IfcRoof', str(b.get('name') or '').strip() or f'Dachfläche {1 + len(s.f.by_type("IfcRoof"))}', 'SHED_ROOF', b.get('schluessel')); api('spatial.assign_container', f, products=[e], relating_structure=st); api('geometry.edit_object_placement', f, product=e, matrix=np.eye(4))
        s._pset(e, 'Strom_Dach', dict(X=round(mx, 4), Y=round(my, 4), Laenge=round(L, 4), Richtung=round(ri % 360, 3), Neigung=ne, Hoehe=ho, Dicke=d, Raeume=','.join(codes))); s._dach_neu(st); return e.GlobalId
    def dach_aendern(s, b):
        e = s.hole(b.get('guid')); p = U.get_pset(e, 'Strom_Dach')
        if not p: raise _fehler('Nur selbst gezeichnete Dachflächen lassen sich hier ändern')
        w = {}; hat = lambda k: b.get(k) not in (None, '')
        for k, z, lo, hi in (('neigung', 'Neigung', 0, 80), ('hoehe', 'Hoehe', -15, 15), ('dicke', 'Dicke', 0.02, 1), ('richtung', 'Richtung', -720, 720), ('x', 'X', -1e4, 1e4), ('y', 'Y', -1e4, 1e4)):
            if hat(k): w[z] = _zahl(b[k], k, lo, hi)
        if 'raeume' in b: w['Raeume'] = ','.join(str(c).upper() for c in b['raeume'] or [])
        if hat('name'): e.Name = str(b['name'])[:60]
        if w: s._pset(e, 'Strom_Dach', w); s._dach_neu(stock_von(e))
        return e.GlobalId
    def dach_loeschen(s, b):
        e = s.hole(b.get('guid'))
        if not U.get_pset(e, 'Strom_Dach'): raise _fehler('Nur selbst gezeichnete Dachflächen lassen sich hier löschen')
        st = stock_von(e); g = e.GlobalId; s._weg(e); s._dach_neu(st); return g
    def _dach_neu(s, st):
        """Nach einer Aenderung am Dach: alle Waende und Raeume neu kappen, Dachplatten neu legen"""
        w = s._gw(st); z0 = float(st.Elevation); f = s.f
        for r in list(s._stockraeume(st)): s._spaeter(r['ifc'], st, r['poly'], w['hoehe'], r['z0'])
        for e in s._bauteile(st, ['IfcWall']):
            p, u, o = s._umriss(e); hw = float((U.get_pset(e, s.P) or {}).get('Hoehe_Soll') or 0) or (w['hoehe'] if o - u > w['hoehe'] - 0.02 or (U.get_pset(e, 'Strom_Gekappt') or {}).get('Ja') else o - u); s._spaeter(e, st, p, hw, u)
            if hw == w['hoehe']: s._pset(e, 'Strom_Gekappt', dict(Ja=True))
        s._setzen(); D = s._daecher(st); alle = unary_union([s._umriss(e)[0].buffer(0.02, join_style=2) for e in s._bauteile(st, ['IfcWall'])] + [r['poly'].buffer(0.02, join_style=2) for r in s._stockraeume(st)]).buffer(-0.02, join_style=2)
        for e, a, b, c, codes, p in D:
            G = alle if not codes else unary_union([r['poly'].buffer(0.12, join_style=2) for r in s._stockraeume(st) if r['code'] in codes]); g = math.hypot(a, b)
            x0, y0, x1, y1 = G.bounds; R = 200.
            def halb(A, B, C):                                                 # Halbebene A x + B y <= C
                N = math.hypot(A, B)
                if N < 1e-9: return None if C >= 0 else Polygon()
                n = (A / N, B / N); q = (n[0] * C / N, n[1] * C / N); t = (-n[1], n[0]); return Polygon([(q[0] + t[0] * R, q[1] + t[1] * R), (q[0] - t[0] * R, q[1] - t[1] * R), (q[0] - t[0] * R - n[0] * R, q[1] - t[1] * R - n[1] * R), (q[0] + t[0] * R - n[0] * R, q[1] + t[1] * R - n[1] * R)])
            for h in [halb(a, b, z0 + w['hoehe'] - c)] + [halb(a - A, b - B, C - c) for x, A, B, C, k, _ in D if x != e and (not k or not codes or set(k) & set(codes))]:
                if h is not None: G = G.intersection(h)
            t = [q for q in _teile(G.buffer(0)) if q.area > 0.05]; items = []; nr = math.sqrt(a * a + b * b + 1); d = p['Dicke'] * nr
            for q in t:                                                        # Platte als Schraegprisma: Grundriss, unten Dachebene, oben Dachebene + Dicke
                r = _ring(q); pu = [f.createIfcCartesianPoint((float(x), float(y), float(a * x + b * y + c))) for x, y in r]; po = [f.createIfcCartesianPoint((float(x), float(y), float(a * x + b * y + c + d))) for x, y in r]; F = lambda l: f.createIfcFace([f.createIfcFaceOuterBound(f.createIfcPolyLoop(l), True)]); m = len(r)
                items.append(f.createIfcFacetedBrep(f.createIfcClosedShell([F(pu[::-1]), F(po)] + [F([pu[i], pu[(i + 1) % m], po[(i + 1) % m], po[i]]) for i in range(m)])))
            if not items: raise _fehler('Diese Dachfläche liegt nirgends unter der Geschosshöhe. Bitte Neigung oder Starthöhe ändern.')
            if e.Representation:
                rep = e.Representation.Representations[0]; weg = list(rep.Items); rep.Items = items
                for i in weg:
                    for y in list(f.get_inverse(i)):
                        if y.is_a('IfcStyledItem'): f.remove(y)
                    U.remove_deep2(f, i)
            else: e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'Brep', items)])
            s._veraendert(e); s._faerben(e)

    # ---- Boden von selbst
    def boden_nachfuehren(s):
        """In Geschossen mit Automatik: Boden unter Raeumen und Waenden, mit Loch fuer die Treppe von unten"""
        l = s._stapel()
        for i, st in enumerate(l):
            w = s._gw(st)
            if not w['auto']: continue
            e = next((x for x in s._bauteile(st, ['IfcSlab']) if (U.get_pset(x, 'Strom_Boden') or {}).get('Automatik')), None); t = [s._umriss(x)[0].buffer(0.03, join_style=2) for x in s._bauteile(st, ['IfcWall'])] + [r['poly'].buffer(0.03, join_style=2) for r in s._stockraeume(st)]; z = float(st.Elevation); G = unary_union(t).buffer(-0.03, join_style=2) if t else Polygon()
            G = unary_union([Polygon(q.exterior) for q in _teile(G)]) if not G.is_empty else G
            if i and not G.is_empty:
                loch = [Polygon(s._flach(x)) if len(s._flach(x)) > 2 else Polygon() for x in s._bauteile(l[i - 1], ['IfcStair']) if float(s.netz(x)[0][:, 2].max()) > z - 0.45]; G = G.difference(unary_union(loch).buffer(0.0, join_style=2)) if loch else G
            q = [x for x in _teile(set_precision(G, 0.001)) if x.area > 0.02]
            if w['boden'] < 0.005 or not q:
                if e: s._weg(e)
                continue
            kz = json.dumps([w['boden'], z, sorted([[round(a, 3), round(b, 3)] for a, b in x.exterior.coords] + [[round(a, 3), round(b, 3)] for h in x.interiors for a, b in h.coords] for x in q)]); import hashlib; kz = hashlib.sha1(kz.encode()).hexdigest()[:16]
            if e and (U.get_pset(e, 'Strom_Boden') or {}).get('Kennung') == kz: continue
            if not e: e = s._neu('IfcSlab', f'Boden {kurz(st.Name)}', 'BASESLAB' if not i else 'FLOOR', None); api('spatial.assign_container', s.f, products=[e], relating_structure=st)
            f = s.f; it = []
            for x in q:
                L = lambda r: (lambda c: f.createIfcPolyline(c + [c[0]]))([f.createIfcCartesianPoint((float(a), float(b))) for a, b in list(r.coords)[:-1]]); x = orient(x, 1.0); lo = [r for r in x.interiors if Polygon(r).area > 0.01]
                pr = f.createIfcArbitraryProfileDefWithVoids('AREA', None, L(x.exterior), [L(r) for r in lo]) if lo else f.createIfcArbitraryClosedProfileDef('AREA', None, L(x.exterior)); it.append(f.createIfcExtrudedAreaSolid(pr, f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., -float(w['boden']))), None, None), f.createIfcDirection((0., 0., 1.)), float(w['boden'])))
            s._koerper(e, st, it); s._faerben(e); s._pset(e, 'Strom_Boden', dict(Automatik=True, Kennung=kz, Dicke=w['boden'], Flaeche=round(sum(x.area for x in q), 2)))

    # ---- Kopieren zwischen Geschossen
    def _randwaende(s, st):
        """Waende, die mit einer Laengsseite am Rand des Geschosses liegen"""
        w = {e: s._umriss(e)[0] for e in s._bauteile(st, ['IfcWall'])}
        G = unary_union([p.buffer(.03, join_style=2) for p in w.values()] + [r['poly'].buffer(.03, join_style=2) for r in s._stockraeume(st)]).buffer(-.03, join_style=2)
        R = unary_union([q.exterior for q in _teile(G)]).buffer(.02) if not G.is_empty else Polygon(); aus = {}
        for e, p in w.items():
            d, L = s._breite(p); x = p.exterior.intersection(R)
            if x.length > 0.45 * L: aus[e] = p
            elif x.length > d + 0.15:                                          # nur ein Stueck liegt aussen, z. B. an einem Versatz
                q = s._glatt(p.intersection(x.buffer(d * 1.05, cap_style=3, join_style=2)))
                if q is not None: aus[e] = q
        if aus:                                                                # Ecken schliessen, die zu einer Innenwand gehoeren
            d = min(s._breite(p)[0] for p in aus.values()); fehlt = G.difference(G.buffer(-d, join_style=2, mitre_limit=8)).difference(unary_union(list(aus.values())))
            for i, x in enumerate(_teile(fehlt)):
                if x.area < 0.002 or x.buffer(-0.01).is_empty: continue
                k = next((e for e, p in aus.items() if (lambda u: u.geom_type == 'Polygon' and u.area > .995 * u.minimum_rotated_rectangle.area)(unary_union([p.buffer(.001, join_style=2), x.buffer(.001, join_style=2)]))), None); q = s._glatt(unary_union([aus[k].buffer(.001, join_style=2), x.buffer(.001, join_style=2)]).buffer(-.001, join_style=2)) if k is not None else s._glatt(x)
                if q is not None: aus[k if k is not None else i] = q
        return aus
    def geschoss_kopieren(s, b):
        """von, nach, was: aussenwand | waende | alles (Raeume und Waende, ohne Einbauten)"""
        v, n = s._geschoss(b.get('von')), s._geschoss(b.get('nach')); was = str(b.get('was', 'aussenwand')); h = s._gw(n)['hoehe']; bel = s._belegt(n); hart = unary_union([q for _, q in bel] + [r['poly'] for r in s._stockraeume(n)]) if bel or s._stockraeume(n) else Polygon(); neu = []
        rand = s._randwaende(v); quelle = [(p, True) for p in rand.values()] if was == 'aussenwand' else [(s._umriss(e)[0], e in rand) for e in s._bauteile(v, ['IfcWall'])]
        for p, aus in quelle:
            q = s._glatt(p.difference(hart)) if not hart.is_empty else p
            if q is not None and q.area > 0.004: neu.append(s._wand_neu(n, q, h, 'massiv' if min(s._breite(q)) > 0.16 else 'leichtbau', aussen=aus))
        if was == 'alles':
            for r in list(s._stockraeume(v)):
                q = s._glatt(r['poly'].difference(hart)) if not hart.is_empty else r['poly']
                if q is not None and q.area > 0.1: neu.append(s._raum_neu(n, q, h, r['name'], s._kuerzel(None, r['name'], {x.Name for x in neu if x.is_a('IfcSpace')})))
        if not neu: raise _fehler('Es gab nichts zu übernehmen')
        s._setzen(); return neu[0].GlobalId

    ZEICHNEN = ('geschoss_anlegen', 'geschoss_aendern', 'geschoss_loeschen', 'geschoss_kopieren', 'nullhoehe', 'raum_anlegen', 'raum_loeschen', 'raum_form', 'raumkante_verschieben', 'raeume_erkennen', 'aussenwand_anlegen', 'aussparung_anlegen', 'verschieben', 'treppe_anlegen', 'treppe_aendern', 'dach_anlegen', 'dach_aendern', 'dach_loeschen')
