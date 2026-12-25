# -*- coding: utf-8 -*-
"""Selbsttest nach der Installation: baut ein kleines Haus, erfasst etwas, erzeugt Plaene. Braucht keine Hausdatei."""
import json, os, shutil, sys, tempfile, threading, time, urllib.error, urllib.request
from http.server import ThreadingHTTPServer
import ifcopenshell, ifcopenshell.api, numpy as np
from anmeldung import Anmeldung
from ifc_dienst import mache_dienst
from ifc_kern import Ablage

api = ifcopenshell.api.run
def haus():
    f = ifcopenshell.file(schema='IFC4'); p = api('root.create_entity', f, ifc_class='IfcProject', name='Selbsttest')
    u = api('unit.add_si_unit', f, unit_type='LENGTHUNIT'); api('unit.assign_unit', f, units=[u]); c = api('context.add_context', f, context_type='Model'); b = api('context.add_context', f, context_type='Model', context_identifier='Body', target_view='MODEL_VIEW', parent=c)
    si, ge, st = (api('root.create_entity', f, ifc_class=k, name=n) for k, n in (('IfcSite', 'Grundstück'), ('IfcBuilding', 'Haus'), ('IfcBuildingStorey', 'Erdgeschoss'))); st.Elevation = 0.0
    for a, o in ((si, p), (ge, si), (st, ge)): api('aggregate.assign_object', f, products=[a], relating_object=o)
    def kiste(k, n, x0, y0, z0, x1, y1, z1, pt=None):
        e = api('root.create_entity', f, ifc_class=k, name=n, predefined_type=pt); m = np.eye(4); m[:3, 3] = ((x0 + x1) / 2, (y0 + y1) / 2, z0); api('geometry.edit_object_placement', f, product=e, matrix=m)
        g = f.createIfcExtrudedAreaSolid(f.createIfcRectangleProfileDef('AREA', None, None, x1 - x0, y1 - y0), None, f.createIfcDirection((0., 0., 1.)), z1 - z0); e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(b, 'Body', 'SweptSolid', [g])]); return e
    w = [kiste('IfcWall', n, *q) for n, q in (('Nord', (0., 0., 0., 4., .2, 2.5)), ('Süd', (0., 3.2, 0., 4., 3.4, 2.5)), ('Ost', (0., .2, 0., .2, 3.2, 2.5)), ('West', (3.8, .2, 0., 4., 3.2, 2.5)))] + [kiste('IfcSlab', 'Boden', 0., 0., -.2, 4., 3.4, 0., 'FLOOR')]
    c.TrueNorth = f.createIfcDirection((0., -1.))
    api('spatial.assign_container', f, products=w, relating_structure=st); r = kiste('IfcSpace', 'WO', .2, .2, 0., 3.8, 3.2, 2.5); r.LongName = 'Wohnen'; api('aggregate.assign_object', f, products=[r], relating_object=st)
    s = api('system.add_system', f, ifc_class='IfcDistributionSystem'); s.Name, s.ObjectType = 'Strom', 'EL'; return f.to_string().encode()

class Api:
    def anmelden(s, n, p): return dict(id='u1', name='Test') if (n, p) == ('u1', 'richtig') else None
    def objekte(s, n): return {'haus': 'Haus', 'neu1': 'Neu', 'zurueck': 'Zurueck'}

