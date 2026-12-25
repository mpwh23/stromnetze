# -*- coding: utf-8 -*-
"""STROM184: Fremde IFC-Dateien aufbereiten und pruefen, bisherige Zeichnungen in ein IFC umwandeln."""
import collections, json, math, re
import ifcopenshell, ifcopenshell.api, ifcopenshell.geom, ifcopenshell.guid
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from ifc_kern import Fehler, Modell, TYPEN, _einst
from ifc_objekte import kategorie
from ifc_zeichnen import leeres_ifc
from ifc_bau import _teile

api = ifcopenshell.api.run
KATNAME = {'waende': 'Wände', 'decken': 'Decken und Bekleidungen', 'dach': 'Dach', 'treppen': 'Treppen und Geländer', 'tueren': 'Türen', 'fenster': 'Fenster', 'tragwerk': 'Tragwerk und Schornstein', 'raeume': 'Räume', 'gelaende': 'Gelände', 'verteiler': 'Verteiler', 'auslaesse': 'Auslässe', 'leitungen': 'Leitungen', 'objekte': 'Objekte', 'punkte': 'Offene Punkte'}
# fremde Anschluesse: (Klasse, PredefinedType oder None) -> Typ in dieser App
UEBERNAHME = (('IfcOutlet', 'DATAOUTLET', 'datendose'), ('IfcOutlet', 'AUDIOVISUALOUTLET', 'antennendose'), ('IfcOutlet', 'COMMUNICATIONSOUTLET', 'telefondose'), ('IfcOutlet', None, 'steckdose'), ('IfcSwitchingDevice', 'DIMMERSWITCH', 'dimmer'), ('IfcSwitchingDevice', 'MOMENTARYSWITCH', 'taster'), ('IfcSwitchingDevice', None, 'schalter'), ('IfcLightFixture', None, 'leuchte'), ('IfcLamp', None, 'leuchte'), ('IfcJunctionBox', None, 'abzweigdose'), ('IfcElectricDistributionBoard', None, 'verteiler'), ('IfcSensor', 'SMOKESENSOR', 'rauchmelder'), ('IfcSensor', None, 'bewegungsmelder'), ('IfcUnitaryControlElement', None, 'thermostat'), ('IfcAirTerminal', None, 'abluft'), ('IfcSpaceHeater', None, 'heizkoerper'), ('IfcValve', None, 'absperrhahn'), ('IfcFlowMeter', 'WATERMETER', 'wasserzaehler'), ('IfcFlowMeter', None, 'stromzaehler'))

def lesen(daten):
    """Beliebiges IFC einlesen und auf IFC4 in Metern bringen. Ergebnis: (ifc, Liste der Schritte)"""
    try: f = ifcopenshell.file.from_string(daten.decode('utf-8', 'replace') if isinstance(daten, bytes) else daten); schema = f.schema; projekte = f.by_type('IfcProject')
    except Exception as e: raise Fehler(f'Datei ist kein lesbares IFC: {str(e)[:120]}', 422)
    if not projekte: raise Fehler('Die Datei enthält kein IFC-Projekt', 422)
    tat = []
    if schema.startswith('IFC2X3'):
        import ifcopenshell.util.schema as S
        n = ifcopenshell.file(schema='IFC4'); m = S.Migrator()
        try:
            m.preprocess(f, n)
            for e in f: m.migrate(e, n)
        except Exception as e: raise Fehler(f'Die Datei ist IFC2x3 und ließ sich nicht nach IFC4 umsetzen: {str(e)[:160]}', 422)
        f = n; tat.append('Von IFC2x3 nach IFC4 umgesetzt')
    elif schema.startswith('IFC4X3'): tat.append('Schema IFC4X3 beibehalten')
    elif schema != 'IFC4': raise Fehler(f'Schema {schema} wird nicht unterstützt', 422)
    import ifcopenshell.util.unit as Un
    try: k = float(Un.calculate_unit_scale(f))
    except Exception: k = 1.0
    if abs(k - 1) > 1e-9:
        try: f = Un.convert_file_length_units(f, 'METER')
        except Exception as e: raise Fehler(f'Die Längeneinheit ließ sich nicht in Meter umrechnen: {str(e)[:160]}', 422)
        tat.append(f'Längen in Meter umgerechnet (vorher 1 Einheit = {k:g} m)'.replace('.', ','))
    return f, tat

