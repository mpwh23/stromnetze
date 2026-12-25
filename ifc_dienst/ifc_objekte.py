# -*- coding: utf-8 -*-
"""STROM184: Objekte mit Typ und Anschluessen, Verbindungen ueber Raeume und Geschosse, offene Punkte, Fotos. Alles steht im IFC."""
import datetime, hashlib, heapq, json, math, re
import ifcopenshell, ifcopenshell.api
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely.geometry import LineString, MultiPoint, Point, Polygon, box
from shapely.ops import unary_union
from ifc_bau import TOL, _fehler, _k, _zahl, stock_von

api = ifcopenshell.api.run
# Kategorie eines Objekts -> (IFC-Klasse, PredefinedType, Farbe)
OBJEKTART = {'heizung': ('IfcUnitaryEquipment', 'NOTDEFINED', (.88, .90, .92)), 'speicher': ('IfcTank', 'STORAGE', (.80, .84, .90)), 'elektro': ('IfcElectricAppliance', 'NOTDEFINED', (.93, .93, .95)), 'sanitaer': ('IfcSanitaryTerminal', 'NOTDEFINED', (.96, .97, .98)), 'moebel': ('IfcFurniture', 'NOTDEFINED', (.76, .62, .46)),
             'solar': ('IfcSolarDevice', 'SOLARPANEL', (.15, .20, .33)), 'lueftung': ('IfcUnitaryEquipment', 'AIRHANDLER', (.84, .90, .88)), 'aussen': ('IfcBuildingElementProxy', 'NOTDEFINED', (.62, .66, .60)), 'sonstiges': ('IfcBuildingElementProxy', 'NOTDEFINED', (.75, .73, .78))}
KAT = {'IfcWall': 'waende', 'IfcCurtainWall': 'waende', 'IfcSlab': 'decken', 'IfcCovering': 'decken', 'IfcRoof': 'dach', 'IfcStair': 'treppen', 'IfcStairFlight': 'treppen', 'IfcRamp': 'treppen', 'IfcRampFlight': 'treppen', 'IfcRailing': 'treppen', 'IfcDoor': 'tueren', 'IfcWindow': 'fenster',
       'IfcBeam': 'tragwerk', 'IfcColumn': 'tragwerk', 'IfcMember': 'tragwerk', 'IfcPlate': 'tragwerk', 'IfcFooting': 'tragwerk', 'IfcPile': 'tragwerk', 'IfcChimney': 'tragwerk', 'IfcElementAssembly': 'tragwerk', 'IfcBuildingElementPart': 'tragwerk', 'IfcSpace': 'raeume', 'IfcSite': 'gelaende', 'IfcGeographicElement': 'gelaende',
       'IfcElectricDistributionBoard': 'verteiler', 'IfcDistributionBoard': 'verteiler', 'IfcAnnotation': 'punkte'}
AUSLASS = ('IfcOutlet', 'IfcSwitchingDevice', 'IfcLightFixture', 'IfcLamp', 'IfcJunctionBox', 'IfcSensor', 'IfcAlarm', 'IfcAirTerminal', 'IfcValve', 'IfcFlowMeter', 'IfcController', 'IfcUnitaryControlElement', 'IfcActuator', 'IfcStackTerminal', 'IfcWasteTerminal', 'IfcCommunicationsAppliance', 'IfcAudioVisualAppliance', 'IfcFireSuppressionTerminal')
STATUS, PUNKTART = ('offen', 'in arbeit', 'erledigt'), ('messen', 'foto', 'frage', 'pruefen', 'aufgabe', 'app')

def kategorie(e, auslass=False):
    for k, v in KAT.items():
        if e.is_a(k): return 'dach' if k == 'IfcSlab' and e.PredefinedType == 'ROOF' else v
    if e.is_a('IfcFlowSegment') or e.is_a('IfcDistributionPort') or (e.is_a('IfcFlowFitting') and not e.is_a('IfcJunctionBox') and not auslass): return 'leitungen'
    if auslass or any(e.is_a(k) for k in AUSLASS): return 'auslaesse'
    return 'objekte'


def _schatten(t):
    """Umriss eines feinen Netzes von oben auf einem Raster von 1 bis 2 cm; None, wenn das nichts Brauchbares ergibt"""
    lo, hi = t.reshape(-1, 2).min(0), t.reshape(-1, 2).max(0); k = max(.01, float((hi - lo).max()) / 160); n = np.ceil((hi - lo) / k).astype(int) + 1; G = np.zeros(n + 2, bool)
    if len(t) > 60000 or n.min() < 2: return None
    for q in (t - lo) / k + 1:
        a, b = np.floor(q.min(0)).astype(int), np.ceil(q.max(0)).astype(int); X, Y = np.meshgrid(np.arange(a[0], b[0] + 1), np.arange(a[1], b[1] + 1), indexing='ij'); u, v = q[1] - q[0], q[2] - q[0]; d = u[0] * v[1] - u[1] * v[0]
        if abs(d) < 1e-9: continue
        px, py = X - q[0][0], Y - q[0][1]; s, r = (px * v[1] - py * v[0]) / d, (u[0] * py - u[1] * px) / d; G[X, Y] |= (s >= -.05) & (r >= -.05) & (s + r <= 1.05)
    zeilen = []
    for i, z in enumerate(G):
        w = np.flatnonzero(np.diff(np.r_[0, z.astype(int), 0]))
        for a, b in zip(w[::2], w[1::2]): zeilen.append(box(lo[0] + (i - 1.5) * k, lo[1] + (a - 1.5) * k, lo[0] + (i - .5) * k, lo[1] + (b - 1.5) * k))
    g = unary_union(zeilen).buffer(k * .6, join_style=2).buffer(-k * 1.1, join_style=2).simplify(k * .8) if zeilen else None
    return g if g is not None and not g.is_empty else None


