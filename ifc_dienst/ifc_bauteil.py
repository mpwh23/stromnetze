# -*- coding: utf-8 -*-
"""STROM184: Jedes Bauteil eines eingelesenen Modells nachbessern: Name, Masse, Lage, loeschen; Annahmen bestaetigen oder berichtigen."""
import datetime
import ifcopenshell, ifcopenshell.api
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from ifc_bau import _fehler, _zahl, stock_von

api = ifcopenshell.api.run
ACHSE = {'x': 0, 'y': 1, 'z': 2}


class Bauteil:
    BAUTEIL = ('aufnahme_setzen', 'annahme_klaeren', 'bauteil_aendern', 'bauteil_mass', 'bauteil_schieben', 'bauteil_loeschen')

    def _teil(s, g, nur_form=False):
        e = s.hole(g)
        if not e.is_a('IfcProduct') or e.is_a('IfcSpatialStructureElement') and not e.is_a('IfcSpace') or e.is_a('IfcOpeningElement') or e.is_a('IfcDistributionPort'): raise _fehler('Das ist kein Bauteil')
        if nur_form:
            if e.is_a('IfcSpace') or e.is_a('IfcWall'): raise _fehler('Räume und Wände ändert man mit den Werkzeugen im Blueprint')
            if e.is_a('IfcDoor') or e.is_a('IfcWindow'): raise _fehler('Türen und Fenster ändert man über ihre Öffnung')
        return e

    def aufnahme_setzen(s, b):
        """Wand fertig aufgenommen (alle Auslaesse eingetragen) oder wieder offen: ort, fertig"""
        r, w = s.wand(str(b.get('ort') or '')); k = w['code'].split('-', 1)[1]; s._pset(r['ifc'], 'Strom_Aufnahme', {k: f'{datetime.date.today():%d.%m.%Y}' if b.get('fertig', True) else ''})      # leer statt loeschen: ein Eigenschaftssatz darf nicht leer werden
        return r['ifc'].GlobalId
    def _aufgenommen(s, r):
        p = U.get_pset(r['ifc'], 'Strom_Aufnahme') or {}; return [w['code'] for w in r['waende'] if p.get(w['code'].split('-', 1)[1])]
    def _annahmenliste(s):
        aus = []
        for e in s.f.by_type('IfcProduct'):
            if e.is_a('IfcAnnotation'): continue
            t = (U.get_pset(e, s.P) or {}).get('Annahme')
            if t: c = stock_von(e) or U.get_aggregate(e); aus.append(dict(guid=e.GlobalId, name=getattr(e, 'LongName', None) or e.Name or '', klasse=e.is_a(), geschoss=c.Name if c else None, text=str(t)))
        return aus

    def annahme_klaeren(s, b):
        """Eine angenommene Angabe wurde nachgesehen: 'ergebnis' ist frei, z. B. 'gemessen 12 cm'. Die Annahme verschwindet, die Bestaetigung bleibt am Bauteil."""
        e = s._teil(b.get('guid')); p = U.get_pset(e, s.P) or {}; t = p.get('Annahme')
        if not t: raise _fehler(f'„{e.Name}“ hat keine offene Annahme')
        r = str(b.get('ergebnis') or 'stimmt').strip()[:400]; alt = p.get('Bestaetigt'); neu = f'{datetime.date.today():%d.%m.%Y}: {r} (vorher angenommen: {t})'
        s._pset(e, s.P, dict(Annahme=None, Bestaetigt=f'{alt}; {neu}' if alt else neu)); return e.GlobalId

    def bauteil_aendern(s, b):
        e = s._teil(b.get('guid')); n = b.get('name')
        if n is not None:
            n = str(n).strip()[:120]
            if not n: raise _fehler('Der Name darf nicht leer sein')
            if e.is_a('IfcSpace'): raise _fehler('Räume benennt man über „Raum ändern“')
            e.Name = n
        if b.get('beschreibung') is not None: e.Description = str(b['beschreibung']).strip()[:500] or None
        return e.GlobalId

    # ---- Form
    def _dehnen(s, e, a, k, f):
        """Alle Koerper von e entlang der Weltachse a um den Faktor k dehnen, der Punkt f bleibt stehen"""
        A = np.zeros(3); A[a] = 1; M0 = PL.get_local_placement(e.ObjectPlacement); I0 = np.linalg.inv(M0); zahl = 0
        for rep in e.Representation.Representations if e.Representation else ():
            if rep.RepresentationIdentifier != 'Body': continue
            for it in rep.Items:
                if not it.is_a('IfcExtrudedAreaSolid'): raise _fehler(f'Die Form von „{e.Name}“ lässt sich nicht nach Maß ändern. Bitte löschen und neu zeichnen.')
                if any(q.is_a('IfcShapeRepresentation') and q.id() != rep.id() for q in s.f.get_inverse(it)) or getattr(rep, 'RepresentationMap', ()): raise _fehler(f'„{e.Name}“ teilt sich die Form mit anderen Bauteilen')
                P = PL.get_axis2placement(it.Position) if it.Position else np.eye(4); M = M0 @ P; r = M[:3, :3] @ np.array([*it.ExtrudedDirection.DirectionRatios, 0, 0][:3], float); r /= np.linalg.norm(r); c = abs(float(r @ A))
                if c > .9995:
                    it.Depth = float(it.Depth) * k; o = M[:3, 3].copy(); o[a] = f + k * (o[a] - f)
                    lo = I0 @ np.array([*o, 1]); alt = it.Position; it.Position = s.f.createIfcAxis2Placement3D(s.f.createIfcCartesianPoint(tuple(float(x) for x in lo[:3])), alt.Axis if alt else None, alt.RefDirection if alt else None)
                elif c < .02:
                    pr = it.SweptArea
                    if pr.is_a('IfcRectangleProfileDef') and not pr.is_a('IfcRoundedRectangleProfileDef') and not pr.is_a('IfcRectangleHollowProfileDef'):
                        x, y = pr.XDim / 2, pr.YDim / 2; Q = PL.get_axis2placement(pr.Position) if pr.Position else np.eye(4); l = [(Q @ np.array([u, v, 0, 1]))[:2] for u, v in ((-x, -y), (x, -y), (x, y), (-x, y))]; innen = []
                    elif pr.is_a('IfcArbitraryClosedProfileDef') and pr.OuterCurve.is_a('IfcPolyline'):
                        l = [np.array(p.Coordinates[:2], float) for p in pr.OuterCurve.Points]; l = l[:-1] if len(l) > 1 and np.allclose(l[0], l[-1]) else l; ik = list(pr.InnerCurves) if pr.is_a('IfcArbitraryProfileDefWithVoids') else []
                        if any(not q.is_a('IfcPolyline') for q in ik): raise _fehler(f'Die Form von „{e.Name}“ lässt sich nicht nach Maß ändern')
                        innen = [[np.array(p.Coordinates[:2], float) for p in q.Points][:-1] for q in ik]
                    else: raise _fehler(f'Die Form von „{e.Name}“ lässt sich nicht nach Maß ändern')
                    d = (M[:3, :3].T @ A)[:2]
                    def neu(p): w = float((M @ np.array([p[0], p[1], 0, 1]))[a]); return p + d * (k - 1) * (w - f)
                    def linie(q): z = [s.f.createIfcCartesianPoint((float(p[0]), float(p[1]))) for p in map(neu, q)]; return s.f.createIfcPolyline(z + z[:1])
                    it.SweptArea = s.f.createIfcArbitraryProfileDefWithVoids('AREA', pr.ProfileName, linie(l), [linie(q) for q in innen]) if innen else s.f.createIfcArbitraryClosedProfileDef('AREA', pr.ProfileName, linie(l))
                else: raise _fehler(f'„{e.Name}“ steht schräg und lässt sich so nicht nach Maß ändern')
                zahl += 1
        return zahl
    def bauteil_mass(s, b):
        """achse x, y oder z; mass = neues Aussenmass in m; fest = min, max oder mitte: welche Seite stehen bleibt"""
        e = s._teil(b.get('guid'), True); a = ACHSE.get(b.get('achse'))
        if a is None: raise _fehler('Achse x, y oder z angeben')
        if e.is_a('IfcStair') or e.is_a('IfcStairFlight'): raise _fehler('Eine Treppe hat ihre eigenen Stufen. Bitte löschen und neu zeichnen.')
        v = s.netz(e)[0]; lo, hi = float(v[:, a].min()), float(v[:, a].max()); neu = _zahl(b.get('mass'), 'mass', .002, 200)
        if hi - lo < 1e-4: raise _fehler('In dieser Richtung hat das Bauteil keine Ausdehnung')
        f = {'min': lo, 'max': hi, 'mitte': (lo + hi) / 2}.get(b.get('fest') or 'min')
        if f is None: raise _fehler('fest: min, max oder mitte')
        k = neu / (hi - lo)
        if not s._dehnen(e, a, k, f): raise _fehler(f'„{e.Name}“ hat keine Form, die sich ändern lässt')
        for h in getattr(e, 'HasOpenings', ()):                                  # Aussparungen gehen mit, damit sie weiter durchreichen
            if a == 2:
                try: s._dehnen(h.RelatedOpeningElement, a, k, f)
                except Exception: pass
        s._veraendert(e); s._pset(e, s.P, dict(Mass_geaendert=f'{datetime.date.today():%d.%m.%Y}: {"XYZ"[a]} {hi - lo:.3f} auf {neu:.3f} m')); return e.GlobalId
    def bauteil_schieben(s, b):
        e = s._teil(b.get('guid'), True); d = [_zahl(b.get(k, 0), k, -100, 100) for k in ('dx', 'dy', 'dz')]
        if not any(d): raise _fehler('Nichts zu verschieben')
        if d[0] or d[1]: s._schieben(e, d[0], d[1], set())
        if d[2]:
            for x in [e] + [h.RelatedOpeningElement for h in getattr(e, 'HasOpenings', ())]:
                m = PL.get_local_placement(x.ObjectPlacement); m[2, 3] += d[2]; api('geometry.edit_object_placement', s.f, product=x, matrix=m)
        s._veraendert(e); s._leitungen_nachziehen(e.GlobalId); return e.GlobalId
    def bauteil_loeschen(s, b):
        e = s._teil(b.get('guid')); g = e.GlobalId
        if e.is_a('IfcSpace'): return s.raum_loeschen(dict(code=s.code_von(e)))
        if e.is_a('IfcWall'): return s.wand_loeschen(dict(guid=g))
        if e.is_a('IfcDoor') or e.is_a('IfcWindow'): return s.oeffnung_loeschen(dict(guid=g))
        if e.is_a('IfcAnnotation'): return s.punkt_loeschen(dict(guid=g))
        l = s._an(g)
        if l and not b.get('leitungen'): raise _fehler(f'An „{e.Name}“ hängen noch {len(l)} Verbindungen', anzahl=len(l))
        for q in l: s._weg(q)
        s._weg(e); return g