def aufbereiten(daten):
    """Modell, das alle Bereiche der App bearbeiten koennen. Bauteile bleiben unveraendert, fehlende Angaben werden ergaenzt."""
    f, tat = lesen(daten); m = Modell(ifc=f); m.vorrechnen()
    if m.P == 'Haus415' or any((p.Name or '') == 'Strom' for p in f.by_type('IfcPropertySet')): return m, tat                              # schon von hier
    st = f.by_type('IfcBuildingStorey')
    if not f.by_type('IfcBuilding'):
        b = api('root.create_entity', f, ifc_class='IfcBuilding', name='Gebäude'); api('aggregate.assign_object', f, products=[b], relating_object=(f.by_type('IfcSite') or f.by_type('IfcProject'))[0]); api('geometry.edit_object_placement', f, product=b, matrix=np.eye(4)); tat.append('Gebäude ergänzt')
    # Weit weg vom Ursprung (Landeskoordinaten): Modell heranholen
    P = [PL.get_local_placement(e.ObjectPlacement)[:3, 3] for e in f.by_type('IfcElement') if e.ObjectPlacement]
    if P:
        M = np.median(np.array(P), axis=0)
        if math.hypot(M[0], M[1]) > 1000:
            o = np.round(M[:2]); n = 0
            for l in f.by_type('IfcLocalPlacement'):
                if l.PlacementRelTo is None: c = l.RelativePlacement.Location; k = list(c.Coordinates) + [0.] * (3 - len(c.Coordinates)); l.RelativePlacement.Location = f.createIfcCartesianPoint((float(k[0] - o[0]), float(k[1] - o[1]), float(k[2]))); n += 1
            tat.append(f'Modell um {o[0]:.0f} / {o[1]:.0f} m zum Ursprung geholt (Landeskoordinaten)'); b = f.by_type('IfcBuilding')[0]; m._pset(b, 'Strom_Import', dict(Versatz_X=float(o[0]), Versatz_Y=float(o[1])))
    if not st:
        import ifc_zeichnen as Z; Z._geschoss_neu(f, f.by_type('IfcBuilding')[0], 'Erdgeschoss', 0., 2.5, 0.); m._pset(f.by_type('IfcBuildingStorey')[0], 'Strom_Geschoss', dict(Automatik=False)); tat.append('Geschoss ergänzt'); st = f.by_type('IfcBuildingStorey')
    namen = set(); lagen = {}
    for i, x in enumerate(st):
        z = float(PL.get_local_placement(x.ObjectPlacement)[2, 3]) if x.ObjectPlacement else 0.; lagen[x] = z
    gleich = len({round(z, 3) for z in lagen.values()}) == 1 and len({round(x.Elevation or 0, 3) for x in st}) > 1
    for i, x in enumerate(st):
        if not gleich and abs((x.Elevation or 0) - lagen[x]) > 1e-3 or x.Elevation is None: x.Elevation = lagen[x]
        n = (x.Name or x.LongName or f'Ebene {i + 1}').strip()
        while n in namen: n += "'"
        x.Name = n; namen.add(n)
    # Bauteile ohne Geschoss: nach der Hoehe zuordnen
    hoch = sorted(st, key=lambda x: x.Elevation); lose = [e for e in f.by_type('IfcElement') if e.Representation and not e.is_a('IfcOpeningElement') and U.get_container(e) is None and not getattr(e, 'Decomposes', ())]
    for e in lose:
        if not m.heil(e): continue
        z = float(m.netz(e)[0][:, 2].min()) + 0.3; api('spatial.assign_container', f, products=[e], relating_structure=next((x for x in reversed(hoch) if x.Elevation <= z), hoch[0]))
    if lose: tat.append(f'{len(lose)} Bauteile ohne Geschoss nach ihrer Höhe zugeordnet')
    # Raumkuerzel
    ra = f.by_type('IfcSpace'); neu = 0; da = {x.Name for x in ra if re.fullmatch('[A-ZÄÖÜ][A-ZÄÖÜ0-9]', x.Name or '')}; doppelt = collections.Counter(x.Name for x in ra)
    for x in ra:
        if re.fullmatch('[A-ZÄÖÜ][A-ZÄÖÜ0-9]', x.Name or '') and doppelt[x.Name] == 1: continue
        m._raeume = {}; k = m._kuerzel(None, re.sub('[^A-Za-zÄÖÜäöü]', '', x.LongName or x.Name or '') or 'Raum', da); da.add(k); m._pset(x, m.P, dict(Kuerzel=k)); neu += 1
        if not x.LongName: x.LongName = x.Name
    m._raeume = None
    if neu: tat.append(f'{neu} Räume haben ein Kürzel bekommen (Name bleibt)')
    if not ra and f.by_type('IfcWall'):
        n = 0
        for x in hoch:
            try: m.raeume_erkennen(dict(geschoss=x.GlobalId, min=0.8)); n += 1
            except Exception: m._warte = []; continue
        c = len(f.by_type('IfcSpace'))
        if c: tat.append(f'{c} Räume aus den Wänden erkannt (die Datei enthielt keine)')
    n = _anschluesse(m)
    if n: tat.append(f'{n} vorhandene Auslässe und Geräte den Raumwänden zugeordnet')
    g = [x for x in f.by_type('IfcBuilding')][0]; m._pset(g, 'Strom_Import', dict(Schritte='\n'.join(tat)[:3000])); m._veraendert(); return m, tat