def main():
    d = tempfile.mkdtemp(); t0 = time.time(); srv = ThreadingHTTPServer(('127.0.0.1', 0), mache_dienst(Ablage(d + '/objekte'), None, Anmeldung(Api(), d + '/s.json'))); threading.Thread(target=srv.serve_forever, daemon=True).start(); keks = ''
    def ruf(m, p, daten=None):
        r = urllib.request.Request(f'http://127.0.0.1:{srv.server_address[1]}/{p}', data=daten if isinstance(daten, bytes) or daten is None else json.dumps(daten).encode(), method=m, headers={'X-Strom': '1', 'Cookie': keks})
        try:
            with urllib.request.urlopen(r) as x: return x.status, x.read(), x.headers
        except urllib.error.HTTPError as e: return e.code, e.read(), e.headers
    try:
        assert ruf('GET', 'objekte')[0] == 401, 'ohne Anmeldung gesperrt'
        assert ruf('POST', 'anmelden', dict(nutzer='u1', passwort='falsch'))[0] == 401, 'falsches Passwort'
        c, _, h = ruf('POST', 'anmelden', dict(nutzer='u1', passwort='richtig')); assert c == 200, 'Anmeldung'; keks = h['Set-Cookie'].split(';')[0]
        assert ruf('PUT', 'objekte/haus', haus())[0] == 201, 'Modell anlegen'
        c, b, _ = ruf('POST', 'objekte/haus/befehle', dict(basis=1, text='WO-N · Steckdose · 1,20 von links · Höhe 0,30\nWO-N · Schalter · 0,20 von links · Höhe 1,05')); assert c == 200, b
        a, z = json.loads(b)['ergebnis']; c, b, _ = ruf('POST', 'objekte/haus/befehle', dict(basis=2, befehle=[dict(befehl='leitung_auto', von=a, nach=z)])); assert c == 200, b
        c, b, _ = ruf('POST', 'objekte/haus/befehle', dict(basis=3, befehle=[dict(befehl='wand_anlegen', geschoss='EG', von=[2.5, .2], nach=[2.5, 3.2], dicke=.1, raumname='Kammer'), dict(befehl='oeffnung_anlegen', art='tuer', ort='KA-O', links=1, breite=.8, hoehe=2)])); assert c == 200, b
        w = json.loads(b)['ergebnis'][0]; c, b, _ = ruf('POST', 'objekte/haus/befehle', dict(basis=4, befehle=[dict(befehl='wand_verschieben', guid=w, um=.2, richtung='W')])); assert c == 200, b
        c, b, _ = ruf('GET', 'objekte/haus/ansicht'); assert sorted(x['code'] for x in json.loads(b)['raeume']) == ['KA', 'WO'], 'Umbau'
        c, b, _ = ruf('GET', 'objekte/haus/ansicht'); assert c == 200 and len(json.loads(b)['einbauten']) == 3, 'Ansicht'
        for p in ('grundriss?geschoss=EG', 'schnitt?achse=x&pos=2', 'wand?code=WO-N', 'raumbuch.csv'): c, b, _ = ruf('GET', 'objekte/haus/plan/' + p); assert c == 200 and len(b) > 100, (p, b[:200])
        # Stand 184: leeres Modell, Zeichnen, Objekt, Verbindung, Bericht
        assert ruf('POST', 'objekte/neu1/neu', dict(name='Neu'))[0] == 201, 'leeres Modell'
        c, b, _ = ruf('POST', 'objekte/neu1/befehle', dict(basis=1, befehle=[dict(befehl='raum_anlegen', geschoss='EG', punkte=[[0, 0], [4, 0], [4, 3], [0, 3]], name='Küche'), dict(befehl='raum_anlegen', geschoss='EG', punkte=[[4.115, 0], [7, 0], [7, 3], [4.115, 3]], name='Bad'), dict(befehl='geschoss_anlegen', name='Obergeschoss'), dict(befehl='geschoss_kopieren', von='EG', nach='OG', was='alles'), dict(befehl='dach_anlegen', geschoss='OG', von=[0, 0], nach=[7, 0], neigung=40, hoehe=1), dict(befehl='einbau_anlegen', typ='verteiler', ort='KÜ-W', links=1, hoehe=1.5), dict(befehl='einbau_anlegen', typ='steckdose', ort='BA-O', links=1, hoehe=.3)])); assert c == 200, b
        e = json.loads(b)['ergebnis']; c, b, _ = ruf('POST', 'objekte/neu1/befehle', dict(basis=2, befehle=[dict(befehl='verbinden', von=e[5], nach=e[6]), dict(befehl='objekt_anlegen', geschoss='EG', x=6, y=2, definition=dict(name='Speicher', kategorie='speicher', breite=.6, tiefe=.6, hoehe=1.5, form='zylinder'))])); assert c == 200, b
        c, b, _ = ruf('GET', 'objekte/neu1/ansicht'); a = json.loads(b); assert len(a['raeume']) == 4 and len(a['objekte']) == 1 and len(a['dach']) == 1, 'Zeichnen'
        assert ruf('GET', 'objekte/neu1/bericht')[0] == 200, 'Bericht'
        w = next(x for x in next(r for r in a['raeume'] if r['name'] == 'Küche')['waende'] if x['laenge'] > 3.9); c, b, _ = ruf('POST', 'objekte/neu1/befehle', dict(basis=3, befehle=[dict(befehl='einbau_anlegen', typ='durchfuehrung', ort=w['code'], links=.3, hoehe=2, durchmesser=.1), dict(befehl='bauteil_schieben', guid=a['objekte'][0]['guid'], dx=.05)])); assert c == 200, b
        c, b, _ = ruf('GET', 'objekte/neu1/sicherung'); assert c == 200 and b[:2] == b'PK', 'Sicherung'
        # Stand 185: Netzplan und Teilmodelle
        B = lambda n, l: (lambda v: ruf('POST', f'objekte/{n}/befehle', dict(basis=v, befehle=l)))(json.loads(ruf('GET', f'objekte/{n}/stand')[1])['version']); N = lambda **k: dict(befehl='netz_anlegen', **k); V = lambda a, b: dict(befehl='netz_verbinden', von=a, nach=b)
        c, b, _ = B('neu1', [dict(befehl='netz_aufnehmen', befehle=[N(typ='verteiler'), N(art='schutz', typ='ls', **{'in': '#0'}), N(typ='steckdose'), V('#1', '#2')])]); assert c == 200, b
        x = json.loads(ruf('GET', 'objekte/neu1/ansicht')[1]); o = {k['typ']: k['guid'] for k in x['netz']['offen']}; assert len(o) == 2 and len(x['netz']['kanten']) == 1 and x['stromkreise'], 'Netzplan'
        c, b, _ = B('neu1', [dict(befehl='netz_platzieren', guid=o['verteiler'], ort=w['code'], links=.8, hoehe=1.5), dict(befehl='netz_platzieren', guid=o['steckdose'], ort=w['code'], links=2.6, hoehe=.3), dict(befehl='netz_verlegen'), dict(befehl='objekt_anlegen', geschoss='EG', x=2, y=1.5, definition=dict(name='Tisch', kategorie='moebel', breite=1, tiefe=.6, hoehe=.7))]); assert c == 200, b
        x = json.loads(ruf('GET', 'objekte/neu1/ansicht')[1]); assert not x['netz']['offen'] and not x['netz']['kanten'] and len(x['modelle']) == 2, 'Platzieren und Teilmodell'
        c, b, _ = ruf('GET', f"objekte/neu1/ifc?modell={x['modelle'][1]['guid']}"); assert c == 200 and b'IFCFURNITURE' in b and b'IFCWALL(' not in b, 'Teilmodell ausgeben'
        assert ruf('POST', 'objekte/haus/teilmodell?name=Einrichtung', b)[0] == 201, 'Teilmodell laden'
        assert ruf('POST', 'objekte/haus/wiederherstellen', dict(basis=6, version=1))[0] == 200, 'Wiederherstellen'
        # Stand 186: Baustand, Form aus einer 3D-Datei, Sicherung
        c, b, _ = B('neu1', [dict(befehl='baustand_anlegen', name='Umbau', geplant=True)]); assert c == 200, b; p = json.loads(b)['ergebnis'][0]; x = json.loads(ruf('GET', 'objekte/neu1/ansicht')[1]); iw = next(q for q in x['waende'] if not {'O', 'W'} & set(q['aussen']))
        c, b, _ = B('neu1', [dict(befehl='wand_loeschen', guid=iw['guid'], baustand=p), dict(befehl='objekt_anlegen', geschoss='EG', x=2, y=2, baustand=p, definition=dict(name='Form', kategorie='moebel', breite=1, tiefe=1, hoehe=1, netze=[dict(farbe='#aa3300', v=[0, 0, 0, 1000, 0, 0, 0, 1000, 0, 0, 0, 1000], f=[0, 2, 1, 0, 1, 3, 0, 3, 2, 1, 2, 3])]))]); assert c == 200, b; o = json.loads(b)['ergebnis'][1]
        x = json.loads(ruf('GET', 'objekte/neu1/ansicht')[1]); assert x['zeiten'] == {iw['guid']: dict(abbruch=[p]), o: dict(ab=p)}, x['zeiten']; assert any(q['guid'] == o and len(q['f']) == 12 for q in x['koerper']), '3D-Form'
        c, b, _ = ruf('GET', f'objekte/neu1/ifc?baustand={p}'); assert c == 200 and iw['guid'].encode() not in b and o.encode() in b, 'Baustand ausgeben'
        c, b, _ = ruf('POST', 'sicherung-alle', {}); assert c == 200 and b[:2] == b'PK', 'Sicherung aller Projekte'; c, b, _ = ruf('PUT', 'sicherungen', b); assert c == 201, b; n = json.loads(b)['datei']
        assert ruf('POST', 'objekte/zurueck/aus-sicherung', dict(sicherung=n, objekt='neu1'))[0] == 201, 'Zurueckholen'; import sicherung; assert sicherung.automatisch(d)[1], 'automatische Sicherung'
        print(f'PASS Selbsttest IFC-Dienst ({time.time() - t0:.1f} s, ifcopenshell {ifcopenshell.version}, Python {sys.version.split()[0]})')
    finally: srv.shutdown(); shutil.rmtree(d)
if __name__ == '__main__': sys.stderr = open(os.devnull, 'w') if '-v' not in sys.argv else sys.stderr; main()