class Objekte:
    # ---- Typen
    def _definition(s, d):
        """Eingabe pruefen und auf ein festes Muster bringen"""
        if not isinstance(d, dict): raise _fehler('Angaben zum Objekt fehlen')
        name = str(d.get('name') or '').strip()[:80]; art = str(d.get('kategorie') or 'sonstiges')
        if not name: raise _fehler('Das Objekt braucht einen Namen')
        if art not in OBJEKTART: raise _fehler('Kategorie unbekannt', moeglich=list(OBJEKTART))
        z = lambda q, k, lo, hi, v=None: round(_zahl(q.get(k, v), k, lo, hi), 4)
        a = dict(name=name, kategorie=art, breite=z(d, 'breite', .01, 60), tiefe=z(d, 'tiefe', .005, 60), hoehe=z(d, 'hoehe', .005, 30), unterkante=z(d, 'unterkante', -10, 30, 0), form='zylinder' if d.get('form') == 'zylinder' else 'quader', hersteller=str(d.get('hersteller') or '')[:80], modell=str(d.get('modell') or '')[:80], notiz=str(d.get('notiz') or '')[:500], teile=[], anschluesse=[])
        for q in (d.get('teile') or [])[:80]: a['teile'].append(dict(x=z(q, 'x', -60, 60, 0), y=z(q, 'y', -60, 60, 0), z=z(q, 'z', -30, 30, 0), breite=z(q, 'breite', .001, 60), tiefe=z(q, 'tiefe', .001, 60), hoehe=z(q, 'hoehe', .001, 30), form='zylinder' if q.get('form') == 'zylinder' else 'quader', **({'farbe': q['farbe'].lower()} if re.fullmatch('#[0-9a-fA-F]{6}', str(q.get('farbe') or '')) else {}), **({'glas': True} if q.get('glas') else {})))
        for q in (d.get('anschluesse') or [])[:30]: a['anschluesse'].append(dict(name=str(q.get('name') or 'Anschluss')[:60], gewerk=str(q.get('gewerk') or 'EL')[:2].upper(), x=z(q, 'x', -60, 60, 0), y=z(q, 'y', -60, 60, 0), z=z(q, 'z', -30, 30, 0), richtung=q.get('richtung') if q.get('richtung') in ('ein', 'aus') else 'beide'))
        if d.get('netze') or d.get('netz'): s._netz_pruefen(d, a)
        f = str(d.get('farbe') or '')
        if re.fullmatch('#[0-9a-fA-F]{6}', f): a['farbe'] = f.lower()
        return a
    # ---- Formen aus 3D-Dateien (STROM186): Netz einmal am Typ, jedes Objekt zeigt nur darauf
    def _netz_pruefen(s, d, a):
        if not hasattr(s, '_netze'): s._netze = {}
        if d.get('netze'):
            l = []; n = 0
            for q in d['netze'][:60]:
                try: v = np.array(q['v'], float).reshape(-1, 3); f = np.array(q['f'], int).reshape(-1, 3)
                except (KeyError, TypeError, ValueError): raise _fehler('Die 3D-Form ist unlesbar')
                if not len(f): continue
                if not np.isfinite(v).all() or abs(v).max() > 60000 or f.min() < 0 or f.max() >= len(v): raise _fehler('Die 3D-Form ist unlesbar')
                c = str(q.get('farbe') or '#c9ced6'); n += len(f); l.append((c.lower() if re.fullmatch('#[0-9a-fA-F]{6}', c) else '#c9ced6', round(min(max(float(q.get('durchsichtig') or 0), 0), .95), 2), np.round(v / 1000, 4), f))
            if not l: raise _fehler('Die 3D-Form ist leer')
            if n > 30000: raise _fehler(f'Die 3D-Form hat {n} Dreiecke. Höchstens 30.000 gehen, bitte gröber laden.')
            h = hashlib.sha1(repr([(c, t, v.tolist(), f.tolist()) for c, t, v, f in l]).encode()).hexdigest()[:16]; P = np.concatenate([v for _, _, v, _ in l]); O = np.array([*(P.min(0) + P.max(0))[:2] / 2, P[:, 2].min()]); s._netze[h] = [(c, t, np.round(v - O, 4), f) for c, t, v, f in l];      # Ursprung: Mitte der Grundflaeche
            a['netz'] = h; a['netzmass'] = [round(float(x), 4) for x in np.maximum(np.ptp(P, axis=0), .001)]; a['dreiecke'] = n
        else:
            q = next((x for x in (s._typdef(t) for t in s._objekttypen()) if x and x.get('netz') == d['netz']), None)
            if not q: raise _fehler('Die 3D-Form fehlt im Modell. Bitte die Datei noch einmal laden.')
            a.update({k: q[k] for k in ('netz', 'netzmass', 'dreiecke')})
        a['teile'] = []
    def _netzkarte(s, h):
        """IfcRepresentationMap mit dieser Form, am ersten Typ, der sie traegt"""
        return next((m for t in s._objekttypen() if (s._typdef(t) or {}).get('netz') == h for m in t.RepresentationMaps or ()), None)
    def _netz_ablegen(s, t, d):
        if t.RepresentationMaps: return
        f = s.f; da = next((m for x in s._objekttypen() if x != t and (s._typdef(x) or {}).get('netz') == d['netz'] for m in x.RepresentationMaps or ()), None); I = []
        if d['netz'] in getattr(s, '_netze', {}):
            for c, tr, v, fc in s._netze[d['netz']]:
                i = f.createIfcTriangulatedFaceSet(f.createIfcCartesianPointList3D([[float(x) for x in p] for p in v]), None, None, [[int(x) + 1 for x in q] for q in fc], None); f.createIfcStyledItem(i, [s._stil('Netz', tuple(int(c[k:k + 2], 16) / 255 for k in (1, 3, 5)), tr)], None); I.append(i)
        elif da:
            for i in da.MappedRepresentation.Items:
                n = f.createIfcTriangulatedFaceSet(f.createIfcCartesianPointList3D(i.Coordinates.CoordList), None, None, i.CoordIndex, None); y = next((y for y in f.get_inverse(i) if y.is_a('IfcStyledItem')), None); y and f.createIfcStyledItem(n, y.Styles, None); I.append(n)
        else: raise _fehler('Die 3D-Form fehlt im Modell. Bitte die Datei noch einmal laden.')
        t.RepresentationMaps = [f.createIfcRepresentationMap(f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., 0.)), None, None), f.createIfcShapeRepresentation(s._body(), 'Body', 'Tessellation', I))]
    def _netz_koerper(s, e, d):
        f = s.f; k = [round(d[a] / b, 6) for a, b in zip(('breite', 'tiefe', 'hoehe'), d['netzmass'])]; D = lambda *x: f.createIfcDirection(tuple(float(q) for q in x)); m = next((t.RepresentationMaps[0] for t in s._objekttypen() if t.RepresentationMaps and s._typdef(t) == d), None) or s._netzkarte(d['netz'])
        if m is None: raise _fehler('Die 3D-Form fehlt im Modell. Bitte die Datei noch einmal laden.')
        o = f.createIfcCartesianTransformationOperator3DnonUniform(D(1, 0, 0), D(0, 1, 0), f.createIfcCartesianPoint((0., 0., 0.)), k[0], D(0, 0, 1), k[1], k[2]); return [f.createIfcMappedItem(m, o)]
    def _typdef(s, t):
        try: return json.loads((U.get_pset(t, 'Strom_Objekttyp') or {}).get('Definition') or 'null')
        except ValueError: return None
    def _objekttypen(s): return [t for t in s.f.by_type('IfcTypeProduct') if (U.get_pset(t, 'Strom_Objekttyp') or {}).get('Definition')]
    def objekttyp_anlegen(s, b):
        d = s._definition(b.get('definition') or b); kl = OBJEKTART[d['kategorie']][0]; g = next((t for t in s._objekttypen() if s._typdef(t) == d), None)
        if g: return g.GlobalId
        t = api('root.create_entity', s.f, ifc_class=kl + 'Type', name=d['name'], predefined_type=None if kl.endswith('Proxy') else OBJEKTART[d['kategorie']][1]); s._typ_merken(t, d); return t.GlobalId
    def _typ_merken(s, t, d): t.Name = d['name']; s._pset(t, 'Strom_Objekttyp', dict(Definition=json.dumps(d, ensure_ascii=False), Kategorie=d['kategorie'], Breite=d['breite'], Tiefe=d['tiefe'], Hoehe=d['hoehe'], Hersteller=d['hersteller'], Modell=d['modell'])); d.get('netz') and s._netz_ablegen(t, d)
    def objekttyp_aendern(s, b):
        t = s.hole(b.get('guid')); alt = s._typdef(t)
        if not alt: raise _fehler('Das ist kein Objekttyp aus dieser App')
        d = s._definition({**alt, **(b.get('definition') or {})})
        if OBJEKTART[d['kategorie']][0] != OBJEKTART[alt['kategorie']][0]: raise _fehler('Die Kategorie lässt sich nicht nachträglich ändern. Bitte einen neuen Typ anlegen.')
        s._typ_merken(t, d)
        for e in U.get_types(t):
            if e.Name == alt['name'] or re.fullmatch(re.escape(alt['name']) + r' \d+', e.Name or ''): e.Name = d['name'] + (e.Name or '')[len(alt['name']):]
            s._gestalt(e, d); s._leitungen_nachziehen(e.GlobalId)
        return t.GlobalId
    def objekttyp_loeschen(s, b):
        t = s.hole(b.get('guid'))
        if U.get_types(t): raise _fehler('Von diesem Typ stehen noch Objekte im Modell')
        g = t.GlobalId; api('root.remove_product', s.f, product=t); return g

    # ---- Objekte
    def _gestalt(s, e, d):
        """Koerper und Anschluesse eines Objekts nach seiner Definition. Lokaler Ursprung: Mitte der Grundflaeche"""
        f = s.f; k = []; teile = d['teile'] or [dict(x=0, y=0, z=0, breite=d['breite'], tiefe=d['tiefe'], hoehe=d['hoehe'], form=d['form'])]
        if d.get('netz'): k, teile = s._netz_koerper(e, d), []
        for q in teile:
            p2 = f.createIfcAxis2Placement2D(f.createIfcCartesianPoint((0., 0.)), None); pr = f.createIfcEllipseProfileDef('AREA', None, p2, q['breite'] / 2, q['tiefe'] / 2) if q['form'] == 'zylinder' and abs(q['breite'] - q['tiefe']) > 1e-4 else f.createIfcCircleProfileDef('AREA', None, p2, q['breite'] / 2) if q['form'] == 'zylinder' else f.createIfcRectangleProfileDef('AREA', None, p2, q['breite'], q['tiefe'])
            k.append(f.createIfcExtrudedAreaSolid(pr, f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((float(q['x']), float(q['y']), float(q['z']))), None, None), f.createIfcDirection((0., 0., 1.)), float(q['hoehe'])))
        if e.Representation: alt = e.Representation; e.Representation = None; s._darstellung_weg(alt)
        e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'MappedRepresentation' if d.get('netz') else 'SweptSolid', k)])
        rgb = lambda c: tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5))
        for q, i in zip(teile, k):                                              # eigene Farbe je Teil
            if q.get('farbe') or q.get('glas'): f.createIfcStyledItem(i, [s._stil('Teil', rgb(q.get('farbe') or '#bcd6e2'), .6 if q.get('glas') else 0.)], None)
        c = d.get('farbe'); d.get('netz') or s._faerben(e, rgb=tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)) if c else OBJEKTART[d['kategorie']][2])
        if e.is_a('IfcDistributionElement'):
            da = {p.Name: p for r in e.IsNestedBy for p in r.RelatedObjects if p.is_a('IfcDistributionPort')}; M = PL.get_local_placement(e.ObjectPlacement)
            for n, p in da.items():
                if n not in {q['name'] for q in d['anschluesse']}: api('root.remove_product', f, product=p)
            for q in d['anschluesse']:
                p = da.get(q['name'])
                if not p: p = api('system.add_port', f, element=e); p.Name = q['name']; p.PredefinedType = 'CABLE' if q['gewerk'] in ('EL', 'PV', 'DA') else 'DUCT' if q['gewerk'] == 'LU' else 'PIPE'
                p.FlowDirection = {'ein': 'SINK', 'aus': 'SOURCE'}.get(q['richtung'], 'SOURCEANDSINK'); T = np.eye(4); T[:3, 3] = (q['x'], q['y'], q['z']); api('geometry.edit_object_placement', f, product=p, matrix=M @ T); s._pset(p, 'Strom_Anschluss', dict(Gewerk=q['gewerk'], Richtung=q['richtung']))
        s._veraendert(e)
    def _darstellung_weg(s, rep):
        for r in rep.Representations:
            for i in r.Items:
                for y in list(s.f.get_inverse(i)):
                    if y.is_a('IfcStyledItem'): s.f.remove(y)
        if not s.f.get_inverse(rep): U.remove_deep2(s.f, rep)
    def _kasten(s, e):
        """Mitte der Grundflaeche, Unterkante, Drehung, Masse; eigene Objekte genau, fremde ueber ihre Achsen"""
        M = PL.get_local_placement(e.ObjectPlacement); t = U.get_type(e); d = s._typdef(t) if t else None
        if d: return dict(x=float(M[0, 3]), y=float(M[1, 3]), z=float(M[2, 3]), breite=d['breite'], tiefe=d['tiefe'], hoehe=d['hoehe'], drehung=math.degrees(math.atan2(M[1, 0], M[0, 0])) % 360, eigen=True)
        v, _ = s.netz(e); R = M[:3, :3]; w = math.atan2(R[1, 0], R[0, 0]) if abs(R[2, 2]) > 0.99 else 0.; c, q = math.cos(w), math.sin(w); u = v[:, 0] * c + v[:, 1] * q; t = -v[:, 0] * q + v[:, 1] * c; mu, mt = (u.max() + u.min()) / 2, (t.max() + t.min()) / 2
        return dict(x=float(mu * c - mt * q), y=float(mu * q + mt * c), z=float(v[:, 2].min()), breite=float(np.ptp(u)), tiefe=float(np.ptp(t)), hoehe=float(np.ptp(v[:, 2])), drehung=math.degrees(w) % 360, eigen=False)
    def objekt_anlegen(s, b):
        """typ (GUID) oder definition; geschoss, x, y, optional z ueber Fussboden, drehung, name"""
        t = s.hole(b['typ']) if b.get('typ') else s.hole(s.objekttyp_anlegen(dict(definition=b.get('definition')))); d = s._typdef(t)
        if not d: raise _fehler('Objekttyp unbekannt')
        st = s._geschoss(b.get('geschoss')); kl, pt, _ = OBJEKTART[d['kategorie']]; n = str(b.get('name') or '').strip(); gl = sum(1 for e in s.f.by_type(kl) if (e.Name or '').startswith(d['name']))
        e = s._neu(kl, n or d['name'] + (f' {gl + 1}' if gl else ''), pt, b.get('schluessel')); w = math.radians(_zahl(b.get('drehung', 0), 'drehung', -720, 720)); M = np.eye(4); M[:2, :2] = [[math.cos(w), -math.sin(w)], [math.sin(w), math.cos(w)]]; M[:3, 3] = (_zahl(b.get('x'), 'x', -1e4, 1e4), _zahl(b.get('y'), 'y', -1e4, 1e4), float(st.Elevation) + _zahl(b.get('z', d['unterkante']), 'z', -20, 30))
        api('geometry.edit_object_placement', s.f, product=e, matrix=M); api('spatial.assign_container', s.f, products=[e], relating_structure=st); s._gestalt(e, d); api('type.assign_type', s.f, related_objects=[e], relating_type=t, should_map_representations=False)
        s._pset(e, s.P + '_Objekt', dict(Kategorie=d['kategorie'], Herkunft=str(b.get('herkunft', 'gemessen')), Erfasst_am=datetime.date.today().isoformat(), **({'Notiz': str(b['notiz'])[:500]} if b.get('notiz') else {}))); return e.GlobalId
    def _objekt(s, g):
        e = s.hole(g)
        if not e.is_a('IfcElement') or not e.ObjectPlacement: raise _fehler('Das ist kein Objekt')
        if e.is_a('IfcWall') or e.is_a('IfcSlab') or e.is_a('IfcDoor') or e.is_a('IfcWindow') or e.is_a('IfcOpeningElement'): raise _fehler('Bauteile des Hauses ändert man im Blueprint')
        return e
    def objekt_aendern(s, b):
        """x, y (Mitte der Grundflaeche), z (Unterkante ueber Fussboden), drehung, geschoss, name, eigenschaften, definition"""
        e = s._objekt(b.get('guid')); k = s._kasten(e); hat = lambda q: b.get(q) not in (None, '')
        if hat('name'): e.Name = str(b['name']).strip()[:80]
        st = s._geschoss(b['geschoss']) if hat('geschoss') else stock_von(e); z0 = float(getattr(st, 'Elevation', 0) or 0)
        if any(hat(q) for q in ('x', 'y', 'z', 'drehung', 'geschoss')):
            alt0 = float(getattr(stock_von(e), 'Elevation', 0) or 0); x, y = _zahl(b.get('x', k['x']), 'x', -1e4, 1e4), _zahl(b.get('y', k['y']), 'y', -1e4, 1e4); z = z0 + (_zahl(b['z'], 'z', -60, 60) if hat('z') else k['z'] - alt0); w = math.radians(_zahl(b.get('drehung', k['drehung']), 'drehung', -720, 720) - k['drehung'])
            A = np.eye(4); A[:3, 3] = (-k['x'], -k['y'], -k['z']); R = np.eye(4); R[:2, :2] = [[math.cos(w), -math.sin(w)], [math.sin(w), math.cos(w)]]; B = np.eye(4); B[:3, 3] = (x, y, z)
            api('geometry.edit_object_placement', s.f, product=e, matrix=B @ R @ A @ PL.get_local_placement(e.ObjectPlacement), should_transform_children=True)
            if hat('geschoss'): api('spatial.assign_container', s.f, products=[e], relating_structure=st)
            s._veraendert(e)
        if b.get('definition'):
            t = U.get_type(e); alt = (s._typdef(t) if t else None) or dict(name=e.Name or 'Objekt', kategorie=next((q for q, v in OBJEKTART.items() if e.is_a(v[0])), 'sonstiges'), breite=k['breite'], tiefe=k['tiefe'], hoehe=k['hoehe']); d = s._definition({**alt, **b['definition'], 'kategorie': alt['kategorie']})
            if not e.is_a(OBJEKTART[d['kategorie']][0]): raise _fehler('Die Form dieses Bauteils lässt sich hier nicht ersetzen')
            k = s._kasten(e); n = s.hole(s.objekttyp_anlegen(dict(definition=d))); w = math.radians(k['drehung']); M = np.eye(4); M[:2, :2] = [[math.cos(w), -math.sin(w)], [math.sin(w), math.cos(w)]]; M[:3, 3] = (k['x'], k['y'], k['z']); api('geometry.edit_object_placement', s.f, product=e, matrix=M)
            s._gestalt(e, d); api('type.assign_type', s.f, related_objects=[e], relating_type=n, should_map_representations=False)
            if t and t != n and s._typdef(t) and not U.get_types(t): api('root.remove_product', s.f, product=t)
        w = {q: v for q, v in (b.get('eigenschaften') or {}).items() if isinstance(v, (str, int, float, bool))}
        if w: s._pset(e, s.P + '_Objekt', w)
        s._leitungen_nachziehen(e.GlobalId); return e.GlobalId
    def objekt_loeschen(s, b):
        e = s._objekt(b.get('guid')); g = e.GlobalId; t = U.get_type(e); l = s._an(g)
        if l and not b.get('leitungen'): raise _fehler(f'An „{e.Name}“ hängen noch {len(l)} Verbindungen', anzahl=len(l))
        for q in l: s._weg(q)
        s._weg(e)
        if t and s._typdef(t) and not U.get_types(t) and b.get('typ_auch'): api('root.remove_product', s.f, product=t)
        return g

    # ---- Verbindungen
    def _an(s, g):
        """Leitungen, die an einem Einbau, Objekt oder Anschluss haengen"""
        ids = {g}
        try: o = s.f.by_guid(g); ids |= {p.GlobalId for r in (*getattr(o, 'IsNestedBy', ()), *getattr(o, 'IsDecomposedBy', ())) for p in r.RelatedObjects}
        except Exception: pass
        return [e for e in s.f.by_type('IfcFlowSegment') if (lambda p: p.get('Von') in ids or p.get('Nach') in ids)(U.get_pset(e, s.PSET) or {})]
    def _ende(s, g):
        """Lage eines Verbindungsendes und sein Raum: (e, xyz, Raum oder None, Name)"""
        e = s.hole(g); w = s._eltern(e) if e.is_a('IfcProtectiveDevice') or e.is_a('IfcCableFitting') else e
        if w != e: return (e, *s._ende(w.GlobalId)[1:3], f'{w.Name} {e.Name}')          # Schutzgeraet im Verteiler, Klemme in der Dose
        if not e.is_a('IfcProduct') or not e.ObjectPlacement: raise _fehler(f'„{e.Name}“ hat noch keinen Platz im Haus' if e.is_a('IfcElement') else 'Dort lässt sich nichts anschließen')
        o = PL.get_local_placement(e.ObjectPlacement)[:3, 3]; p = U.get_pset(e, s.PSET) or {}; r = s.raeume.get(p.get('Raum')) if p.get('Raum') else None; name = e.Name or e.is_a()
        if e.is_a('IfcDistributionPort'): h = next((r.RelatingObject for r in e.Nests), None); name = f'{h.Name} {e.Name}' if h else name
        elif not p: k = s._kasten(e); o = np.array([k['x'], k['y'], k['z'] + k['hoehe'] / 2])
        if r is None: r = next((q for q in s.raeume.values() if q['poly'].buffer(0.03).contains(Point(o[0], o[1])) and q['z0'] - 0.1 <= o[2] <= q['z0'] + 6 and s._oben(q, o[0], o[1]) + 0.1 >= o[2]), None)
        return e, np.array(o, float), r, name
    def _oben(s, r, x, y):
        """Deckenhoehe eines Raums an einer Stelle"""
        if 'oben' not in r:
            v, f = s.netz(r['ifc']); t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); ob = (L > 1e-9) & (n[:, 2] > 0.02 * L); r['oben'] = (float(v[:, 2].max()), bool(((n[ob, 2] / L[ob]) < 0.999).any()), t[ob], n[ob])
        m, schraeg, t, n = r['oben']
        if not schraeg: return m
        z = t[:, 0, 2] - ((x - t[:, 0, 0]) * n[:, 0] + (y - t[:, 0, 1]) * n[:, 1]) / n[:, 2]; a, b, c = t[:, 0], t[:, 1], t[:, 2]; k = lambda p, q: (q[:, 0] - p[:, 0]) * (y - p[:, 1]) - (q[:, 1] - p[:, 1]) * (x - p[:, 0]); e = -2e-2; innen = (k(a, b) >= e) & (k(b, c) >= e) & (k(c, a) >= e)
        return float(z[innen].min()) if innen.any() else m
    def _netzgraph(s, zone):
        """Punkte an allen Raumkanten in Hoehe der Installationszone, verbunden an der Wand entlang, durch Waende und durch Decken"""
        K = []; N = []; von = {}
        for c, r in s.raeume.items():
            ring = LineString(r['poly'].exterior.coords); C = list(ring.coords); L = ring.length; t = set(); q0 = 0.; liste = []
            for p, q in zip(C, C[1:]):                                          # Stuetzpunkte auf einem gemeinsamen Raster, damit Wanddurchgaenge gerade werden
                l = math.dist(p, q); a = 0 if abs(q[0] - p[0]) >= abs(q[1] - p[1]) else 1; t.add(round(q0, 4)); lo, hi = sorted((p[a], q[a]))
                if hi - lo > 1e-6: t |= {round(q0 + abs(g * 0.4 - p[a]) / (hi - lo) * l, 4) for g in range(math.ceil(lo / 0.4), math.floor(hi / 0.4) + 1)}
                q0 += l
            t = sorted(q for q in t if q < L - 1e-3)
            for q in t:
                p = ring.interpolate(q); K.append((p.x, p.y, max(r['z0'] + 0.15, s._oben(r, p.x, p.y) - zone))); N.append([]); liste.append((q, len(K) - 1))
            von[c] = (ring, liste)
            for (a, i), (b, j) in zip(liste, liste[1:] + [(liste[0][0] + L, liste[0][1])]): w = math.dist(K[i], K[j]); N[i].append((j, w)); N[j].append((i, w))
        if not K: return K, N, von
        P = np.array(K); R = [c for c, (_, l) in von.items() for _ in l]; G = [s.raeume[c]['geschoss'] for c in R]; ord_ = {st.Name: i for i, st in enumerate(s._stapel())}; Z = np.array([ord_[g] for g in G]); RA = np.array([hash(c) for c in R])
        for i in range(len(K)):
            d = np.hypot(P[:, 0] - P[i, 0], P[:, 1] - P[i, 1]); k = np.nonzero((d < 0.6) & (RA != RA[i]) & (np.arange(len(K)) > i))[0]
            for j in k:
                if Z[i] == Z[j]: w = float(d[j]) + 1.2 + abs(P[i, 2] - P[j, 2]) + 3 * min(abs(P[i, 0] - P[j, 0]), abs(P[i, 1] - P[j, 1]))
                elif abs(int(Z[i]) - int(Z[j])) == 1 and d[j] < 0.35: w = float(np.linalg.norm(P[i] - P[j])) + 2.5
                else: continue
                N[i].append((int(j), w)); N[int(j)].append((i, w))
        return K, N, von
    def _route(s, A, B, ra, rb, zone=0.3, direkt=False):
        """Weg zwischen zwei Punkten: senkrecht zur Installationszone, an Waenden entlang, durch Wand oder Decke"""
        if direkt or not s.raeume: P = [list(A), [A[0], A[1], max(A[2], B[2])], [B[0], B[1], max(A[2], B[2])], list(B)]; return s._gerade(P)
        u = s._unten(A, B, ra) if ra is not None and rb is not None and ra['code'] == rb['code'] else None
        if u: return s._gerade(u)
        K, N, von = s._netzgraph(zone); K, N = list(K), [list(x) for x in N]
        def anbinden(p, r):
            i = len(K)
            if r is not None and r['code'] in von:
                ring, l = von[r['code']]; q = ring.project(Point(p[:2])); h = ring.interpolate(q); nah = math.hypot(h.x - p[0], h.y - p[1]); z = max(r['z0'] + 0.1, s._oben(r, h.x, h.y) - zone); K.append((h.x, h.y, z) if nah > 0.06 else (float(p[0]), float(p[1]), z)); N.append([]); vor = max((x for x in l if x[0] <= q + 1e-6), default=l[-1]); nach = min((x for x in l if x[0] > q + 1e-6), default=l[0])
                for _, j in (vor, nach): w = math.dist(K[i], K[j]); N[i].append((j, w)); N[j].append((i, w))
                if nah > 0.06: zd = max(z, s._oben(r, p[0], p[1]) - 0.03) if p[2] > z - 0.5 else z; return i, [list(p), [float(p[0]), float(p[1]), float(zd)], [h.x, h.y, float(zd)]]
                return i, [list(p)]
            K.append(tuple(float(x) for x in p)); N.append([]); d = sorted(range(i), key=lambda j: math.hypot(K[j][0] - p[0], K[j][1] - p[1]) + 0.6 * abs(K[j][2] - p[2]))[:4]                # draussen: zur naechsten Wand
            for j in d: w = math.dist(K[i], K[j]) * 1.2 + 2; N[i].append((j, w)); N[j].append((i, w))
            return i, [list(p)]
        a, pa = anbinden(A, ra); b, pb = anbinden(B, rb)
        if ra is not None and rb is not None and ra['code'] == rb['code']:                                       # im selben Raum auch direkt zwischen den beiden Punkten
            ring, _ = von[ra['code']]; qa, qb = ring.project(Point(A[:2])), ring.project(Point(B[:2]))
            if abs(qa - qb) < 0.4: w = math.dist(K[a], K[b]); N[a].append((b, w)); N[b].append((a, w))
        D = {a: 0.}; V = {}; H = [(0., a)]
        while H:
            d, i = heapq.heappop(H)
            if i == b: break
            if d > D[i]: continue
            for j, w in N[i]:
                if d + w < D.get(j, 1e18): D[j] = d + w; V[j] = i; heapq.heappush(H, (d + w, j))
        if b not in D: raise _fehler('Kein Weg gefunden. Bitte die Punkte einzeln setzen.')
        w = [b]
        while w[-1] != a: w.append(V[w[-1]])
        k = [list(map(float, K[i])) for i in w[::-1]]; aus = [*pa]
        if ra is None: k = k[1:]; k and aus.append([k[0][0], k[0][1], float(A[2])])
        if rb is None: k = k[:-1]
        for q in k:                                                                                            # Hoehenwechsel senkrecht, nicht schraeg
            l = aus[-1]
            if abs(l[2] - q[2]) > 0.02 and math.hypot(l[0] - q[0], l[1] - q[1]) > 0.02: aus.append([l[0], l[1], q[2]] if q[2] > l[2] else [q[0], q[1], l[2]])
            aus.append(q)
        if rb is None: aus.append([aus[-1][0], aus[-1][1], float(B[2])])
        for q in pb[::-1]:
            l = aus[-1]
            if abs(l[2] - q[2]) > 0.02 and math.hypot(l[0] - q[0], l[1] - q[1]) > 0.02: aus.append([l[0], l[1], q[2]] if q[2] > l[2] else [q[0], q[1], l[2]])
            aus.append(q)
        return s._gerade(aus)
    def _unten(s, A, B, r):
        """Zwei Steckdosen im selben Raum: waagrecht in der unteren Installationszone, wenn keine Tuer im Weg ist"""
        z0 = r['z0']; ring = r['poly'].exterior; L = ring.length
        if any(ring.distance(Point(p[:2])) > 0.08 or not 0.1 <= p[2] - z0 <= 0.6 for p in (A, B)): return None
        a, b = ring.project(Point(A[:2])), ring.project(Point(B[:2])); z = float(A[2]); e = [(d, k) for d, k in zip(list(np.cumsum([math.dist(p[:2], q[:2]) for p, q in zip(ring.coords, ring.coords[1:])])), ring.coords[1:])]
        for lang, sinn in sorted((((b - a) % L, 1), ((a - b) % L, -1))):
            frei = True
            for i in range(int(lang / 0.08) + 1):
                d = (a + sinn * min(i * 0.08, lang)) % L; p, q = ring.interpolate(max(d - .004, 0)), ring.interpolate(min(d + .004, L)); t = np.array([q.x - p.x, q.y - p.y]); n = np.array([-t[1], t[0]]) / (np.linalg.norm(t) or 1); c = ring.interpolate(d); x = np.array([c.x, c.y])
                if min(abs(d - k[0]) for k in [(0,), *e]) < 0.05: continue       # in der Ecke ist die Richtung nicht eindeutig
                if r['poly'].contains(Point(x + n * .02)): n = -n
                if not s.wand_da(r, np.array([*(x + n * .03), z])): frei = False; break
            if frei:
                ecken = sorted(((sinn * (d - a)) % L, k) for d, k in e if 1e-3 < (sinn * (d - a)) % L < lang - 1e-3)
                return [list(map(float, A)), *[[float(k[0]), float(k[1]), z] for _, k in ecken], [float(B[0]), float(B[1]), z], list(map(float, B))]
        return None
    def _gerade(s, P):
        """Doppelte und auf einer Geraden liegende Punkte entfernen"""
        a = [np.array(P[0], float)]
        for m, p in enumerate(P[1:], 2):
            p = np.array(p, float); k = abs(p - a[-1]) < 0.0035
            if m < len(P): p[k] = a[-1][k]
            if np.linalg.norm(p - a[-1]) < 0.004: continue
            if len(a) > 1:
                u, v = a[-1] - a[-2], p - a[-1]
                if np.linalg.norm(np.cross(u, v)) < 0.002 * np.linalg.norm(u) * np.linalg.norm(v) + 1e-9:                         # auch hin und zurueck
                    a[-1] = p
                    if np.linalg.norm(a[-1] - a[-2]) < 0.004: a.pop()
                    continue
            a.append(p)
        return [[round(float(x), 3) for x in p] for p in a]
    def verbinden(s, b):
        """von, nach (Einbau, Objekt oder Anschluss), art, zone (Abstand zur Decke), stromkreis, direkt"""
        if b.get('von') == b.get('nach'): raise _fehler('Anfang und Ende sind gleich')
        A, B = s._ende(b.get('von')), s._ende(b.get('nach')); zone = _zahl(b.get('zone', 0.3), 'zone', 0.02, 2.4); art = str(b.get('art') or 'kabel').lower(); P = s._route(A[1], B[1], A[2], B[2], zone, bool(b.get('direkt')))
        if not b.get('_ohne'):                                                   # steht schon im Netzplan: diese Leitung bekommt ihren Weg
            for e in s.f.by_type('IfcFlowSegment'):
                q = s._np(e)
                if q.get('Offen') and q.get('Art') == art and {s._eltern(s.hole(q['Von'])), s._eltern(s.hole(q['Nach']))} == {s._eltern(A[0]), s._eltern(B[0])}: return s.netz_verlegen(dict(guids=[e.GlobalId], zone=zone, direkt=b.get('direkt'), herkunft=b.get('herkunft')))
        g = {A[0].GlobalId, B[0].GlobalId}; da = None if b.get('_ohne') else next((e for e in s._an(A[0].GlobalId) if {(U.get_pset(e, s.PSET) or {}).get(k) for k in ('Von', 'Nach')} == g and (U.get_pset(e, s.PSET) or {}).get('Typ') == art), None)
        if da: raise _fehler('Diese Verbindung gibt es schon', 409, guid=da.GlobalId)
        r = A[2] or B[2]; name = str(b.get('name') or '').strip() or f'{A[3]} – {B[3]}'; kreis = lambda e: next((x.RelatingGroup.Name for x in e.HasAssignments if x.is_a('IfcRelAssignsToGroup') and x.RelatingGroup.is_a('IfcDistributionCircuit')), None)
        elektro = art in ('kabel',); K = b.get('stromkreis') or (next((kreis(e[0]) for e in (A, B) if kreis(e[0]) and not e[0].is_a('IfcElectricDistributionBoard')), None) if elektro else None); b = dict(b, stromkreis=K)
        for e in (A[0], B[0]):                                                 # Auslaesse kommen in denselben Kreis, Verteiler nicht
            if K and elektro and e.is_a('IfcDistributionElement') and not e.is_a('IfcElectricDistributionBoard') and U.get_pset(e, s.PSET) and not kreis(e): s.kreis_zuordnen(dict(guid=e.GlobalId, kreis=K))
        return s.leitung_anlegen(dict(art=art, name=name[:120], punkte=[dict(xyz=p) for p in P], stromkreis=b.get('stromkreis'), herkunft=b.get('herkunft', 'vermutet'), verlauf=f'{A[3]} > {B[3]}', gewerk=b.get('gewerk'), durchmesser=b.get('durchmesser') or None, notiz=b.get('notiz'), schluessel=b.get('schluessel'),
                                      eigenschaften=dict(b.get('eigenschaften') or {}, Von=A[0].GlobalId, Nach=B[0].GlobalId, Weg='direkt' if b.get('direkt') else 'automatisch', Zone=zone, **(dict(Raum=r['code']) if r else {}))))
    def leitung_aendern(s, b):
        """punkte neu setzen (Weg wird 'von hand'), oder neu=True: Weg neu suchen"""
        e = s._erfasst(b.get('guid')); p = U.get_pset(e, s.PSET); i = next((i for w in e.Representation.Representations for i in w.Items if i.is_a('IfcSweptDiskSolid')), None)
        if not i: raise _fehler('Das ist keine Leitung')
        if b.get('punkte'): P = s._gerade([[_zahl(x, 'Punkt', -1e4, 1e4) for x in q] for q in b['punkte']]); weg = 'von hand'
        elif p.get('Von') and p.get('Nach'): A, B = s._ende(p['Von']), s._ende(p['Nach']); z = _zahl(b.get('zone', p.get('Zone', 0.3)), 'zone', 0.02, 2.4); weg = 'direkt' if b.get('direkt') else 'automatisch'; P = s._route(A[1], B[1], A[2], B[2], z, bool(b.get('direkt'))); s._pset(e, s.PSET, dict(Zone=z))
        else: raise _fehler('Diese Leitung hat keine festen Enden')
        if len(P) < 2: raise _fehler('Eine Leitung braucht mindestens zwei Punkte')
        s._leitung_punkte(e, i, P); s._pset(e, s.PSET, dict(Weg=weg)); return e.GlobalId
    def _leitung_punkte(s, e, i, P):
        alt = i.Directrix; i.Directrix = s.f.createIfcPolyline([s.f.createIfcCartesianPoint(tuple(float(x) for x in q)) for q in P])
        if not s.f.get_inverse(alt): U.remove_deep2(s.f, alt)
        s._pset(e, s.PSET, dict(Laenge=round(sum(math.dist(p, q) for p, q in zip(P, P[1:])), 3))); s._veraendert(e); s._pruefe_form(e)
    def _pruefe_form(s, e):
        try: s.form(e)
        except RuntimeError: raise _fehler('Aus diesen Punkten lässt sich keine Leitung bilden')
    def _leitungen_nachziehen(s, g):
        """Nach dem Versetzen eines Einbaus oder Objekts: Leitungen folgen"""
        for e in s._an(g):
            p = U.get_pset(e, s.PSET); i = next((i for w in (e.Representation.Representations if e.Representation else ()) for i in w.Items if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline')), None)
            if not i: continue
            try: A, B = s._ende(p['Von']), s._ende(p['Nach'])
            except Exception: continue
            if p.get('Weg') == 'von hand' or not p.get('Weg'):
                P = [list(q.Coordinates) for q in i.Directrix.Points]
                for k, z, n in ((0, A[1], 1), (-1, B[1], -2)):
                    o = np.array(P[k]); d = np.array(z) - o
                    if np.linalg.norm(d) < 1e-3: continue
                    if len(P) > 2 and abs(P[n][0] - o[0]) < 0.01 and abs(P[n][1] - o[1]) < 0.01: P[n][0] += d[0]; P[n][1] += d[1]
                    P[k] = [float(x) for x in z]
            else:
                try: P = s._route(A[1], B[1], A[2], B[2], float(p.get('Zone', 0.3)), p.get('Weg') == 'direkt')
                except Exception: continue
            s._leitung_punkte(e, i, P)

    # ---- offene Punkte (IfcAnnotation)
    def punkt_anlegen(s, b):
        t = str(b.get('titel') or '').strip()[:200]
        if not t: raise _fehler('Der Punkt braucht einen Titel')
        e = s._neu('IfcAnnotation', t, None, b.get('schluessel')); e.ObjectType = 'OFFENER_PUNKT'; M = np.eye(4); q = b.get('lage'); bez = None
        if b.get('guid'):
            bez = s.hole(b['guid'])
            if not q and bez.is_a('IfcProduct') and getattr(bez, 'Representation', None): v, _ = s.netz(bez); q = [float(x) for x in (v.min(0) + v.max(0)) / 2]
        if isinstance(q, (list, tuple)) and len(q) == 3: M[:3, 3] = [_zahl(x, 'lage', -1e4, 1e4) for x in q]
        api('geometry.edit_object_placement', s.f, product=e, matrix=M); st = s._geschoss(b['geschoss']) if b.get('geschoss') else (stock_von(bez) or U.get_aggregate(bez) if bez is not None and bez.is_a('IfcElement') or bez is not None and bez.is_a('IfcSpace') else None) or s._haus()
        if st: api('spatial.assign_container', s.f, products=[e], relating_structure=st)
        art, stat = str(b.get('art') or 'aufgabe'), str(b.get('status') or 'offen')
        if art not in PUNKTART or stat not in STATUS: raise _fehler('Art oder Status unbekannt', moeglich=[*PUNKTART, *STATUS])
        s._pset(e, 'Strom_Punkt', dict(Text=str(b.get('text') or '')[:2000], Art=art, Status=stat, Angelegt=datetime.date.today().isoformat(), Hat_Lage=bool(q), **({'Bezug': bez.GlobalId} if bez is not None else {}), **({'Kamera': json.dumps(b['kamera'])[:2000]} if b.get('kamera') else {}))); return e.GlobalId
    def _punkt(s, g):
        e = s.hole(g)
        if not e.is_a('IfcAnnotation') or e.ObjectType != 'OFFENER_PUNKT': raise _fehler('Das ist kein offener Punkt')
        return e
    def punkt_aendern(s, b):
        e = s._punkt(b.get('guid')); w = {}
        if str(b.get('titel') or '').strip(): e.Name = str(b['titel']).strip()[:200]
        if 'text' in b: w['Text'] = str(b['text'] or '')[:2000]
        for k, l in (('art', PUNKTART), ('status', STATUS)):
            if b.get(k):
                if b[k] not in l: raise _fehler('Art oder Status unbekannt', moeglich=list(l))
                w[k.capitalize()] = b[k]
        if b.get('antwort') is not None: w['Antwort'] = str(b['antwort'])[:2000]
        if w.get('Status') == 'erledigt': w['Erledigt'] = datetime.date.today().isoformat()
        if w: s._pset(e, 'Strom_Punkt', w)
        return e.GlobalId
    def punkt_loeschen(s, b): e = s._punkt(b.get('guid')); g = e.GlobalId; s._veraendert(e); api('root.remove_product', s.f, product=e); return g
    def _punkteliste(s):
        aus = []
        for e in s.f.by_type('IfcAnnotation'):
            if e.ObjectType != 'OFFENER_PUNKT': continue
            p = {k: v for k, v in (U.get_pset(e, 'Strom_Punkt') or {}).items() if k != 'id'}; o = PL.get_local_placement(e.ObjectPlacement)[:3, 3]; c = stock_von(e)
            try: kam = json.loads(p.get('Kamera') or 'null')
            except ValueError: kam = None
            aus.append(dict(guid=e.GlobalId, titel=e.Name, text=p.get('Text', ''), art=p.get('Art', 'aufgabe'), status=p.get('Status', 'offen'), antwort=p.get('Antwort', ''), angelegt=p.get('Angelegt', ''), bezug=p.get('Bezug'), lage=[round(float(x), 3) for x in o] if p.get('Hat_Lage') else None, geschoss=c.Name if c and c.is_a('IfcBuildingStorey') else None, kamera=kam))
        return aus

    # ---- Fotos (IfcDocumentReference, Datei liegt neben dem Modell)
    def foto_anlegen(s, b):
        """datei (vom Dienst vergeben), name, ort (Raumwand) oder guid, entzerrung, notiz"""
        d = str(b.get('datei') or '')
        if not re.fullmatch(r'[0-9a-f]{16,64}\.(jpg|png|webp)', d): raise _fehler('Fotodatei fehlt')
        ort = str(b.get('ort') or '').upper(); z = s.wand(ort)[0]['ifc'] if ort else s.hole(b.get('guid')); w = dict(ort=ort or None, entzerrung=b.get('entzerrung'), notiz=str(b.get('notiz') or '')[:500], datum=datetime.date.today().isoformat())
        r = s.f.createIfcDocumentReference(f'fotos/{d}', d.split('.')[0], str(b.get('name') or 'Foto')[:120], json.dumps(w, ensure_ascii=False), None); s.f.createIfcRelAssociatesDocument(ifcopenshell.guid.new(), None, 'Foto', None, [z], r); return z.GlobalId
    def _fotorel(s, i):
        r = next((r for r in s.f.by_type('IfcRelAssociatesDocument') if r.RelatingDocument.is_a('IfcDocumentReference') and r.RelatingDocument.Identification == str(i)), None)
        if not r: raise _fehler('Foto fehlt', 404)
        return r
    def foto_aendern(s, b):
        r = s._fotorel(b.get('id')); d = r.RelatingDocument; w = json.loads(d.Description or '{}')
        if b.get('name'): d.Name = str(b['name'])[:120]
        for k in ('entzerrung', 'notiz'):
            if k in b: w[k] = b[k]
        d.Description = json.dumps(w, ensure_ascii=False); return r.RelatedObjects[0].GlobalId
    def foto_loeschen(s, b): r = s._fotorel(b.get('id')); d = r.RelatingDocument; g = r.RelatedObjects[0].GlobalId; s.f.remove(r); s.f.remove(d); return g
    def _fotoliste(s):
        aus = []
        for r in s.f.by_type('IfcRelAssociatesDocument'):
            d = r.RelatingDocument
            if d.is_a('IfcDocumentReference') and (d.Location or '').startswith('fotos/'):
                try: w = json.loads(d.Description or '{}')
                except ValueError: w = {}
                aus.append(dict(id=d.Identification, datei=d.Location[6:], name=d.Name, guid=r.RelatedObjects[0].GlobalId, **{k: w.get(k) for k in ('ort', 'entzerrung', 'notiz', 'datum')}))
        return aus

    # ---- Grundrissdaten fuer die Oberflaeche
    def _grund(s, e):
        """Umriss von oben, je Bauteil nur einmal gerechnet"""
        if not hasattr(s, '_gr'): s._gr = {}
        if e.GlobalId not in s._gr:
            v, f = s.netz(e); t = v[f][:, :, :2]
            if len(t) > 400: g = _schatten(t) or MultiPoint(v[:, :2]).convex_hull
            else: g = unary_union([q.buffer(5e-4, join_style=2) for q in (Polygon(x) for x in t) if q.area > 1e-7] or [MultiPoint(v[:, :2]).convex_hull.buffer(0.002)]).buffer(-4e-4, join_style=2).simplify(0.002)
            s._gr[e.GlobalId] = [[[round(float(x), 3), round(float(y), 3)] for x, y in q.exterior.coords[:-1]] for q in (g.geoms if hasattr(g, 'geoms') else [g]) if q.geom_type == 'Polygon']
        return s._gr[e.GlobalId]
    def _stufen(s, e):
        """Trittflaechen einer Treppe von unten nach oben: [(z, Umriss)]"""
        if not hasattr(s, '_gr'): s._gr = {}
        k = e.GlobalId + '/s'
        if k not in s._gr:
            v, f = s.netz(e); t = v[f]; n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]); L = np.linalg.norm(n, axis=1); ob = (L > 1e-9) & (n[:, 2] > 0.99 * L); je = {}
            for q in t[ob]: je.setdefault(round(float(q[0, 2]) / 0.02), []).append(q)
            aus = []
            for z in sorted(je):
                g = unary_union([Polygon(q[:, :2]).buffer(5e-4, join_style=2) for q in je[z]]).buffer(-4e-4, join_style=2).simplify(0.002)
                for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                    if q.geom_type == 'Polygon' and q.area > 0.03: aus.append((round(float(je[z][0][0, 2]), 3), [[round(float(a), 3), round(float(b), 3)] for a, b in q.exterior.coords[:-1]]))
            s._gr[k] = aus
        return s._gr[k]
    def _objektliste(s):
        aus = []
        for e in s.f.by_type('IfcElement'):
            if e.is_a('IfcOpeningElement') or kategorie(e) != 'objekte' or U.get_pset(e, s.PSET) or not s.heil(e): continue
            k = s._kasten(e); c = stock_von(e); t = U.get_type(e); z0 = float(getattr(c, 'Elevation', 0) or 0); p = U.get_pset(e, s.P + '_Objekt') or {}
            aus.append(dict(guid=e.GlobalId, klasse=e.is_a(), name=e.Name, geschoss=c.Name if c else None, kategorie=p.get('Kategorie') or next((q for q, v in OBJEKTART.items() if e.is_a(v[0])), 'sonstiges'), typ=t.GlobalId if t and s._typdef(t) else None, **{q: round(v, 3) if isinstance(v, float) else v for q, v in k.items()}, ueber=round(k['z'] - z0, 3), grund=s._grund(e),
                            anschluesse=[dict(guid=q.GlobalId, name=q.Name, gewerk=(U.get_pset(q, 'Strom_Anschluss') or {}).get('Gewerk', 'EL'), richtung=(U.get_pset(q, 'Strom_Anschluss') or {}).get('Richtung', 'beide'), lage=[round(float(x), 3) for x in PL.get_local_placement(q.ObjectPlacement)[:3, 3]]) for r in getattr(e, 'IsNestedBy', ()) for q in r.RelatedObjects if q.is_a('IfcDistributionPort') and q.ObjectPlacement]))
        return aus

    OBJEKTE = ('objekttyp_anlegen', 'objekttyp_aendern', 'objekttyp_loeschen', 'objekt_anlegen', 'objekt_aendern', 'objekt_loeschen', 'verbinden', 'leitung_aendern', 'punkt_anlegen', 'punkt_aendern', 'punkt_loeschen', 'foto_anlegen', 'foto_aendern', 'foto_loeschen')