def _anschluesse(m):
    """Vorhandene Auslaesse an Waenden und Decken so beschreiben, dass Wanddetail und Verteiler sie kennen"""
    n = 0
    for e in m.f.by_type('IfcElement'):
        if U.get_pset(e, m.PSET) or not m.heil(e) or not e.ObjectPlacement: continue
        typ = next((t for k, p, t in UEBERNAHME if e.is_a(k) and (p is None or getattr(e, 'PredefinedType', None) == p)), None)
        if not typ: continue
        v, _ = m.netz(e); lo, hi = v.min(0), v.max(0); c = (lo + hi) / 2; best = None
        for r in m.raeume.values():
            if not r['z0'] - 0.1 <= c[2] <= r['z0'] + 5: continue
            for w in r['waende']:
                t = (np.array(w['rechts']) - np.array(w['links'])) / w['laenge']; q = c[:2] - np.array(w['links']); l = float(q @ t); a = abs(float(q @ np.array(w['normale']))) - max(abs((hi - lo)[:2] @ np.abs(np.array(w['normale']))) / 2, 0)
                if -0.02 <= l <= w['laenge'] + 0.02 and a < 0.08 and (best is None or a < best[0]): best = (a, r, w, min(max(l, 0), w['laenge']))
        if best: _, r, w, l = best; daten = dict(Ort=w['code'], Raum=r['code'], Abstand_links=round(l, 3), Hoehe=round(float(c[2] - r['z0']), 3))
        else:
            r = next((r for r in m.raeume.values() if r['poly'].contains(Point(c[0], c[1])) and r['z0'] - 0.1 <= c[2] <= m._oben(r, c[0], c[1]) + 0.3), None)
            if not r: continue
            a, b = m.abstand_nw(r, c); daten = dict(Ort=f"{r['code']}-{'DECKE' if c[2] > r['z0'] + 1.2 else 'BODEN'}", Raum=r['code'], Abstand_Nord=a, Abstand_West=b)
        # Der Einbaupunkt der App liegt an der Wandoberflaeche, Mitte des Geraets: Lage umsetzen, Koerper bleibt am Platz
        M = np.eye(4)
        if best: W = np.array(w['normale']); x = np.array(w['links']) + (np.array(w['rechts']) - np.array(w['links'])) / w['laenge'] * l; M[:3, 0] = [W[1], -W[0], 0]; M[:3, 1] = [W[0], W[1], 0]; M[:3, 3] = [x[0], x[1], c[2]]
        else: M[:3, 3] = [c[0], c[1], lo[2]]
        _umsetzen(m, e, M); m._pset(e, m.PSET, dict(Typ=typ, Herkunft='plan', Montage='unbekannt', **daten)); n += 1
        if not any(r.is_a('IfcRelAssignsToGroup') for r in e.HasAssignments): m._ins_system(e, m._system(TYPEN[typ][5]))
    return n
def _umsetzen(m, e, M):
    """Neuer Bezugspunkt, Koerper als Netz an unveraenderter Stelle"""
    f = m.f; v, fc, farbe = m.form(e); q = (np.c_[v, np.ones(len(v))] @ np.linalg.inv(M).T)[:, :3]; api('geometry.edit_object_placement', f, product=e, matrix=M, should_transform_children=False)
    k = f.createIfcTriangulatedFaceSet(f.createIfcCartesianPointList3D([[float(x) for x in p] for p in q]), None, None, [[int(i) + 1 for i in t] for t in fc], None); alt = e.Representation; e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(m._body(), 'Body', 'Tessellation', [k])])
    if not f.get_inverse(alt): U.remove_deep2(f, alt)
    m._faerben(e, rgb=tuple(farbe[:3])); m._veraendert(e)

def bericht(m):
    """Was steckt im Modell, was fehlt, was laesst sich nicht bearbeiten"""
    f = m.f; z = collections.Counter(); hin = []; H = lambda art, text, l=(): hin.append(dict(art=art, text=text, guids=[e.GlobalId for e in list(l)[:200]]))
    for e in list(f.by_type('IfcElement')) + f.by_type('IfcSpace') + f.by_type('IfcAnnotation'):
        if e.is_a('IfcOpeningElement') or (e.is_a('IfcAnnotation') and e.ObjectType != 'OFFENER_PUNKT'): continue
        z[kategorie(e, bool(U.get_pset(e, m.PSET)) and not e.is_a('IfcFlowSegment'))] += 1
    el = [e for e in f.by_type('IfcElement') if not e.is_a('IfcOpeningElement')]; l = [e for e in el if e.Representation and not m.heil(e)]
    if l: H('fehler', f'{len(l)} Bauteile haben einen Körper, der sich nicht berechnen lässt', l)
    l = [e for e in el if not e.Representation and not m._np(e) and not e.is_a('IfcElementAssembly') and not e.is_a('IfcProtectiveDevice') and not getattr(e, 'Decomposes', ())]
    if l: H('info', f'{len(l)} Bauteile haben keinen Körper und sind nur in den Listen sichtbar', l)
    l = [e for e in el if e.Representation and U.get_container(e) is None and not getattr(e, 'Decomposes', ())]
    if l: H('warnung', f'{len(l)} Bauteile gehören zu keinem Geschoss', l)
    nicht = []
    for w in f.by_type('IfcWall'):
        if not m.heil(w): continue
        try: m._umriss(w)
        except Exception: nicht.append(w)
    if nicht: H('warnung', f'{len(nicht)} Wände haben eine Form, die sich im Blueprint nicht bearbeiten lässt', nicht)
    for st in m._stapel():
        ra = m._stockraeume(st)
        for i, a in enumerate(ra):
            for b in ra[i + 1:]:
                if a['poly'].intersection(b['poly']).area > 0.02: H('warnung', f"Räume {a['code']} {a['name']} und {b['code']} {b['name']} überschneiden sich", (a['ifc'], b['ifc']))
        if not ra and m._bauteile(st, ['IfcWall']): H('info', f'„{st.Name}“ hat Wände, aber keine Räume. Im Blueprint gibt es dafür „Räume erkennen“.', [st])
    l = [e for e in f.by_type('IfcDoor') + f.by_type('IfcWindow') if not e.FillsVoids]
    if l: H('info', f'{len(l)} Türen oder Fenster sitzen in keiner Wandöffnung und lassen sich nur ansehen', l)
    l = [e for e in f.by_type('IfcSpace') if not m.heil(e)]
    if l: H('warnung', f'{len(l)} Räume haben keinen Körper', l)
    l = [e for e in f.by_type('IfcSpace') if (lambda r: r and not r['waende'])(m.raeume.get(m.code_von(e)))]
    if l: H('info', f'{len(l)} Räume haben keine ebenen Wandflächen (rund oder sehr klein)', l)
    an = [e for e in el if (U.get_pset(e, m.P) or {}).get('Annahme')]
    if an: H('info', f'{len(an)} Bauteile beruhen auf einer Annahme', an)
    ve = [e for e in el if (U.get_pset(e, m.PSET) or {}).get('Herkunft') == 'vermutet']
    if ve: H('info', f'{len(ve)} Einbauten oder Leitungen sind nur vermutet', ve)
    ei = [e for e in el if (U.get_pset(e, m.PSET) or {}).get('Typ') and not e.is_a('IfcFlowSegment') and not e.is_a('IfcElectricDistributionBoard')]; an_ = set()
    for e in f.by_type('IfcFlowSegment'): p = U.get_pset(e, m.PSET) or {}; an_ |= {p.get('Von'), p.get('Nach')}
    l = [e for e in ei if e.GlobalId not in an_]
    if l: H('info', f'{len(l)} Auslässe sind noch mit nichts verbunden', l)
    imp = next((U.get_pset(b, 'Strom_Import') for b in f.by_type('IfcBuilding') if U.get_pset(b, 'Strom_Import')), None) or {}; h = f.header; prog = ''
    try: prog = str(h.file_name.originating_system or '')
    except Exception: pass
    return dict(schema=f.schema, programm=prog, projekt=f.by_type('IfcProject')[0].Name, zahlen=[dict(kategorie=k, name=KATNAME[k], anzahl=z[k]) for k in KATNAME if z[k]], schritte=[x for x in str(imp.get('Schritte') or '').split('\n') if x], hinweise=hin)


# ---------------------------------------------------------------- bisherige Zeichnung -> IFC
def _verschmelzen(m, l):
    """Wandstuecke, die zusammen wieder ein Rechteck ergeben, zu einer Wand machen"""
    l = list(l); weiter = True
    while weiter:
        weiter = False
        for i in range(len(l)):
            for j in range(i + 1, len(l)):
                if l[i].distance(l[j]) > 0.002: continue
                u = unary_union([l[i].buffer(.001, join_style=2), l[j].buffer(.001, join_style=2)]).buffer(-.001, join_style=2); k = min(x.minimum_rotated_rectangle.area for x in (l[i], l[j]))
                if u.geom_type == 'Polygon' and k > 0.005 and u.area > 0.995 * u.minimum_rotated_rectangle.area: l[i] = m._glatt(u); del l[j]; weiter = True; break
            if weiter: break
    return l

def aus_projekt(d, name=None):
    """strom-Projektdatei (Format siehe Projektdokument) in ein IFC umwandeln. treppen = [{roomId, stufen: [{z, points}], hoehe}] kommt aus der Oberflaeche"""
    if not isinstance(d, dict) or d.get('format') != 'strom-projekt': raise Fehler('Das ist keine Projektdatei der Stromnetze-App')
    B = {e['key']: e.get('json', e.get('text')) for e in d.get('browserData') or [] if isinstance(e, dict) and 'key' in e}; fl = d.get('floor') or {}; fid = str(fl.get('id')); L = f'strom.floorplan.layers.{fid}.'; prot = []; zahl = lambda v, s: float(v) if isinstance(v, (int, float)) and math.isfinite(v) else s
    H0 = zahl(B.get(f'strom.wall.height.{fid}'), None) or zahl(fl.get('heightM'), 2.5); eb = B.get(L + 'list'); eb = [e for e in eb if isinstance(e, dict) and e.get('id')] if isinstance(eb, list) else []; eb = eb or [dict(id='layer-main', name=fl.get('name') or 'Erdgeschoss', heightM=H0)]
    zu = B.get(L + 'roomAssignments') or {}; ri = B.get(L + 'stairDirections147') or {}; ge, z, da = [], 0., set(); unten = eb[::-1]; LANG = {'KG': 'Kellergeschoss', 'EG': 'Erdgeschoss', 'OG': 'Obergeschoss', 'DG': 'Dachgeschoss', 'SP': 'Spitzboden'}
    for i, e in enumerate(unten):
        h = zahl(e.get('heightM'), H0); s = zahl(e.get('slabThicknessM'), 0.); z += s if i else 0; n = str(e.get('name') or f'Ebene {i + 1}').strip(); n = LANG.get(n.upper(), n)
        while n in da: n += "'"
        da.add(n); ge.append(dict(id=e['id'], name=n, okff=round(z, 4), hoehe=h, boden=s)); z += h
    null = next((g['okff'] for g in ge if g['id'] == B.get(L + 'zeroLevel151')), 0.)
    for g in ge: g['okff'] = round(g['okff'] - null, 4)
    m = Modell(ifc=leeres_ifc(name or (d.get('object') or {}).get('name') or 'Haus', ge)); stock = {g['id']: st for g, st in zip(ge, m.f.by_type('IfcBuildingStorey'))}; haupt = ge[-1]['id'] if ge else None; code = {}; P2 = lambda q: (float(q['x']), -float(q['y'])); alle = {r['id']: r for r in d.get('rooms') or []}; ebene = lambda r: zu.get(r['id']) if zu.get(r['id']) in stock else ('layer-main' if 'layer-main' in stock else haupt)
    for g in ge:
        st = stock[g['id']]; ra = [r for r in alle.values() if ebene(r) == g['id']]; polys = []; aussen = []; dt = []
        for r in ra:
            try: p = Polygon([P2(q) for q in r['vertices']]).buffer(0)
            except Exception: prot.append(f"„{r.get('name')}“ hat keine gültige Form"); continue
            if p.geom_type != 'Polygon' or p.area < 0.05: prot.append(f"„{r.get('name')}“ hat keine gültige Form"); continue
            if str(r.get('name')).startswith('__strom_outer_wall__'): aussen.append((p, zahl(r.get('wallThicknessM'), .3))); continue
            v = next((k for k, q, _ in polys if q.intersection(p).area > 0.5 * min(p.area, q.area)), None)
            if v: code[r['id']] = v; prot.append(f"„{r.get('name')}“ liegt auf „{alle[v]['name']}“ und wurde zusammengefasst"); continue
            for _, q, _ in polys: p = p.difference(q)
            p = m._glatt(p)
            if p is not None: polys.append((r['id'], p, zahl(r.get('wallThicknessM'), .115))); dt.append(polys[-1][2])
        if not polys and not aussen: continue
        M = unary_union([p for _, p, _ in polys]) if polys else Polygon(); O = unary_union([p for p, _ in aussen]) if aussen else None; ringe = [p.buffer(max(t, .03), join_style=2, mitre_limit=4) for _, p, t in polys]; eng = lambda R: R.difference(R.buffer(-0.3, join_style=2).buffer(0.302, join_style=2, mitre_limit=8))
        if O is not None: O = O.union(M); W = unary_union([eng(O.difference(M)), unary_union(ringe).intersection(O) if ringe else Polygon(), *[p.difference(p.buffer(-t, join_style=2, mitre_limit=8)) for p, t in aussen]]).difference(M)
        else: C = M.buffer(0.3, join_style=2, mitre_limit=4).buffer(-0.3, join_style=2, mitre_limit=4); W = unary_union([eng(C.difference(M)), *ringe]).difference(M)
        W = W.buffer(-0.004, join_style=2).buffer(0.004, join_style=2, mitre_limit=8); O1 = [O] if O is not None else []; INN = [q for p, t in aussen for q in _teile(p.buffer(-t, join_style=2, mitre_limit=8))]; st_h = g['hoehe']; nr = 0
        for q in _verschmelzen(m, m._zerlegen(W, [p for _, p, _ in polys] or INN, 0.6, 0.004, 0.0, INN)): nr += 1; m._wand_neu(st, q, st_h, aussen=bool(O1) and q.buffer(0.02).intersects(O.exterior if O.geom_type == 'Polygon' else O.boundary), herkunft='plan')
        for i, p, _ in polys:
            n = re.sub(r'\s*\((?:aufwärts|abwärts)\)$', '', str(alle[i].get('name') or 'Raum')); k = m._kuerzel(None, n); m._raum_neu(st, p, st_h, n, k, alle[i].get('roomType') == 'stair'); code[i] = i; alle[i]['_k'] = k
        m._setzen()
    k = lambda i: alle.get(code.get(i), {}).get('_k')
    def stelle(o):
        """Raumwand, Abstand der Mitte von links, Wandlaenge der alten Kante"""
        r = alle.get(o.get('roomId')); c = k(o.get('roomId'))
        if not r or not c or c not in m.raeume: return None
        v = r['vertices']; i = int(o.get('edgeIndex', 0)) % len(v); a, b = P2(v[i]), P2(v[(i + 1) % len(v)]); l = math.dist(a, b); p = np.array(a) + (np.array(b) - np.array(a)) * float(o['x']); best = None
        for w in m.raeume[c]['waende']:
            t = (np.array(w['rechts']) - np.array(w['links'])) / w['laenge']; q = p - np.array(w['links']); u = float(q @ t); ab = abs(float(q @ np.array(w['normale'])))
            if -0.02 <= u <= w['laenge'] + 0.02 and ab < 0.12 and abs(float((np.array(b) - np.array(a)) @ t)) > 0.98 * l and (best is None or ab < best[0]): best = (ab, w, u)
        return (best[1], best[2], l) if best else None
    fertig = set(); frei = 0; ob = d.get('wallObjects') or []
    for o in sorted(ob, key=lambda o: (o['objectType'] == 'socket', str(o.get('groupId') or o['id']))):
        gid = str(o.get('groupId') or o['id'])
        if o['objectType'] != 'socket' and gid in fertig: continue
        s = stelle(o)
        if not s: continue
        w, u, l = s; br, ho = float(o['w']) * l, float(o['h']) * H0; uk = 0 if o['objectType'] == 'door' else max((1 - float(o['y']) - float(o['h']) / 2) * H0, 0); raum = m.raeume[w['code'].split('-')[0]]; offen = gid.startswith('wall-open:'); hmax = min(q[1] for q in m.wandprofil(raum, w) if q[1] > 0.5) if any(q[1] > 0.5 for q in m.wandprofil(raum, w)) else 2.5
        try:
            if o['objectType'] == 'socket': m.befehl(dict(befehl='einbau_anlegen', typ='steckdose', ort=w['code'], links=round(u, 3), hoehe=round((1 - float(o['y'])) * H0, 3), herkunft='plan'))
            else:
                n = np.array(w['normale']); q = np.array(w['links']) + (np.array(w['rechts']) - np.array(w['links'])) / w['laenge'] * u + n * .03
                if any(x['code'] != raum['code'] and x['geschoss'] == raum['geschoss'] and x['poly'].contains(Point(q)) for x in m.raeume.values()): fertig.add(gid); frei += 1; continue      # Raeume stossen ohne Wand aneinander
                ho = min(ho, hmax - uk - (.02 if offen else 0)); fehler = None
                for schmal in (1, .97, .94, .9, .84, .76):                          # knapp am Wandende: Oeffnung etwas schmaler
                    bb = min(br * schmal, w['laenge'] - .05); li = min(max(u - bb / 2, .025), w['laenge'] - bb - .025)
                    try: m.befehl(dict(befehl='oeffnung_anlegen', art='durchgang' if offen else 'tuer' if o['objectType'] == 'door' else 'fenster', ort=w['code'], links=round(li, 3), breite=round(bb, 3), hoehe=round(ho, 3), bruestung=round(uk, 3), herkunft='plan')); fehler = None; break
                    except Fehler as e: fehler = e
                if fehler: raise fehler
            fertig.add(gid)
        except Fehler as e: prot.append(f"{ {'door': 'Tür', 'window': 'Fenster'}.get(o['objectType'], 'Steckdose')} an {w['code']}: {e}")
    if frei: prot.append(f'{frei} Durchgänge zwischen Räumen ohne Wand brauchen keine Öffnung')
    # Treppen: genaue Stufen aus dem Import oder aus der Oberflaeche berechnete
    tr = {t.get('roomId'): t for t in d.get('treppen') or [] if isinstance(t, dict)}
    for r in alle.values():
        T = B.get('strom-stair-treads181:' + r['id']); g = next((x for x in ge if x['id'] == ebene(r)), None); i = ge.index(g) if g else 0
        if str(ri.get(r['id'])) == 'down' and i and (T or r['id'] in tr): g = ge[i - 1]
        if isinstance(T, dict) and T.get('treads'): l = [dict(nr=t['step'], punkte=[P2(q) for q in t['points']]) for t in T['treads']]; n = int(T['risers'])
        elif r['id'] in tr:
            t = tr[r['id']]; hh = sorted({round(float(q['z']), 3) for q in t['stufen']}); hoch = float(t.get('hoehe') or 0) or (hh[-1] + (hh[1] - hh[0] if len(hh) > 1 else .18)); l = [dict(nr=hh.index(round(float(q['z']), 3)) + 1, punkte=[P2(p) for p in q['points']]) for q in t['stufen']]; n = max(len(hh) + 1, round(hoch / max(hh[0], .05))) if hh else 0
        else: continue
        try: m.befehl(dict(befehl='treppe_anlegen', geschoss=m.f.by_guid(stock[g['id']].GlobalId).Name, stufen=l, steigungen=n, herkunft='plan'))
        except Fehler as e: prot.append(f"Treppe „{r.get('name')}“: {e}")
    # Dachschraegen: gleiche Ebene in mehreren Raeumen wird eine Dachflaeche
    da_ = {}
    for q in B.get(f'strom.floorplan.roofSlopes148.{fid}') or []:
        try: a, b = P2(q['start']), P2(q['end']); w = -math.radians(float(q['directionDeg'])); t = math.tan(math.radians(float(q['pitchDeg']))); c = float(q['startHeightM']) - (math.cos(w) * a[0] + math.sin(w) * a[1]) * t; s = (q['levelId'], round(math.cos(w) * t, 2), round(math.sin(w) * t, 2), round(c, 1)); da_.setdefault(s, dict(q=q, a=a, b=b, w=w, r=[]))['r'].append(k(q['roomId']))
        except (KeyError, TypeError, ValueError): prot.append('Eine Dachschräge war unvollständig')
    for s, x in da_.items():
        q = x['q']; g = next((g for g in ge if g['id'] == s[0]), None)
        if not g: continue
        try: m.befehl(dict(befehl='dach_anlegen', geschoss=g['name'], von=x['a'], nach=x['b'], neigung=float(q['pitchDeg']), hoehe=float(q['startHeightM']), richtung=math.degrees(x['w']), raeume=[c for c in x['r'] if c], name=q.get('name') or ''))
        except Fehler as e: prot.append(f'Dachschräge: {e}')
    m.boden_nachfuehren(); g = m.f.by_type('IfcBuilding')[0]; m._pset(g, 'Strom_Import', dict(Schritte='\n'.join(['Aus der bisherigen Zeichnung umgewandelt', *prot])[:3000])); m._veraendert(); return m, prot
