# -*- coding: utf-8 -*-
"""Tests: python3 -m unittest -v   (IFC_TESTMODELL = Pfad zum Hausmodell)"""
import datetime, json, math, os, shutil, tempfile, threading, unittest, urllib.error, urllib.request
from http.server import ThreadingHTTPServer
import ifcopenshell, ifcopenshell.api
import ifc_kern as K
from ifc_dienst import mache_dienst
from anmeldung import Anmeldung, im_heimnetz
import ifc_plan
HAUS = os.environ.get('IFC_TESTMODELL', '415_Haus_Stufe2.ifc'); TOK = 'test-token-0123456789abcdefgh'

class Basis(unittest.TestCase):
    @classmethod
    def setUpClass(c):
        c.d = tempfile.mkdtemp(); c.a = K.Ablage(c.d + '/objekte'); c.srv = ThreadingHTTPServer(('127.0.0.1', 0), mache_dienst(c.a, TOK)); c.port = c.srv.server_address[1]
        threading.Thread(target=c.srv.serve_forever, daemon=True).start()
        with open(HAUS, 'rb') as h: c.roh = h.read()
    @classmethod
    def tearDownClass(c): c.srv.shutdown(); c.srv.server_close(); shutil.rmtree(c.d)
    def ruf(s, m, p, d=None, tok=TOK, kopf=None):
        b = d if isinstance(d, bytes) or d is None else json.dumps(d).encode()
        r = urllib.request.Request(f'http://127.0.0.1:{s.port}/{p}', data=b, method=m, headers={'Authorization': 'Bearer ' + tok, 'X-Nutzer': 'Test', **(kopf or {})})
        try:
            with urllib.request.urlopen(r) as x: t = x.read(); return x.status, (json.loads(t) if 'json' in x.headers['Content-Type'] else t)
        except urllib.error.HTTPError as e:
            t = e.read(); return e.code, (json.loads(t) if t else None)
    def objekt(s):
        n = 'o' + os.urandom(4).hex(); c, r = s.ruf('PUT', 'objekte/' + n, s.roh); s.assertEqual((c, r['version']), (201, 1)); return n
    def bef(s, o, basis, *l): return s.ruf('POST', f'objekte/{o}/befehle', dict(basis=basis, befehle=list(l)))

class Dienst(Basis):
    def test_01_anmeldung(s):
        s.assertEqual(s.ruf('GET', 'objekte', tok='falsch')[0], 401); s.assertEqual(s.ruf('GET', 'gesund', tok='falsch')[0], 200)
    def test_02_ansicht(s):
        o = s.objekt(); c, a = s.ruf('GET', f'objekte/{o}/ansicht'); s.assertEqual(c, 200)
        s.assertEqual(len(a['geschosse']), 5); s.assertEqual(len(a['raeume']), 21); s.assertEqual(len(a['gewerke']), 8)
        codes = [w['code'] for r in a['raeume'] for w in r['waende']]; s.assertEqual(len(codes), len(set(codes)))
        for r in a['raeume']:                                        # Umriss: Raum muss auf der richtigen Seite liegen
            for w in r['waende']: s.assertAlmostEqual(math.dist(w['links'], w['rechts']), w['laenge'], 2)
        s.assertEqual(s.ruf('GET', f'objekte/{o}/ansicht', kopf={'If-None-Match': f'"{o}-1-186"'})[0], 304)
    def test_03_steckdose_lage(s):
        o = s.objekt(); c, r = s.ruf('POST', f'objekte/{o}/befehle', dict(basis=1, text='HK-N · Doppelsteckdose · 1,20 von links · Höhe 1,10 · Aufputz')); s.assertEqual(c, 200, r)
        e = s.ruf('GET', f'objekte/{o}/ansicht')[1]['einbauten'][0]
        # Nordwand Heizungskeller: links = Westen (x groesser), Innenflaeche y = 0,395; OKFF -2,305
        [s.assertAlmostEqual(x, y, 2) for x, y in zip(e['lage'], (4.310, 0.395, -1.205))]; s.assertEqual(e['eigenschaften']['Montage'], 'Aufputz'); s.assertEqual(e['gewerk'], 'EL')
        k = next(q for q in s.ruf('GET', f'objekte/{o}/ansicht')[1]['koerper'] if q['guid'] == e['guid']); y = k['v'][1::3]
        s.assertGreaterEqual(min(y), 0.394); s.assertGreater(max(y), 0.42)     # Koerper steht in den Raum, nicht in die Wand
        d = s.ruf('GET', f'objekte/{o}/aenderungen?von=1&bis=2')[1]; s.assertEqual([q['guid'] for q in d['neu']], [e['guid']]); s.assertEqual(d['geloescht'], [])
        s.assertTrue(all(q['klasse'] == 'IfcDistributionSystem' for q in d['geaendert']), d['geaendert'])
    def test_04_alle_waende_alle_himmelsrichtungen(s):
        m = K.Modell(HAUS)
        for r in m.raeume.values():
            for w in r['waende']:
                if w['code'] in ('AS-S', 'SB-N', 'SB-S'): continue           # Traufseiten ohne Wandhoehe
                _, _, M = m.punkt(w['code'], w['laenge'] / 2, 0.05); mitte = [(a + b) / 2 for a, b in zip(w['links'], w['rechts'])]
                s.assertLess(math.dist(M[:2, 3], mitte), 0.01, w['code'])
    def test_05_grenzen(s):
        o = s.objekt(); t = dict(befehl='einbau_anlegen', typ='steckdose', hoehe=1)
        for falsch in (dict(ort='HK-N', links=9), dict(ort='XX-N', links=1), dict(ort='VR-N', links=1), dict(ort='HK-N', links='abc'), dict(ort='HK-N', links=float('inf')) , dict(ort='HK-N', links=1, hoehe=2.3), dict(ort='HK-N', links=1, typ='toaster')):
            c, r = s.bef(o, 1, {**t, **falsch}); s.assertEqual(c, 400, (falsch, r)); s.assertIn('fehler', r)
        s.assertEqual(s.ruf('GET', f'objekte/{o}/verlauf')[1][-1]['version'], 1)
    def test_06_dachschraege(s):
        o = s.objekt(); t = dict(befehl='einbau_anlegen', typ='steckdose', ort='GZ-W', hoehe=1.0)
        s.assertEqual(s.bef(o, 1, dict(t, links=3.4))[0], 400)            # aussen an der Traufe zu niedrig
        c, r = s.bef(o, 1, dict(t, links=0.5)); s.assertEqual(c, 200, r)
    def test_07_alles_oder_nichts_und_veraltet(s):
        o = s.objekt(); g = dict(befehl='einbau_anlegen', typ='schalter', ort='WE-S', links=1, hoehe=1.05)
        c, r = s.bef(o, 1, g, dict(g, links=99)); s.assertEqual((c, r['befehl_nr']), (400, 2)); s.assertEqual(s.ruf('GET', f'objekte/{o}/ansicht')[1]['einbauten'], [])
        s.assertEqual(s.bef(o, 1, g)[0], 200); c, r = s.bef(o, 1, g); s.assertEqual((c, r['aktuell']), (409, 2))
        s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', dict(befehle=[g]))[0], 428)
    def test_08_verschieben_aendern_loeschen(s):
        o = s.objekt(); g = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='steckdose', ort='AZ-O', links=1, hoehe=0.3))[1]['ergebnis'][0]
        c, r = s.bef(o, 2, dict(befehl='einbau_verschieben', guid=g, ort='WO-S', links=2), dict(befehl='einbau_aendern', guid=g, name='Neu', eigenschaften={'Notiz': 'x'})); s.assertEqual(c, 200, r)
        e = s.ruf('GET', f'objekte/{o}/ansicht')[1]['einbauten'][0]; s.assertEqual((e['name'], e['eigenschaften']['Ort'], e['lage'][1] > 10), ('Neu', 'WO-S', True))
        s.assertEqual(s.bef(o, 3, dict(befehl='einbau_loeschen', guid=g))[0], 200); s.assertEqual(s.ruf('GET', f'objekte/{o}/ansicht')[1]['einbauten'], [])
        d = s.ruf('GET', f'objekte/{o}/aenderungen?von=1&bis=4')[1]; s.assertEqual(d, dict(neu=[], geaendert=[], geloescht=[]))
    def test_09_gebaeude_geschuetzt(s):
        o = s.objekt(); w = next(q for q in s.ruf('GET', f'objekte/{o}/ansicht')[1]['koerper'] if q['klasse'] == 'IfcWall')
        s.assertEqual(s.bef(o, 1, dict(befehl='einbau_loeschen', guid=w['guid']))[0], 403)
    def test_10_stromkreis_und_leitung(s):
        o = s.objekt(); c, r = s.bef(o, 1, dict(befehl='kreis_anlegen', name='07 Keller', eigenschaften=dict(Sicherung='B16', Phase='L1')),
              dict(befehl='einbau_anlegen', typ='verteiler', ort='HK-O', links=1, hoehe=1.5, stromkreis='07 Keller'), dict(befehl='einbau_anlegen', typ='steckdose', ort='HK-S', links=2, hoehe=1.1, stromkreis='07 Keller'),
              dict(befehl='leitung_anlegen', art='kabel', stromkreis='07 Keller', punkte=[dict(ort='HK-O', links=1, hoehe=1.8), dict(ort='HK-O', links=1, hoehe=2.0), dict(ort='HK-S', links=2, hoehe=2.0), dict(ort='HK-S', links=2, hoehe=1.1)])); s.assertEqual(c, 200, r)
        a = s.ruf('GET', f'objekte/{o}/ansicht')[1]; s.assertEqual(len(a['stromkreise'][0]['bauteile']), 3); s.assertEqual(a['stromkreise'][0]['eigenschaften']['Sicherung'], 'B16')
        k = next(e for e in a['einbauten'] if e['klasse'] == 'IfcCableSegment'); s.assertGreater(k['eigenschaften']['Laenge'], 1.1)
        s.assertEqual(s.bef(o, 2, dict(befehl='kreis_anlegen', name='07 Keller'))[0], 409)
    def test_11_decke(s):
        o = s.objekt(); c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='leuchte', ort='WE-Decke', von_n=1.9, von_w=2.6)); s.assertEqual(c, 200, r)
        s.assertAlmostEqual(s.ruf('GET', f'objekte/{o}/ansicht')[1]['einbauten'][0]['lage'][2], -0.31, 2)
    def test_12_schluessel_doppelt(s):
        o = s.objekt(); g = dict(befehl='einbau_anlegen', typ='schalter', ort='WE-S', links=1, hoehe=1.05, schluessel='handy-1')
        s.assertEqual(s.bef(o, 1, g)[0], 200); s.assertEqual(s.bef(o, 2, g)[0], 409)
    def test_13_import_und_konflikt(s):
        o = s.objekt(); f = ifcopenshell.file.from_string(s.roh.decode()); w = next(x for x in f.by_type('IfcWall')); w.Description = 'extern geändert'; ext = f.to_string().encode()
        c, r = s.ruf('POST', f'objekte/{o}/import?basis=1&pruefen=1', ext); s.assertEqual((c, r['gespeichert'], [q['guid'] for q in r['aenderungen']['geaendert']], r['aenderungen']['geaendert'][0]['was']), (200, False, [w.GlobalId], ['text']))
        s.assertEqual(s.bef(o, 1, dict(befehl='einbau_anlegen', typ='schalter', ort='WE-S', links=1, hoehe=1))[0], 200)
        c, r = s.ruf('POST', f'objekte/{o}/import?basis=1', ext); s.assertEqual((c, r['konflikte'], len(r['inzwischen']['neu'])), (409, [], 1))
        o2 = s.objekt(); c, r = s.ruf('POST', f'objekte/{o2}/import?basis=1', ext); s.assertEqual((c, r['version'], r['gespeichert']), (200, 2, True))
        s.assertFalse(s.ruf('POST', f'objekte/{o2}/import?basis=2', s.ruf('GET', f'objekte/{o2}/ifc')[1])[1]['gespeichert'])
    def test_14_muell_und_pfade(s):
        o = s.objekt(); s.assertEqual(s.ruf('POST', f'objekte/{o}/import?basis=1', b'kein ifc')[0], 422); s.assertEqual(s.ruf('PUT', 'objekte/..%2f..%2fetc', s.roh)[0], 400)
        s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', b'{kaputt')[0], 400); s.assertEqual(s.ruf('GET', f'objekte/{o}/ifc?version=77')[0], 404); s.assertEqual(s.ruf('GET', 'objekte/gibtsnicht/ansicht')[0], 404)
        s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', dict(basis=1, befehle=['x']))[0], 400)
        s.assertEqual([x for x in os.listdir(os.path.join(s.d, "objekte", o)) if x.endswith('.tmp')], [])
    def test_15_gleichzeitig(s):
        o = s.objekt(); erg = []; g = dict(befehl='einbau_anlegen', typ='schalter', ort='WE-S', links=1, hoehe=1)
        th = [threading.Thread(target=lambda i=i: erg.append(s.bef(o, 1, dict(g, links=1 + i / 10))[0])) for i in range(4)]; [t.start() for t in th]; [t.join() for t in th]
        s.assertEqual(sorted(erg), [200, 409, 409, 409]); s.assertEqual(len(s.ruf('GET', f'objekte/{o}/verlauf')[1]), 2)

    def test_16_keine_wand(s):
        m = K.Modell(HAUS)
        for ort, l, h, gut in (('HK-S', 1.2, 1.1, False), ('VR-W', 1.0, 1.1, False), ('VR-W', 2.0, 1.1, True)):
            b = dict(typ='steckdose', ort=ort, links=l, hoehe=h)
            if gut: m.einbau_anlegen(b)
            else:
                with s.assertRaisesRegex(K.Fehler, 'keine Wand'): m.einbau_anlegen(b)
    def test_17_schutz_kreis_auto(s):
        o = s.objekt(); c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='verteiler', ort='HK-O', links=1, hoehe=1.5), dict(befehl='kreis_anlegen', name='K1'),
              dict(befehl='einbau_anlegen', typ='steckdose', ort='WE-O', links=1, hoehe=0.3), dict(befehl='einbau_anlegen', typ='schalter', ort='WE-S', links=1, hoehe=1.05)); s.assertEqual(c, 200, r); v, k, a, b = r['ergebnis']
        c, r = s.bef(o, 2, dict(befehl='schutz_anlegen', verteiler=v, art='FI', reihe=1, platz=1), dict(befehl='schutz_anlegen', verteiler=v, art='LS', reihe=1, platz=5, eigenschaften=dict(Kennlinie='B', Nennstrom_A=16))); s.assertEqual(c, 200, r); ls = r['ergebnis'][1]
        s.assertEqual(s.bef(o, 3, dict(befehl='schutz_anlegen', verteiler=v, art='LS', reihe=1, platz=4))[0], 409)
        c, r = s.bef(o, 3, dict(befehl='kreis_aendern', guid=k, schutz=ls, name='K1 Werkstatt'), dict(befehl='kreis_zuordnen', guid=a, kreis='K1 Werkstatt'), dict(befehl='leitung_auto', von=a, nach=b, stromkreis='K1 Werkstatt')); s.assertEqual(c, 200, r)
        w = s.ruf('GET', f'objekte/{o}/ansicht')[1]; q = w['stromkreise'][0]; s.assertEqual((q['schutz'], len(q['bauteile']), len(w['verteiler'][0]['geraete'])), (ls, 2, 2))
        l = next(e for e in w['einbauten'] if e['punkte']); s.assertGreater(len(l['punkte']), 3); s.assertEqual(l['eigenschaften']['Herkunft'], 'vermutet')
        t = s.ruf('GET', f'objekte/{o}/plan/stromkreise.csv')[1].decode('utf-8-sig'); s.assertIn('K1 Werkstatt;', t); s.assertIn('LS 1.5', t)
        s.assertEqual(s.bef(o, 4, dict(befehl='einbau_loeschen', guid=v))[0], 200); w = s.ruf('GET', f'objekte/{o}/ansicht')[1]; s.assertEqual((w['verteiler'], w['stromkreise'][0]['schutz']), ([], None))
        s.assertEqual(s.bef(o, 5, dict(befehl='kreis_loeschen', guid=k))[0], 200)
    def test_18_oeffnung_verschieben(s):
        o = s.objekt(); a = s.ruf('GET', f'objekte/{o}/ansicht')[1]; t = next(x for x in a['oeffnungen'] if x['name'] == 'T06')
        c, r = s.bef(o, 1, dict(befehl='oeffnung_verschieben', guid=t['guid'], um=0.1, richtung='N')); s.assertEqual(c, 400)
        c, r = s.bef(o, 1, dict(befehl='oeffnung_verschieben', guid=t['guid'], um=0.1, richtung='W')); s.assertEqual(c, 200, r)
        n = next(x for x in s.ruf('GET', f'objekte/{o}/ansicht')[1]['oeffnungen'] if x['name'] == 'T06'); s.assertAlmostEqual(n['min'][0] - t['min'][0], 0.1, 3); s.assertAlmostEqual(n['anschlag'][0] - t['anschlag'][0], 0.1, 3); s.assertAlmostEqual(n['loch'][0][0] - t['loch'][0][0], 0.1, 3)
        s.assertEqual(s.bef(o, 2, dict(befehl='oeffnung_verschieben', guid=t['guid'], um=3, richtung='W'))[0], 400)
        c, r = s.ruf('POST', f'objekte/{o}/wiederherstellen', dict(basis=2, version=1)); s.assertEqual((c, r['version']), (200, 3)); s.assertEqual(s.ruf('GET', f'objekte/{o}/aenderungen?von=1&bis=3')[1], dict(neu=[], geaendert=[], geloescht=[]))
    def test_19_vorschau(s):
        o = s.objekt(); t = 'HK-N · Steckdose · 1,20 von links · Höhe 1,10\n# Kommentar\n\nQuatsch\nHK-S · Schalter · 1,20 von links · Höhe 1,05\nVR-Decke · Leuchte · 1,50 von Nord · 1,20 von West'
        c, r = s.ruf('POST', f'objekte/{o}/befehle', dict(basis=1, text=t, pruefen=True)); s.assertEqual((c, [x['ok'] for x in r['vorschau']], r['gespeichert']), (200, [True, False, False, True], False)); s.assertIn('Ort, Objekt', r['vorschau'][1]['fehler'])
        s.assertEqual(s.ruf('GET', f'objekte/{o}/verlauf')[1][-1]['version'], 1)
    def test_20_plaene(s):
        o = s.objekt(); import xml.etree.ElementTree as E
        for p in ['grundriss?geschoss=' + g for g in ('KG', 'EG', 'OG', 'DG', 'SP')] + ['schnitt?achse=x&pos=2.4&blick=W', 'schnitt?achse=y&pos=5&blick=S', 'wand?code=WO-S']:
            c, r = s.ruf('GET', f'objekte/{o}/plan/{p}'); s.assertEqual(c, 200, p); E.fromstring(r)
        s.assertIn('T08', s.ruf('GET', f'objekte/{o}/plan/wand?code=WO-S')[1].decode())
        for p, z in (('grundriss?geschoss=XX', 400), ('schnitt?achse=z', 400), ('schnitt?achse=x&pos=99', 400), ('wand?code=<b>', 400), ('unsinn', 404)): s.assertEqual(s.ruf('GET', f'objekte/{o}/plan/{p}')[0], z, p)
        c, r = s.ruf('GET', f'objekte/{o}/plan/raumbuch.json'); s.assertEqual(len(r), 21); wo = next(x for x in r if x['Raum'] == 'WO'); s.assertAlmostEqual(wo['Fläche m²'], 30.68, 1); s.assertEqual(sorted((wo['Türen'] + ', ' + wo['Fenster']).split(', ')), ['F05', 'T06', 'T08'])
    def test_21_sonderzeichen(s):
        o = s.objekt(); c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='steckdose', ort='HK-S', links=2, hoehe=1, name='<script>alert(1)</script>'), dict(befehl='einbau_anlegen', typ='steckdose', ort='HK-S', links=1.9, hoehe=1.5, name='=1+1')); s.assertEqual(c, 200)
        for p in ('grundriss?geschoss=KG', 'wand?code=HK-S'): s.assertNotIn(b'<script', s.ruf('GET', f'objekte/{o}/plan/{p}')[1])
        s.assertIn("'=1+1", s.ruf('GET', f'objekte/{o}/plan/einbauten.csv')[1].decode())
    def test_22_ansichten(s):
        o = s.objekt(); s.assertEqual(s.ruf('GET', f'objekte/{o}/ansichten')[1], []); s.assertEqual(s.ruf('PUT', f'objekte/{o}/ansichten', [dict(name='A')])[0], 200); s.assertEqual(s.ruf('GET', f'objekte/{o}/ansichten')[1], [dict(name='A')])
        s.assertEqual(s.ruf('PUT', f'objekte/{o}/ansichten', b'5')[0], 400)

    def test_24_zwei_geraete(s):
        o = s.objekt(); dose = lambda ort, u: dict(befehl='einbau_anlegen', typ='steckdose', ort=ort, links=u, hoehe=.3); s.assertEqual(s.bef(o, 1, dose('HK-S', 1))[0], 200); s.assertEqual(s.ruf('GET', f'objekte/{o}/stand')[1]['version'], 2)
        s.assertEqual(s.bef(o, 1, dose('AZ-O', 1))[0], 409); c, r = s.ruf('POST', f'objekte/{o}/befehle', dict(basis=1, befehle=[dose('AZ-O', 1)], mischen=True)); s.assertEqual((c, r['version'], r['gemischt']), (200, 3, ['Test'])); T = next(x for x in json.loads(s.a.ansicht(o))['oeffnungen'] if x['name'] == 'T06')['guid']
        s.assertEqual(s.bef(o, 3, dict(befehl='oeffnung_verschieben', guid=T, um=0.05, richtung='O'))[0], 200); s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', dict(basis=3, befehle=[dict(befehl='oeffnung_verschieben', guid=T, um=0.02, richtung='O')], mischen=True))[0], 409)
        s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', dict(basis=3, befehle=[dose('HK-O', 1)], mischen=True))[0], 200); s.assertEqual(len([e for e in s.a.modell(o).f.by_type('IfcOutlet')]), 3)
    def test_27_teil_ohne_form(s):
        o = s.objekt(); f = ifcopenshell.file.from_string(s.a.datei(o, 1).decode()); r = f.by_type('IfcRailing')[0].Representation.Representations[0]; k = f.createIfcCsgSolid(f.createIfcBooleanResult('INTERSECTION', *[f.createIfcBlock(f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((float(x), 0., 0.))), .1, .1, .1) for x in (0, 5)])); r.Items = [k]
        c, x = s.ruf('POST', f'objekte/{o}/import?basis=1', f.to_string().encode()); s.assertEqual(c, 200, x); s.assertEqual(s.ruf('GET', f'objekte/{o}/ansicht')[0], 200)
    def test_28_groesse_und_durchfuehrung(s):
        o = s.objekt(); c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='durchfuehrung', ort='HK-N', links=.4, hoehe=1.5, durchmesser=.15), dict(befehl='einbau_anlegen', typ='verteiler', ort='HK-S', links=.5, hoehe=1.5, breite=.6, hoch=.9)); s.assertEqual(c, 200, r); d, v = r['ergebnis']
        m = lambda g: s.a.modell(o).bauteil(g)['masse']; s.assertAlmostEqual(m(d)['X'], .15, 2); s.assertGreater(m(d)['Y'], .28); s.assertAlmostEqual(m(v)['X'], .6, 3); s.assertAlmostEqual(m(v)['Hoehe'], .9, 3); s.assertEqual(s.a.modell(o).pruefen(), [])
        s.assertEqual(s.bef(o, 2, dict(befehl='einbau_mass', guid=v, breite=.5, tiefe=.2), dict(befehl='einbau_mass', guid=d, breite=.2, hoch=.1))[0], 200); s.assertAlmostEqual(m(v)['X'], .5, 3); s.assertAlmostEqual(m(v)['Hoehe'], .9, 3); s.assertAlmostEqual(m(d)['Hoehe'], .1, 3)
    def test_29_sicherung(s):
        o = s.objekt(); bild = b'\xff\xd8\xff' + b'x' * 50; n = s.ruf('POST', f'objekte/{o}/fotos', bild)[1]['datei']; s.ruf('PUT', f'objekte/{o}/ansichten', [dict(name='A')]); c, z = s.ruf('GET', f'objekte/{o}/sicherung'); s.assertEqual((c, z[:2]), (200, b'PK'))
        q = o + 'b'; s.assertEqual(s.ruf('PUT', f'objekte/{q}', z)[0], 201); s.assertEqual(s.ruf('GET', f'objekte/{q}/fotos/{n}')[1], bild); s.assertEqual(s.ruf('GET', f'objekte/{q}/ansichten')[1], [dict(name='A')]); s.assertEqual(len(json.loads(s.a.ansicht(q))['raeume']), 21); s.assertEqual(s.ruf('PUT', f'objekte/{q}c', b'PK\x03\x04kaputt')[0], 422)
    def test_30_untere_zone(s):
        o = s.objekt(); dose = lambda ort, u, h=.3: dict(befehl='einbau_anlegen', typ='steckdose', ort=ort, links=u, hoehe=h); c, r = s.bef(o, 1, dose('AZ-W', .6), dose('AZ-W', 1.8), dose('AZ-S', 2.0), dose('AZ-O', .5), dose('AZ-O', 3.1)); s.assertEqual(c, 200, r); a, b, k, d, e = r['ergebnis']
        c, r = s.bef(o, 2, *[dict(befehl='verbinden', von=x, nach=y) for x, y in ((a, b), (b, k), (d, e))]); s.assertEqual(c, 200, r); l = [next(q for q in json.loads(s.a.ansicht(o))['einbauten'] if q['guid'] == g) for g in r['ergebnis']]
        s.assertAlmostEqual(l[0]['eigenschaften']['Laenge'], 1.2, 2); s.assertTrue(all(abs(q[2] - .3) < .01 for q in l[1]['punkte'])); s.assertEqual(s.a.modell(o).pruefen(), [])
        T = next(x for x in json.loads(s.a.ansicht(o))['oeffnungen'] if x['name'] == 'T04')['loch']; s.assertFalse(any(T[0][1] < p[1] < T[1][1] and p[2] < 1.9 and abs(p[0] - T[1][0]) < .3 for p in l[2]['punkte']))
    def test_31_aufnahme_und_treppe(s):
        o = s.objekt(); s.assertEqual(s.bef(o, 1, dict(befehl='aufnahme_setzen', ort='HK-W'))[0], 200); x = json.loads(s.a.ansicht(o)); s.assertEqual(next(r['fertig'] for r in x['raeume'] if r['code'] == 'HK'), ['HK-W'])
        s.assertEqual(s.ruf('POST', f'objekte/{o}/befehle', dict(basis=1, befehle=[dict(befehl='einbau_anlegen', typ='steckdose', ort='HK-S', links=1, hoehe=.3)], mischen=True))[0], 200); s.assertEqual(s.bef(o, 3, dict(befehl='aufnahme_setzen', ort='HK-W', fertig=False))[0], 200); s.assertEqual(next(r['fertig'] for r in json.loads(s.a.ansicht(o))['raeume'] if r['code'] == 'HK'), [])
        t = next(t for t in x['treppen'] if t['name'] == 'Treppe EG-OG'); st = [dict(nr=i + 1, punkte=[[.4, 3 + i * .2], [1.3, 3 + i * .2], [1.3, 3.2 + i * .2], [.4, 3.2 + i * .2]]) for i in range(14)]; c, r = s.bef(o, 4, dict(befehl='treppe_aendern', guid=t['guid'], stufen=st, steigungen=15, form='STRAIGHT_RUN_STAIR', mass=dict(form='gerade', breite=.9, tiefe=2.8))); s.assertEqual(c, 200, r)
        n = next(q for q in json.loads(s.a.ansicht(o))['treppen'] if q['guid'] == t['guid']); s.assertEqual((len(n['stufen']), n['mass']['form']), (14, 'gerade')); s.assertAlmostEqual(max(q['z'] for q in n['stufen']), 14 * 2.77 / 15, 2)
    def test_25_alte_versionen_gepackt(s):
        o = s.objekt(); v1 = s.a.datei(o, 1); g = s.a._o(o); s.assertEqual(s.bef(o, 1, dict(befehl='raum_aendern', code='WE', name='A'))[0], 200); s.a._packen(g, 2, 1); s.assertFalse(os.path.isfile(s.a.pfad(o, 1))); s.assertEqual(s.a.datei(o, 1), v1); s.assertLess(os.path.getsize(s.a.pfad(o, 1) + '.gz'), len(v1) / 4)
        s.assertEqual(s.ruf('POST', f'objekte/{o}/wiederherstellen', dict(basis=2, version=1))[0], 200); s.assertEqual(next(r['name'] for r in json.loads(s.a.ansicht(o))['raeume'] if r['code'] == 'WE'), 'Werkstatt')
    def test_23_weiterverwendetes_modell(s):
        o = s.objekt(); s.ruf('GET', f'objekte/{o}/ansicht'); a = s.ruf('GET', f'objekte/{o}/ansicht')[1]; t = next(x for x in a['oeffnungen'] if x['name'] == 'T06')['guid']
        c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='steckdose', ort='WE-O', links=1, hoehe=1), dict(befehl='raum_aendern', code='WE', name='Labor')); s.assertEqual(c, 200); s.assertEqual(s.bef(o, 2, dict(befehl='einbau_verschieben', guid=r['ergebnis'][0], links=2))[0], 200)
        s.assertEqual(s.bef(o, 3, dict(befehl='oeffnung_verschieben', guid=t, um=0.05, richtung='O'))[0], 200)
        jetzt = json.loads(s.a.ansicht(o)); neu = json.loads(json.dumps(K.Modell(s.a.pfad(o, 4)).ansicht())); jetzt.pop('objekt'); jetzt.pop('version'); s.maxDiff = 2000
        for k in neu: s.assertEqual(jetzt[k], neu[k], k)

    def test_26_bauteil_nachbessern(s):
        o = s.objekt(); an = json.loads(s.a.ansicht(o))['annahmen']; b = next(x for x in an if x['name'] == 'Balkonbrüstung')['guid']; v = lambda n: s.a.modell(o, n).bauteil(b)['masse']
        c, r = s.bef(o, 1, dict(befehl='annahme_klaeren', guid=b, ergebnis='gemessen 12 cm'), dict(befehl='bauteil_mass', guid=b, achse='y', mass=.12, fest='max'), dict(befehl='bauteil_schieben', guid=b, dz=.05)); s.assertEqual(c, 200, r)
        s.assertAlmostEqual(v(2)['Y'], .12, 4); s.assertAlmostEqual(v(2)['X'], v(1)['X'], 4); s.assertAlmostEqual(v(2)['Unterkante'], v(1)['Unterkante'] + .05, 4); s.assertEqual(len(json.loads(s.a.ansicht(o))['annahmen']), len(an) - 1); s.assertIn('gemessen 12 cm', s.a.modell(o).bauteil(b)['eigenschaften']['Haus415']['Bestaetigt'])
        t = s.a.modell(o).f.by_type('IfcStair')[0].GlobalId; w = s.a.modell(o).f.by_type('IfcWall')[0].GlobalId; s.assertEqual(s.bef(o, 2, dict(befehl='bauteil_mass', guid=t, achse='x', mass=1))[0], 400); s.assertEqual(s.bef(o, 2, dict(befehl='bauteil_mass', guid=w, achse='x', mass=1))[0], 400)
        s.assertEqual(s.bef(o, 2, dict(befehl='bauteil_loeschen', guid=t))[0], 200); s.assertEqual(len(s.a.modell(o).f.by_type('IfcStair')), 2)


class Umbau(unittest.TestCase):
    """Waende, Tueren und Fenster aendern. Geprueft wird nach jedem Schritt das ganze Modell."""
    def setUp(s): s.m = K.Modell(HAUS); s.fl = s.flaechen()
    def flaechen(s): return {c: round(r['poly'].area, 2) for c, r in s.m.raeume.items()}
    def w(s, n): return next(x.GlobalId for x in s.m.f.by_type('IfcWall') if x.Name == n)
    def o(s, n): return next(x.GlobalId for x in s.m.f.by_type('IfcDoor') + s.m.f.by_type('IfcWindow') if x.Name == n)
    def tu(s, b, **k):
        g = s.m.befehl(dict(befehl=b, **k)); s.assertEqual(s.m.pruefen(), []); guids = [x.GlobalId for x in s.m.f.by_type('IfcRoot')]; s.assertEqual(len(guids), len(set(guids)))
        for e in s.m.f.by_type('IfcWall') + s.m.f.by_type('IfcSpace') + s.m.f.by_type('IfcDoor') + s.m.f.by_type('IfcWindow'):      # jeder Koerper geschlossen, keine leeren
            v, f = s.m.netz(e); s.assertGreater(len(f), 7, e.Name); k = {}
            for t in f:
                for i in range(3): q = (tuple(v[t[i]].round(4)), tuple(v[t[(i + 1) % 3]].round(4))); k[q] = k.get(q, 0) + 1
            s.assertTrue(all(k.get((y, x), 0) == n for (x, y), n in k.items()), f'{e.Name} ist offen')
        for st in s.m.f.by_type('IfcBuildingStorey'):                          # Raeume ueberschneiden sich nicht
            r = s.m._stockraeume(st)
            for i, a in enumerate(r):
                for b in r[i + 1:]: s.assertLess(a['poly'].intersection(b['poly']).area, 0.01)
        neu = K.Modell(daten=s.m.f.to_string()); s.assertEqual({c: round(r['poly'].area, 2) for c, r in neu.raeume.items()}, s.flaechen()); return g
    def anders(s): n = s.flaechen(); return {c: (s.fl.get(c), n.get(c)) for c in {*s.fl, *n} if s.fl.get(c) != n.get(c)}
    def nein(s, text, b, **k):
        with s.assertRaisesRegex(K.Fehler, text): s.m.befehl(dict(befehl=b, **k))
    def test_1_verschieben(s):
        t = next(x for x in s.m.sicht()['oeffnungen'] if x['name'] == 'T02'); s.tu('wand_verschieben', guid=s.w('Innenwand KG-02'), um=0.25, richtung='N'); d = s.anders(); s.assertEqual(set(d), {'WK', 'HK'}); s.assertAlmostEqual(d['WK'][1] - d['WK'][0], d['HK'][0] - d['HK'][1], 1)
        n = next(x for x in s.m.sicht()['oeffnungen'] if x['name'] == 'T02'); s.assertAlmostEqual(n['min'][1] - t['min'][1], -0.25, 3); s.assertAlmostEqual(n['loch'][0][1] - t['loch'][0][1], -0.25, 3); s.assertAlmostEqual(n['anschlag'][1] - t['anschlag'][1], -0.25, 3)
    def test_2_schraege(s):
        s.tu('wand_verschieben', guid=s.w('Ausbau 2008 DG-06'), um=0.2, richtung='S'); s.assertEqual(set(s.anders()), {'TD', 'FD', 'GZ'}); r = s.m.raeume['GZ']; v, _ = s.m.netz(r['ifc']); s.assertAlmostEqual(v[:, 2].max() - r['z0'], 2.6, 2)
    def test_3_nein(s):
        s.nein('Außenwand', 'wand_verschieben', guid=s.w('Fassade Süd (Garten)'), um=0.2, richtung='S'); s.nein('Außenwand', 'wand_loeschen', guid=s.w('Haustrennwand links (zu Haus 414)')); s.nein('quer', 'wand_verschieben', guid=s.w('Innenwand KG-02'), um=0.2, richtung='O')
        s.nein('Schornstein', 'wand_verschieben', guid=s.w('Innenwand KG-05'), um=0.3, richtung='W'); s.nein('Treppe', 'wand_verschieben', guid=s.w('Innenwand EG-06'), um=0.6, richtung='O'); s.nein('geteilt', 'wand_verschieben', guid=s.w('Innenwand KG-02'), um=2.2, richtung='S'); s.nein('nicht frei', 'wand_ende', guid=s.w('Innenwand KG-02'), seite='W', um=-0.2)
        s.nein('Außenkante', 'wand_dicke', guid=s.w('Fassade Süd (Garten)'), dicke=0.45, seite='S'); s.nein('keine Wand', 'wand_loeschen', guid=s.o('T06')); s.assertEqual(s.anders(), {})
    def test_4_dicke_ende_hoehe(s):
        g = s.w('Innenwand KG-02'); s.tu('wand_dicke', guid=g, dicke=0.115, seite='S'); w = next(x for x in s.m.sicht()['waende'] if x['guid'] == g); s.assertAlmostEqual(w['dicke'], 0.115, 3); t = next(x for x in s.m.sicht()['oeffnungen'] if x['name'] == 'T02'); s.assertAlmostEqual(t['loch'][1][1] - t['loch'][0][1], 0.121, 2)
        s.tu('wand_ende', guid=s.w('Innenwand KG-04'), seite='W', um=0.3); s.assertAlmostEqual(s.anders()['VR'][1] - s.anders()['VR'][0], -0.07, 1); s.tu('wand_hoehe', guid=s.w('Brüstung am Treppenantritt'), hoehe=0.9)
    def test_5_loeschen(s):
        s.tu('wand_loeschen', guid=s.w('Innenwand KG-02')); d = s.anders(); s.assertIsNone(d['WK'][1]); s.assertGreater(d['HK'][1], 12.3); s.assertFalse([x for x in s.m.f.by_type('IfcDoor') if x.Name == 'T02']); s.assertEqual(len(s.m.raeume), 20)
    def test_6_anlegen(s):
        g = s.tu('wand_anlegen', geschoss='DG', von=[4.6, 0.3], nach=[4.6, 3.75], dicke=0.1, raumname='Kammer'); s.assertIn('KA', s.m.raeume); d = s.anders(); s.assertAlmostEqual(d['GZ'][0], d['GZ'][1] + d['KA'][1] + 0.36, 1); s.assertAlmostEqual(next(x for x in s.m.sicht()['waende'] if x['guid'] == g)['laenge'], 3.61, 1)
        t = s.tu('oeffnung_anlegen', art='tuer', ort='KA-O', links=2.6, breite=0.7, hoehe=1.98, band='rechts', oeffnet='hinaus'); q = next(x for x in s.m.sicht()['oeffnungen'] if x['guid'] == t); s.assertEqual(q['name'], 'T15'); s.assertLess(q['offen'][0], q['anschlag'][0])
        s.nein('Außenwand|Einbauten', 'wand_loeschen', guid=s.w('Kniestock Süd'))
        s.tu('wand_loeschen', guid=g); s.assertNotIn('KA', s.m.raeume); s.assertAlmostEqual(s.flaechen()['GZ'], s.fl['GZ'], 1)
    def test_7_einbauten_wandern(s):
        a = s.tu('einbau_anlegen', typ='steckdose', ort='WK-O2', links=1.4, hoehe=1.0); b = s.tu('einbau_anlegen', typ='schalter', ort='WK-S', links=0.5, hoehe=1.0); vor = {q['guid']: q for q in s.m.ansicht(False)['einbauten']}
        s.tu('wand_verschieben', guid=s.w('Innenwand KG-06'), um=0.1, richtung='W'); n = {q['guid']: q for q in s.m.ansicht(False)['einbauten']}; s.assertAlmostEqual(n[a]['lage'][0] - vor[a]['lage'][0], 0.1, 3); s.assertEqual(n[b]['lage'], vor[b]['lage'])
        for q in n.values(): r, w, M = s.m.punkt(q['eigenschaften']['Ort'], q['eigenschaften']['Abstand_links'], q['eigenschaften']['Hoehe']); s.assertLess(math.dist(M[:3, 3], q['lage']), 0.02)
        s.nein('sitzen noch Einbauten', 'wand_loeschen', guid=s.w('Innenwand KG-06'))
    def test_8_oeffnungen(s):
        d = s.tu('oeffnung_anlegen', art='tuer', ort='HK-O', links=1.5, breite=0.8, hoehe=1.98); s.tu('oeffnung_aendern', guid=d, breite=0.9); q = next(x for x in s.m.sicht()['oeffnungen'] if x['guid'] == d); s.assertAlmostEqual(q['loch'][1][1] - q['loch'][0][1], 0.9, 3); s.assertAlmostEqual(math.dist(q['anschlag'], q['offen']), 0.9, 3)
        s.nein('sitzt schon', 'oeffnung_anlegen', art='durchgang', ort='VR-W', links=3.6, breite=0.9, hoehe=2); s.nein('höher als', 'oeffnung_anlegen', art='tuer', ort='HK-O', links=0.2, breite=0.8, hoehe=2.3); s.nein('nur', 'oeffnung_anlegen', art='tuer', ort='HK-O', links=3, breite=0.8, hoehe=2)
        g = s.tu('oeffnung_anlegen', art='durchgang', ort='HK-O', links=0.2, breite=0.9, hoehe=2); s.assertEqual(next(x for x in s.m.sicht()['oeffnungen'] if x['guid'] == g)['art'], 'durchgang'); s.tu('oeffnung_loeschen', guid=g); s.tu('oeffnung_loeschen', guid=d)
        s.tu('oeffnung_aendern', guid=s.o('F03'), breite=1.2, hoehe=1.5, bruestung=0.6, ort='AZ-N', links=0.5); q = next(x for x in s.m.sicht()['oeffnungen'] if x['name'] == 'F03'); s.assertAlmostEqual(q['loch'][0][2], 0.6, 3); s.tu('oeffnung_loeschen', guid=s.o('T06')); s.assertEqual(s.anders(), {})
        s.tu('einbau_anlegen', typ='steckdose', ort='HK-O', links=1.8, hoehe=1); s.nein('Dort sitzt', 'oeffnung_anlegen', art='tuer', ort='HK-O', links=1.5, breite=0.8, hoehe=1.98)


class FakeApi:
    def __init__(s): s.n = 0
    def anmelden(s, n, p):
        s.n += 1
        return dict(id=n, name='Nutzer ' + n) if (n == 'u1' and p == 'geheim') or (n == 'u2' and p == 'x') or n == 'offen' else None
    def objekte(s, n): return {'u1': {'obj-1': 'Haus'}, 'u2': {'obj-2': 'B'}}.get(n, {})

class Sitzung(unittest.TestCase):
    def setUp(s):
        s.d = tempfile.mkdtemp(); s.zeit = [1000.0]; s.api = FakeApi(); s.an = Anmeldung(s.api, os.path.join(s.d, 's.json'), lambda: s.zeit[0]); s.srv = ThreadingHTTPServer(('127.0.0.1', 0), mache_dienst(K.Ablage(s.d + '/o'), None, s.an)); threading.Thread(target=s.srv.serve_forever, daemon=True).start()
        with open(HAUS, 'rb') as h: s.roh = h.read()
    def tearDown(s): s.srv.shutdown(); s.srv.server_close(); shutil.rmtree(s.d)
    def ruf(s, m, p, d=None, k=None, x=True, **kopf):
        h = {'X-Strom': '1'} if x else {}
        if k: h['Cookie'] = 'strom_ifc=' + k
        h.update({a.replace('_', '-'): b for a, b in kopf.items()}); r = urllib.request.Request(f'http://127.0.0.1:{s.srv.server_address[1]}/{p}', data=d if isinstance(d, bytes) or d is None else json.dumps(d).encode(), method=m, headers=h)
        try:
            with urllib.request.urlopen(r) as y: return y.status, y.headers, y.read()
        except urllib.error.HTTPError as e: return e.code, e.headers, e.read()
    def an_(s, n='u1', p='geheim', **kopf):
        c, h, b = s.ruf('POST', 'anmelden', dict(nutzer=n, passwort=p), X_Forwarded_Prefix='/strom-test/ifc-api/', **kopf); return c, (h.get('Set-Cookie') or '')
    def test_1_ablauf(s):
        s.assertEqual(s.ruf('GET', 'ich')[0], 401); s.assertEqual(s.an_(p='falsch')[0], 401); s.assertEqual(s.an_(p='')[0], 401);
        c, k = s.an_(); s.assertEqual(c, 200); s.assertIn('HttpOnly', k); s.assertIn('SameSite=Strict', k); s.assertIn('Path=/strom-test/ifc-api/', k); t = k.split('=', 1)[1].split(';')[0]
        s.assertNotIn(t, K.json.dumps(s.an._s)); s.assertEqual(os.stat(s.d + '/s.json').st_mode & 0o77, 0)
        s.assertEqual(s.ruf('GET', 'ich', k=t)[0], 200); s.assertEqual(s.ruf('PUT', 'objekte/obj-1', s.roh, k=t, x=False)[0], 403); s.assertEqual(s.ruf('PUT', 'objekte/obj-1', s.roh, k=t)[0], 201); s.assertEqual(s.ruf('PUT', 'objekte/obj-2', s.roh, k=t)[0], 404)
        t2 = s.an_('u2', 'x')[1].split('=', 1)[1].split(';')[0]; s.assertEqual(s.ruf('GET', 'objekte/obj-1/ifc', k=t2)[0], 404); s.assertEqual(json.loads(s.ruf('GET', 'objekte', k=t2)[2]), [])
        s.assertEqual(json.loads(s.ruf('GET', 'objekte/obj-1/verlauf', k=t)[2])[0]['wer'], 'Nutzer u1'); s.assertEqual(s.ruf('GET', 'ich', Authorization='Bearer x')[0], 401)
        neu = Anmeldung(s.api, s.d + '/s.json', lambda: s.zeit[0]); s.assertEqual(neu.wer(t)['id'], 'u1')
        s.assertEqual(s.ruf('POST', 'abmelden', {}, k=t)[0], 200); s.assertEqual(s.ruf('GET', 'ich', k=t)[0], 401); s.zeit[0] += 15 * 86400; s.assertEqual(s.ruf('GET', 'ich', k=t2)[0], 401)
    def test_3_ohne_passwort(s):
        s.assertEqual(s.an_('offen', '', X_Real_IP='93.184.216.34')[0], 403); s.assertEqual(s.an_('offen', '', X_Real_IP='127.0.0.1', X_Forwarded_For='93.184.216.34')[0], 403)
        c, k = s.an_('offen', '', X_Real_IP='192.168.1.50'); s.assertEqual(c, 200); t = k.split('=', 1)[1].split(';')[0]
        s.assertEqual(s.ruf('GET', 'ich', k=t, X_Real_IP='192.168.1.50')[0], 200); s.assertEqual(s.ruf('GET', 'ich', k=t, X_Real_IP='93.184.216.34')[0], 403)
        for _ in range(8): s.assertEqual(s.an_('u1', '')[0], 401)          # leeres Passwort ist nur eine Frage, kein Fehlversuch
        s.assertEqual(s.an_()[0], 200)
    def test_4_heimnetz(s):
        for a, g in (('192.168.1.5', 1), ('10.0.0.1', 1), ('::1', 1), ('fe80::1%eth0', 1), ('fd00::5', 1), ('::ffff:192.168.1.5', 1), ('93.184.216.34', 0), ('2003:e1:2:3::9', 0), ('::ffff:93.184.216.34', 0), ('', 0), ('quatsch', 0)): s.assertEqual(im_heimnetz(a), bool(g), a)
        s.assertTrue(im_heimnetz('2003:e1:2:3::9', '2003:e1:2:3:aaaa::1')); s.assertFalse(im_heimnetz('2003:e1:2:4::9', '2003:e1:2:3:aaaa::1')); s.assertFalse(im_heimnetz('192.168.1.5', '', ['93.184.216.34']))
    def test_2_bremse(s):
        for _ in range(6): s.assertEqual(s.an_(p='nein')[0], 401)
        s.assertEqual(s.an_()[0], 429); s.zeit[0] += 301; s.assertEqual(s.an_()[0], 200)

class Zeichnen(Basis):
    """Stand 184: leeres Modell, Zeichnen, Objekte, Verbindungen, Punkte, Fotos, fremde Dateien"""
    def neu(s, *l):
        n = 'n' + os.urandom(4).hex(); c, r = s.ruf('POST', f'objekte/{n}/neu', dict(name='Neubau')); s.assertEqual((c, r['version']), (201, 1)); s.v = 1
        for q in l: s.tu(n, q)
        return n
    def tu(s, o, *l, code=200):
        c, r = s.bef(o, s.v, *l); s.assertEqual(c, code, r)
        if c == 200: s.v = r['version']; return r['ergebnis'][0]
        return r
    def sicht(s, o): return s.ruf('GET', f'objekte/{o}/ansicht')[1]
    R1 = dict(befehl='raum_anlegen', geschoss='EG', punkte=[[0, 0], [4, 0], [4, 3], [0, 3]], name='Küche')
    R2 = dict(befehl='raum_anlegen', geschoss='EG', punkte=[[4.115, 0], [7, 0], [7, 3], [4.115, 3]], name='Bad')
    def raum(s, a, name): return next(r for r in a['raeume'] if r['name'] == name)
    def test_01_raeume(s):
        o = s.neu(s.R1, s.R2); a = s.sicht(o); s.assertEqual([r['flaeche'] for r in a['raeume']], [12.0, 8.65]); s.assertEqual(len(a['waende']), 7); s.assertTrue(all(abs(w['dicke'] - .115) < 1e-3 for w in a['waende'])); s.assertEqual(a['nord'], [0, 1])
        s.assertEqual({w['code'] for w in s.raum(a, 'Küche')['waende']}, {'KÜ-N', 'KÜ-O', 'KÜ-S', 'KÜ-W'}); s.assertEqual(sum(k['kat'] == 'decken' for k in a['koerper']), 1)
        s.assertIn('schon der Raum', s.tu(o, dict(s.R1, punkte=[[1, 1], [6, 1], [6, 2], [1, 2]]), code=400)['fehler'])
        s.assertIn('kreuzen', s.tu(o, dict(s.R1, punkte=[[10, 0], [12, 2], [12, 0], [10, 2]]), code=400)['fehler'])
        s.assertIn('mindestens', s.tu(o, dict(s.R1, punkte=[[10, 0]]), code=400)['fehler']); s.assertEqual(s.sicht(o)['version'], 3)
    def test_02_kante_und_verschieben(s):
        o = s.neu(s.R1, s.R2); s.tu(o, dict(befehl='oeffnung_anlegen', art='tuer', ort='KÜ-O', links=.5, breite=.885, hoehe=2.01)); a = s.sicht(o); r = s.raum(a, 'Küche'); u = r['umriss']; k = next(i for i, p in enumerate(u) if p[1] == u[(i + 1) % 4][1] == 3)
        s.tu(o, dict(befehl='raumkante_verschieben', code='KÜ', kante=k, um=.5)); a = s.sicht(o); s.assertEqual(s.raum(a, 'Küche')['flaeche'], 14.0); s.assertEqual(len(a['oeffnungen']), 1); s.assertEqual(s.raum(a, 'Küche')['waende'][1]['oeffnungen'][0]['guid'], a['oeffnungen'][0]['guid'])
        s.tu(o, dict(befehl='verschieben', guids=[s.raum(a, 'Bad')['guid']], dx=2, dy=0)); b = s.sicht(o); s.assertEqual(s.raum(b, 'Bad')['umriss'][0][0], s.raum(a, 'Bad')['umriss'][0][0] + 2); s.assertGreater(len(b['waende']), len(a['waende']))
        s.assertIn('schon', s.tu(o, dict(befehl='verschieben', guids=[s.raum(a, 'Bad')['guid']], dx=-3, dy=0), code=400)['fehler'])
    def test_03_schraege_wand_und_teilen(s):
        o = s.neu(s.R1, dict(befehl='raum_anlegen', geschoss='EG', punkte=[[0, -.115], [3, -.115], [4, -2], [0, -2]], name='Schräg')); a = s.sicht(o); s.assertIn('SC-NO', {w['code'] for w in s.raum(a, 'Schräg')['waende']})
        s.tu(o, dict(befehl='einbau_anlegen', typ='steckdose', ort='SC-NO', links=1, hoehe=.3)); s.tu(o, dict(befehl='wand_anlegen', geschoss='EG', von=[0, 1.8], nach=[4, 1.0], dicke=.1)); a = s.sicht(o); s.assertEqual(len(a['raeume']), 3); s.assertAlmostEqual(sum(r['flaeche'] for r in a['raeume'] if r['name'] != 'Schräg'), 12 - .408, delta=.02)
    def test_04_geschosse(s):
        o = s.neu(s.R1, s.R2, dict(befehl='geschoss_anlegen', name='Obergeschoss', hoehe=2.4, boden=.25)); s.tu(o, dict(befehl='geschoss_kopieren', von='EG', nach='OG', was='aussenwand')); s.tu(o, dict(befehl='raeume_erkennen', geschoss='OG')); a = s.sicht(o); og = [r for r in a['raeume'] if r['geschoss'] == 'Obergeschoss']; s.assertEqual([r['flaeche'] for r in og], [21.0]); s.assertEqual([g['okff'] for g in a['geschosse']], [0, 2.75])
        s.tu(o, dict(befehl='geschoss_aendern', guid='EG', hoehe=2.6)); a = s.sicht(o); s.assertEqual([g['okff'] for g in a['geschosse']], [0, 2.85]); s.assertEqual(next(r['z0'] for r in a['raeume'] if r['geschoss'] == 'Obergeschoss'), 2.85); s.assertTrue(all(abs(w['hoehe'] - 2.6) < 1e-3 for w in a['waende'] if w['geschoss'] == 'Erdgeschoss'))
        s.tu(o, dict(befehl='nullhoehe', guid='OG')); s.assertEqual([g['okff'] for g in s.sicht(o)['geschosse']], [-2.85, 0]); s.assertEqual(s.tu(o, dict(befehl='geschoss_loeschen', guid='OG'), code=400)['anzahl'] > 3, True); s.tu(o, dict(befehl='geschoss_loeschen', guid='OG', inhalt=True)); s.assertEqual(len(s.sicht(o)['geschosse']), 1)
    def test_05_treppe_und_dach(s):
        o = s.neu(s.R1, s.R2, dict(befehl='geschoss_anlegen', name='Dachgeschoss', hoehe=3.5, boden=.2), dict(befehl='geschoss_kopieren', von='EG', nach='DG', was='alles')); st = [dict(nr=i + 1, punkte=[[.6 + i * .2, 2], [.8 + i * .2, 2], [.8 + i * .2, 3], [.6 + i * .2, 3]]) for i in range(14)]
        s.tu(o, dict(befehl='treppe_anlegen', geschoss='EG', steigungen=15, stufen=st)); a = s.sicht(o); s.assertEqual(len(a['treppen'][0]['stufen']), 14); s.assertAlmostEqual(a['treppen'][0]['stufen'][-1]['z'], 2.7 * 14 / 15, delta=.01)
        b = next(k for k in a['bauteile'] if k['name'] == 'Boden DG'); s.assertTrue(b['guid']); s.tu(o, dict(befehl='dach_anlegen', geschoss='DG', von=[0, 0], nach=[7, 0], neigung=45, hoehe=1)); d = s.tu(o, dict(befehl='dach_anlegen', geschoss='DG', von=[0, 3], nach=[7, 3], neigung=45, hoehe=1)); a = s.sicht(o); s.assertEqual(len(a['dach']), 2)
        r = next(r for r in a['raeume'] if r['geschoss'] == 'Dachgeschoss' and r['name'] == 'Küche'); s.assertAlmostEqual(r['hoehe'], 2.5, delta=.01); w = next(w for w in r['waende'] if w['seite'] == 'W'); s.assertEqual(len(w['profil']), 5); s.assertIn('außerhalb', s.tu(o, dict(befehl='einbau_anlegen', typ='steckdose', ort=w['code'], links=.1, hoehe=2), code=400)['fehler'])
        s.tu(o, dict(befehl='dach_loeschen', guid=d)); r = next(r for r in s.sicht(o)['raeume'] if r['guid'] == r['guid'] and r['geschoss'] == 'Dachgeschoss'); s.assertGreater(r['hoehe'], 3.4)
    def test_06_aussenwand_aussparung(s):
        o = s.neu(dict(befehl='aussenwand_anlegen', geschoss='EG', punkte=[[0, 0], [8, 0], [8, 5], [5, 5], [5, 7], [0, 7]], dicke=.3)); s.assertEqual(len(s.sicht(o)['waende']), 6); s.tu(o, dict(befehl='raeume_erkennen', geschoss='EG')); a = s.sicht(o); r = a['raeume'][0]; s.assertAlmostEqual(r['flaeche'], 50 - 30 * .3 + 6 * .09 - 2 * .09, delta=.06)
        s.tu(o, dict(befehl='aussparung_anlegen', raum=r['code'], punkte=[[.3, .3], [.9, .3], [.9, .8], [.3, .8]])); s.assertAlmostEqual(s.sicht(o)['raeume'][0]['flaeche'], r['flaeche'] - .3, delta=.02); s.assertIn('Loch', s.tu(o, dict(befehl='aussparung_anlegen', raum=r['code'], punkte=[[3, 3], [4, 3], [4, 4], [3, 4]]), code=400)['fehler']); s.tu(o, dict(befehl='raum_loeschen', code=r['code'], waende=True)); s.assertEqual(len(s.sicht(o)['raeume']), 0)
    def test_07_objekte(s):
        o = s.objekt(); s.v = 1; d = dict(name='Innenstation', kategorie='heizung', breite=.6, tiefe=.6, hoehe=1.9, anschluesse=[dict(name='Strom', gewerk='EL', x=0, y=.3, z=1.8), dict(name='Vorlauf', gewerk='HZ', x=.1, y=.3, z=1.9)]); g = s.tu(o, dict(befehl='objekt_anlegen', geschoss='KG', x=2, y=8, drehung=90, definition=d)); q = next(x for x in s.sicht(o)['objekte'] if x['guid'] == g)
        s.assertEqual((q['x'], q['y'], q['drehung'], q['ueber'], len(q['anschluesse'])), (2, 8, 90, 0, 2)); st = next(x for x in q['anschluesse'] if x['name'] == 'Strom'); s.assertEqual(st['lage'], [1.7, 8.0, -.505]); h = s.tu(o, dict(befehl='objekt_anlegen', geschoss='KG', x=3, y=8, typ=q['typ'])); v = s.tu(o, dict(befehl='einbau_anlegen', typ='verteiler', ort='HK-W', links=1.2, hoehe=1.5)); l = s.tu(o, dict(befehl='verbinden', von=v, nach=st['guid']))
        s.tu(o, dict(befehl='objekttyp_aendern', guid=q['typ'], definition=dict(hoehe=1.7))); s.assertEqual({x['hoehe'] for x in s.sicht(o)['objekte'] if x['typ'] == q['typ']}, {1.7}); s.tu(o, dict(befehl='objekt_aendern', guid=g, x=2.5)); e = next(x for x in s.sicht(o)['einbauten'] if x['guid'] == l); s.assertAlmostEqual(e['punkte'][-1][0], 2.2, places=3)
        s.assertEqual(s.tu(o, dict(befehl='objekt_loeschen', guid=g), code=400)['anzahl'], 1); s.tu(o, dict(befehl='objekt_loeschen', guid=g, leitungen=True)); s.tu(o, dict(befehl='objekt_loeschen', guid=h)); s.tu(o, dict(befehl='objekttyp_loeschen', guid=q['typ']))
        w = next(x for x in s.sicht(o)['objekte'] if 'Monoblock' in x['name']); s.tu(o, dict(befehl='objekt_aendern', guid=w['guid'], x=w['x'] + 1, drehung=90)); z = next(x for x in s.sicht(o)['objekte'] if x['guid'] == w['guid']); s.assertAlmostEqual(z['x'], w['x'] + 1, places=3); s.assertEqual(z['drehung'], 90); s.assertEqual(s.ruf('GET', f'objekte/{o}/aenderungen?von=1&bis={s.v}')[1]['geloescht'], [])
    def test_08_verbinden(s):
        o = s.objekt(); s.v = 1; v = s.tu(o, dict(befehl='einbau_anlegen', typ='verteiler', ort='HK-W', links=1.2, hoehe=1.5)); a = s.tu(o, dict(befehl='einbau_anlegen', typ='steckdose', ort='KZ-N', links=2.6, hoehe=.3)); s.tu(o, dict(befehl='kreis_anlegen', name='K1')); l = s.tu(o, dict(befehl='verbinden', von=v, nach=a, stromkreis='K1')); q = s.sicht(o); e = next(x for x in q['einbauten'] if x['guid'] == l); P = e['punkte']
        s.assertGreater(max(p[2] for p in P), 2.8); s.assertEqual(P[0][2], -.805); s.assertEqual(next(x for x in q['einbauten'] if x['guid'] == a)['stromkreis'], 'K1'); s.assertIsNone(next(x for x in q['einbauten'] if x['guid'] == v)['stromkreis'])
        for p, r in zip(P, P[1:]): s.assertTrue(abs(p[2] - r[2]) < .01 or math.hypot(p[0] - r[0], p[1] - r[1]) < .02, (p, r))                       # senkrecht oder waagrecht
        s.assertEqual(s.bef(o, s.v, dict(befehl='verbinden', von=v, nach=a))[0], 409); s.tu(o, dict(befehl='einbau_verschieben', guid=a, links=2.9, hoehe=.5)); n = next(x for x in s.sicht(o)['einbauten'] if x['guid'] == l)['punkte']; s.assertAlmostEqual(n[-1][2] - P[-1][2], .2, places=3); s.assertIn('Verbindungen', s.tu(o, dict(befehl='einbau_loeschen', guid=a), code=400)['fehler']); s.tu(o, dict(befehl='leitung_aendern', guid=l, zone=.15)); s.tu(o, dict(befehl='einbau_loeschen', guid=a, leitungen=True)); s.assertEqual(len(s.sicht(o)['einbauten']), 1)
    def test_09_punkte_fotos(s):
        o = s.objekt(); s.v = 1; g = s.tu(o, dict(befehl='punkt_anlegen', titel='Höhe messen', art='messen', text='x' * 400, lage=[1, 2, .5], geschoss='EG', kamera=dict(p=[1, 2, 3]))); s.tu(o, dict(befehl='punkt_aendern', guid=g, status='erledigt', antwort='1,20')); p = s.sicht(o)['punkte'][0]; s.assertEqual((p['status'], p['antwort'], p['lage'], len(p['text']), p['kamera']), ('erledigt', '1,20', [1, 2, .5], 400, dict(p=[1, 2, 3])))
        bild = b'\xff\xd8\xff\xe0' + b'0' * 200; c, r = s.ruf('POST', f'objekte/{o}/fotos', bild); s.assertEqual(c, 201); s.assertEqual(s.ruf('POST', f'objekte/{o}/fotos', b'<svg onload=1>')[0], 400); s.tu(o, dict(befehl='foto_anlegen', datei=r['datei'], ort='WO-S', name='Süd')); f = s.sicht(o)['fotos'][0]; s.assertEqual((f['ort'], f['name']), ('WO-S', 'Süd'))
        with urllib.request.urlopen(urllib.request.Request(f"http://127.0.0.1:{s.port}/objekte/{o}/fotos/{r['datei']}", headers={'Authorization': 'Bearer ' + TOK})) as x: s.assertEqual((x.read(), x.headers['Content-Type']), (bild, 'image/jpeg'))
        for b in ('../verlauf.jsonl', '..%2Fv000001.ifc', 'x.jpg'): s.assertEqual(s.ruf('GET', f'objekte/{o}/fotos/{b}')[0], 404)
        s.tu(o, dict(befehl='foto_aendern', id=f['id'], entzerrung=dict(ecken=[[0, 1], [1, 1], [1, 0], [0, 0]]))); s.assertEqual(s.sicht(o)['fotos'][0]['entzerrung']['ecken'][1], [1, 1]); s.tu(o, dict(befehl='foto_loeschen', id=f['id'])); s.assertEqual(s.sicht(o)['fotos'], [])
    def test_10_fremde_datei(s):
        """IFC2x3 in Millimetern, ohne Raeume, weit weg vom Ursprung, mit Steckdose"""
        import numpy as np; api = ifcopenshell.api.run; f = ifcopenshell.file(schema='IFC2X3'); import ifcopenshell.api.owner.settings as OS; pe = f.createIfcPerson(None, 'T'); og = f.createIfcOrganization(None, 'T'); u = f.createIfcPersonAndOrganization(pe, og); ap = f.createIfcApplication(og, '1', 'T', 'T'); alt = OS.get_user, OS.get_application; OS.get_user, OS.get_application = lambda x: u, lambda x: ap; s.addCleanup(lambda: (setattr(OS, 'get_user', alt[0]), setattr(OS, 'get_application', alt[1]))); p = api('root.create_entity', f, ifc_class='IfcProject', name='Fremd'); api('unit.assign_unit', f, length={'is_metric': True, 'raw': 'MILLIMETERS'}); c = api('context.add_context', f, context_type='Model'); b = api('context.add_context', f, context_type='Model', context_identifier='Body', target_view='MODEL_VIEW', parent=c)
        si, ge, st = (api('root.create_entity', f, ifc_class=k, name=n) for k, n in (('IfcSite', 'G'), ('IfcBuilding', 'H'), ('IfcBuildingStorey', 'EG'))); st.Elevation = 0.0
        for a, o in ((si, p), (ge, si), (st, ge)): api('aggregate.assign_object', f, products=[a], relating_object=o)
        M = np.eye(4); M[:3, 3] = (560000, 5930000, 0); api('geometry.edit_object_placement', f, product=si, matrix=M)
        def kiste(k, n, x0, y0, z0, x1, y1, z1):
            e = api('root.create_entity', f, ifc_class=k, name=n); m = np.eye(4); m[:3, 3] = (560000 + (x0 + x1) / 2, 5930000 + (y0 + y1) / 2, z0); g = f.createIfcExtrudedAreaSolid(f.createIfcRectangleProfileDef('AREA', None, f.createIfcAxis2Placement2D(f.createIfcCartesianPoint((0., 0.)), None), (x1 - x0) * 1000., (y1 - y0) * 1000.), f.createIfcAxis2Placement3D(f.createIfcCartesianPoint((0., 0., 0.)), None, None), f.createIfcDirection((0., 0., 1.)), (z1 - z0) * 1000.); e.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(b, 'Body', 'SweptSolid', [g])]); api('spatial.assign_container', f, products=[e], relating_structure=st); api('geometry.edit_object_placement', f, product=e, matrix=m); return e
        for q in ((0, 0, 0, 4, .2, 2.5), (0, 3, 0, 4, 3.2, 2.5), (0, .2, 0, .2, 3, 2.5), (3.8, .2, 0, 4, 3, 2.5)): kiste('IfcWallStandardCase', 'W', *q)
        kiste('IfcFlowTerminal', 'Dose', 1, .2, .26, 1.08, .23, .34); c, r = s.ruf('PUT', 'objekte/fremd', f.to_string().encode()); s.assertEqual(c, 201, r); s.assertGreaterEqual(len(r['schritte']), 4, r['schritte']); a = s.sicht('fremd'); s.assertEqual([x['flaeche'] for x in a['raeume']], [10.08]); s.assertEqual(len(a['waende']), 4); s.assertLess(abs(a['waende'][0]['umriss'][0][0]), 50); s.v = 1
        s.tu('fremd', dict(befehl='einbau_anlegen', typ='steckdose', ort=a['raeume'][0]['code'] + '-S', links=1, hoehe=.3)); s.tu('fremd', dict(befehl='oeffnung_anlegen', art='tuer', ort=a['raeume'][0]['code'] + '-N', links=1, breite=.9, hoehe=2)); b = s.ruf('GET', 'objekte/fremd/bericht')[1]; s.assertEqual(b['schema'], 'IFC4'); s.assertEqual({z['kategorie']: z['anzahl'] for z in b['zahlen']}['waende'], 4)
        for x in (b'kein ifc', b'ISO-10303-21;\nHEADER;\nENDSEC;\nDATA;\nENDSEC;\nEND-ISO-10303-21;'): s.assertEqual(s.ruf('PUT', 'objekte/murks', x)[0], 422)
    def test_11_alte_zeichnung(s):
        F = 'f1'; d = dict(format='strom-projekt', version=1, object=dict(name='Alt'), floor=dict(id=F, name='EG', heightM=2.5), rooms=[dict(id='a', name='Küche', roomType='room', wallThicknessM=.1, vertices=[dict(x=0, y=0), dict(x=4, y=0), dict(x=4, y=3), dict(x=0, y=3)]), dict(id='b', name='Bad', roomType='room', wallThicknessM=.1, vertices=[dict(x=4.1, y=0), dict(x=6, y=0), dict(x=6, y=3), dict(x=4.1, y=3)])], openings=[],
            wallObjects=[dict(id='t1', roomId='a', edgeIndex=1, objectType='door', x=.5, y=.6, w=.3, h=.8, groupId='g'), dict(id='t2', roomId='b', edgeIndex=3, objectType='door', x=.5, y=.6, w=.3, h=.8, groupId='g'), dict(id='s', roomId='a', edgeIndex=0, objectType='socket', x=.25, y=.88, w=.02, h=.03, groupId='')], browserData=[dict(key=f'strom.floorplan.layers.{F}.list', json=[dict(id='o', name='OG', heightM=2.4, slabThicknessM=.2), dict(id='u', name='EG', heightM=2.5)]), dict(key=f'strom.floorplan.layers.{F}.roomAssignments', json=dict(a='u', b='u'))])
        c, r = s.ruf('POST', 'objekte/alt/umwandeln', dict(name='Alt', projekt=d)); s.assertEqual(c, 201, r); a = s.sicht('alt'); s.assertEqual([(g['name'], g['okff']) for g in a['geschosse']], [('Erdgeschoss', 0), ('Obergeschoss', 2.7)]); s.assertEqual([x['flaeche'] for x in a['raeume']], [12.0, 5.7]); s.assertEqual(len(a['oeffnungen']), 1); s.assertEqual(a['einbauten'][0]['eigenschaften']['Hoehe'], .3); s.assertEqual(a['einbauten'][0]['eigenschaften']['Ort'], 'KÜ-N'); s.assertEqual(s.ruf('POST', 'objekte/alt2/umwandeln', dict(projekt=dict(format='x')))[0], 400)

class Erweitert(Basis):
    """STROM185: Teilmodelle und Netzplan"""
    WM = dict(name='Waschmaschine', kategorie='elektro', breite=.6, tiefe=.6, hoehe=.85, teile=[dict(x=0, y=0, z=0, breite=.6, tiefe=.6, hoehe=.8, farbe='#ffffff'), dict(x=0, y=0, z=.8, breite=.6, tiefe=.6, hoehe=.05, farbe='#223344')], anschluesse=[dict(name='Strom', gewerk='EL', x=0, y=.3, z=.6), dict(name='Kaltwasser', gewerk='KW', x=.1, y=.3, z=.7)])
    def tu(s, n, *l, code=200):
        c, r = s.ruf('POST', f'objekte/{n}/befehle', dict(basis=s.a.aktuell(n), befehle=list(l))); s.assertEqual(c, code, r); return r.get('ergebnis', r)
    def sicht(s, n): return s.ruf('GET', f'objekte/{n}/ansicht')[1]
    def test_1_teilmodelle(s):
        n = s.objekt(); B = lambda b, **k: dict(befehl=b, **k)
        w, so = s.tu(n, B('objekt_anlegen', definition=s.WM, geschoss='KG', x=4, y=5), B('objekt_anlegen', definition=dict(name='Sofa', kategorie='moebel', breite=2, tiefe=.9, hoehe=.8), geschoss='EG', x=3, y=8))
        v = s.sicht(n); s.assertEqual([(m['name'], m['anzahl']) for m in v['modelle']][1:], [('Einrichtung', 2)]); e = v['modelle'][1]['guid']; s.assertEqual({v['zuteil'][w], v['zuteil'][so]}, {e})
        k = next(x for x in v['koerper'] if x['guid'] == w); s.assertEqual([t[4] for t in k['farben']], [12, 12])
        c, teil = s.ruf('GET', f'objekte/{n}/ifc?modell={e}'); s.assertEqual(c, 200); q = K.Modell(daten=teil); s.assertEqual({x.GlobalId for x in q.f.by_type('IfcElement')}, {w, so}); s.assertEqual(q.pruefen(), []); s.assertEqual(len(q.f.by_type('IfcBuildingStorey')), len(v['geschosse']))
        haus = K.Modell(daten=s.ruf('GET', f'objekte/{n}/ifc?modell=haus')[1]); s.assertEqual(haus.pruefen(), []); s.assertFalse(haus.f.by_type('IfcFurniture')); s.assertEqual(len(haus.f.by_type('IfcWall')), len(K.Modell(HAUS).f.by_type('IfcWall')))
        s.tu(n, B('modell_schieben', guid=e, dx=1.5)); o = {x['guid']: x for x in s.sicht(n)['objekte']}; s.assertAlmostEqual(o[so]['x'], 4.5, 2); s.assertAlmostEqual(next(a for a in o[w]['anschluesse'] if a['name'] == 'Strom')['lage'][0], 5.5, 2)
        c, r = s.ruf('POST', f'objekte/{n}/teilmodell?guid={e}&datei=x.ifc', teil); s.assertEqual((c, r['zahl']), (201, {'objekte': 2}), r); o = {x['guid']: x for x in s.sicht(n)['objekte']}; s.assertAlmostEqual(o[so]['x'], 3, 2); s.assertEqual(len(o[w]['anschluesse']), 2); s.assertEqual(s.sicht(n)['modelle'][1]['anzahl'], 2)
        s.tu(n, B('modell_aendern', guid=e, gesperrt=True)); s.tu(n, B('objekt_aendern', guid=so, x=1), code=400); s.tu(n, B('objekt_anlegen', definition=s.WM, geschoss='KG', x=4, y=5), code=400); s.tu(n, B('modell_aendern', guid=e, gesperrt=False, farbe='#112233'))
        s.tu(n, B('modell_aendern', guid='haus', gesperrt=True)); wand = v['waende'][0]['guid']; s.tu(n, B('wand_schieben', guid=wand, um=.01), code=400); s.tu(n, B('objekt_aendern', guid=so, x=3.2)); s.tu(n, B('modell_aendern', guid='haus', gesperrt=False))
        s.tu(n, B('modell_zuordnen', guids=[wand], modell=e), code=400); t = s.tu(n, B('modell_anlegen', name='Technik', nimmt=['elektro']))[0]; s.assertEqual({m['name']: m['nimmt'] for m in s.sicht(n)['modelle']}, {'Haus': [], 'Einrichtung': ['moebel'], 'Technik': ['elektro']})
        s.tu(n, B('modell_zuordnen', guids=[w], modell=t)); s.assertEqual(s.sicht(n)['zuteil'][w], t); s.tu(n, B('modell_loeschen', guid=t)); s.assertNotIn(w, s.sicht(n)['zuteil']); s.tu(n, B('modell_loeschen', guid=e, inhalt=True)); s.assertEqual([x['guid'] for x in s.sicht(n)['objekte'] if x['guid'] in (so, w)], [w]); s.assertEqual(s.a.modell(n).pruefen(), [])
    def test_2_fremdes_teilmodell(s):
        n = s.objekt(); c, haus = s.ruf('GET', f'objekte/{n}/ifc?modell=haus'); c, r = s.ruf('POST', f'objekte/{n}/teilmodell?name=Variante&nur=tueren,fenster&dx=30', haus); s.assertEqual(c, 201, r); v = s.sicht(n); s.assertEqual(v['modelle'][1]['anzahl'], sum(r['zahl'].values())); s.assertEqual(s.a.modell(n).pruefen(), [])
        s.assertEqual(s.ruf('POST', f'objekte/{n}/teilmodell?name=Variante', haus)[0], 409); s.assertEqual(s.ruf('POST', f'objekte/{n}/teilmodell?name=X', b'kein ifc')[0], 422); s.assertEqual(s.ruf('POST', f'objekte/{n}/teilmodell?name=X&nur=gibtsnicht', haus)[0], 400); s.assertEqual(s.a.aktuell(n), 2)
    def test_3_netzplan(s):
        n = s.objekt(); B = lambda b, **k: dict(befehl=b, **k); N = lambda **k: B('netz_anlegen', **k); s.tu(n, N(art='klemme'), code=400); s.tu(n, N(art='schutz', typ='ls'), code=400)
        ha, uv = s.tu(n, N(typ='hausanschluss_strom', lage=dict(strom=[40, 60])), N(typ='verteiler', name='UV')); fi, l1, l2, d = s.tu(n, N(art='schutz', typ='fi', **{'in': uv}), N(art='schutz', typ='ls', **{'in': uv}), N(art='schutz', typ='ls', **{'in': uv}), N(typ='abzweigdose'))
        kl, st, wm = s.tu(n, N(art='klemme', plaetze=5, **{'in': d}), N(typ='steckdose', name='Meine Dose'), N(art='objekt', definition=s.WM)); V = lambda a, b, **k: B('netz_verbinden', von=a, nach=b, **k)
        s.tu(n, V(ha, uv), V(fi, l1), V(fi, l2), V(l1, kl, eigenschaften=dict(Kabel='NYM-J 3x1,5')), V(kl, st), V(l2, wm, nach_an='Strom')); s.tu(n, V(kl, st), code=409); s.tu(n, B('netz_verlegen'), code=400); v = s.sicht(n); z = v['netz']
        s.assertEqual((len(z['offen']), len(z['kanten']), len(z['klemmen'])), (5, 6, 1)); s.assertEqual(z['lagen'][ha], dict(strom=[40, 60])); s.assertEqual({k['name']: k['schutz'] for k in v['stromkreise']}, {'F1': l1, 'F2': l2}); s.assertEqual(next(x for x in z['offen'] if x['guid'] == st)['stromkreis'], 'F1'); s.assertFalse(any(e['guid'] in (st, d) for e in v['einbauten'])); s.assertEqual(s.a.modell(n).pruefen(), [])
        s.tu(n, B('netz_platzieren', guid=uv, ort='HK-N', links=.5, hoehe=1.5), B('netz_platzieren', guid=d, ort='HK-S', links=2, hoehe=1.9), B('netz_platzieren', guid=st, ort='HK-S', links=2.2, hoehe=.3), B('netz_platzieren', guid=wm, geschoss='KG', x=4, y=5)); s.tu(n, B('netz_platzieren', guid=st, ort='HK-S', links=2.2, hoehe=.3), code=400)
        v = s.sicht(n); e = next(x for x in v['einbauten'] if x['guid'] == st); s.assertEqual((e['name'], e['eigenschaften']['Typ'], e['stromkreis']), ('Meine Dose', 'steckdose', 'F1')); port = next(a for a in next(o for o in v['objekte'] if o['guid'] == wm)['anschluesse'] if a['name'] == 'Strom')['guid']; s.assertIn(port, [k['nach'] for k in v['netz']['kanten']]); s.assertEqual([x['guid'] for x in v['netz']['offen']], [ha])
        s.tu(n, B('netz_verlegen')); v = s.sicht(n); lt = {x['name']: x for x in v['einbauten'] if x['punkte']}; s.assertEqual(len(lt), 3); s.assertEqual(lt['UV F1 – Abzweigdose Klemme 1']['eigenschaften']['Kabel'], 'NYM-J 3x1,5'); s.assertEqual({x['stromkreis'] for x in lt.values()}, {'F1', 'F2'}); s.assertEqual(len(v['netz']['kanten']), 3); s.assertEqual(s.a.modell(n).pruefen(), [])
        kv = s.tu(n, N(art='klemme', plaetze=3, **{'in': uv}))[0]; v = s.sicht(n); s.assertEqual(len(v['verteiler'][0]['geraete']), 3); s.assertIn(kv, [k['guid'] for k in v['netz']['klemmen']]); s.tu(n, B('netz_loeschen', guid=kv))
        s.tu(n, B('netz_abnehmen', guid=wm)); v = s.sicht(n); k = next(k for k in v['netz']['kanten'] if k['nach'] == wm); s.assertEqual((k['nach_an'], k['von']), ('Strom', l2)); s.assertIsNone(next((o for o in v['objekte'] if o['guid'] == wm), None))
        s.tu(n, B('einbau_loeschen', guid=uv), code=400); s.tu(n, B('netz_loeschen', guid=uv)); v = s.sicht(n); s.assertEqual((v['netz']['kanten'], v['verteiler']), ([], [])); s.assertEqual([x['name'] for x in v['einbauten'] if x['punkte']], ['Abzweigdose Klemme 1 – Meine Dose']); s.assertEqual(s.a.modell(n).pruefen(), [])
        g = s.tu(n, B('netz_aufnehmen', befehle=[N(typ='hausanschluss_wasser'), N(typ='wasserfilter'), V('#0', '#1', art='rohr')])); s.assertEqual(len(s.sicht(n)['netz']['kanten']), 1); s.tu(n, B('netz_lage', lagen={g[0]: dict(wasser=[1, 2])})); s.tu(n, B('netz_lage', lagen={g[0]: dict(quatsch=[1, 2])}), code=400)


class Ausbau(Basis):
    """STROM186: Baustaende, Formen aus 3D-Dateien, Sicherungen"""
    tu, sicht = Erweitert.tu, Erweitert.sicht
    def ifc(s, n, stand): return K.Modell(daten=s.ruf('GET', f'objekte/{n}/ifc?baustand={stand}')[1])
    def test_1_baustaende(s):
        n = s.objekt(); B = lambda b, **k: dict(befehl=b, **k); S = dict(name='Sofa', kategorie='moebel', breite=2, tiefe=.9, hoehe=.8)
        s.tu(n, B('baustaende_vorschlagen', baujahr=1970)); v = s.sicht(n); st = {x['name']: x for x in v['staende']}; s.assertEqual([x['jahr'] for x in v['staende']][0], 1970); s.assertIn('Dachausbau 2008', st); s.assertGreater(st['Dachausbau 2008']['neu'], 2); g = {k: x['guid'] for k, x in st.items()}
        s.tu(n, B('baustand_anlegen', name='Dachausbau 2008'), code=409); so = s.tu(n, B('objekt_anlegen', definition=S, geschoss='EG', x=3, y=8))[0]; p = s.tu(n, B('baustand_anlegen', name='Idee', geplant=True))[0]; r0 = [(x['code'], x['flaeche']) for x in v['raeume']]
        alt = g['Baujahr 1970']; wand = s.tu(n, B('wand_anlegen', geschoss='EG', von=[2, 6.6], nach=[2, 9], dicke=.1, baustand=p))[0]; v = s.sicht(n); s.assertEqual([(x['code'], x['flaeche']) for x in v['raeume']], r0); s.assertEqual(v['zeiten'][wand], dict(ab=p))
        neu = s.tu(n, B('objekt_aendern', guid=so, x=4, baustand=p))[0]; v = s.sicht(n); o = {x['guid']: x for x in v['objekte']}; s.assertNotEqual(neu, so); s.assertAlmostEqual(o[so]['x'], 3, 2); s.assertAlmostEqual(o[neu]['x'], 4, 2); s.assertEqual(v['zeiten'][so], dict(abbruch=[p])); s.tu(n, B('objekt_aendern', guid=neu, x=4.2, baustand=p)); s.assertEqual(len(s.sicht(n)['objekte']), len(v['objekte']))
        s.tu(n, B('wand_dicke', guid=v['waende'][0]['guid'], dicke=.2, baustand=p), code=400); frueher = s.tu(n, B('objekt_anlegen', definition=S, geschoss='OG', x=3, y=8, baustand=alt))[0]; z = s.sicht(n)['zeiten'][frueher]; s.assertEqual(z['ab'], alt); s.assertEqual(z['bis'], v['staende'][1]['guid'])
        m = s.ifc(n, p); da = {e.GlobalId for e in m.f.by_type('IfcElement')}; s.assertTrue({wand, neu} <= da and so not in da and frueher not in da); s.assertEqual(m.pruefen(), []); m = s.ifc(n, alt); da = {e.GlobalId for e in m.f.by_type('IfcElement')}; s.assertTrue(frueher in da and wand not in da); s.assertEqual(m.pruefen(), [])
        s.tu(n, B('baustand_ausfuehren', guid=p, jahr=2027)); v = s.sicht(n); s.assertEqual(v['staende'][-1]['name'], 'Idee'); s.assertFalse(v['staende'][-1]['geplant']); s.assertEqual(v['zeiten'][so], dict(bis=p)); s.assertIn(wand, [w['guid'] for w in v['waende']]); s.assertEqual(s.a.modell(n).pruefen(), [])
        q0 = s.tu(n, B('baustand_anlegen', name='Q0', geplant=True))[0]; tw = next(w for w in v['waende'] if len(w['oeffnungen']) == 1 and not w['aussen']); s.tu(n, B('wand_loeschen', guid=tw['guid'], baustand=q0)); self_z = s.sicht(n)['zeiten']; s.assertEqual(self_z[tw['oeffnungen'][0]]['abbruch'], [q0]); s.tu(n, B('baustand_loeschen', guid=q0))
        q = s.tu(n, B('baustand_anlegen', name='Q', geplant=True))[0]; iw = next(w for w in v['waende'] if w['name'] == 'Innenwand KG-02'); s.tu(n, B('wand_loeschen', guid=iw['guid'], baustand=q)); s.assertIn(iw['guid'], [w['guid'] for w in s.sicht(n)['waende']]); k = len(v['raeume']); s.tu(n, B('baustand_ausfuehren', guid=q, jahr=2028)); v = s.sicht(n); s.assertEqual(len(v['raeume']), k - 1); s.assertEqual(v['zeiten'][iw['guid']]['bis'], q); s.assertIn(iw['guid'], [w['guid'] for w in v['waende']]); s.assertEqual(s.a.modell(n).pruefen(), [])
        r = next(x for x in v['raeume'] if x['geschoss'] == v['geschosse'][0]['name'] and not x['treppe']); s.tu(n, B('einbau_anlegen', typ='steckdose', ort=r['waende'][0]['code'], links=.3, hoehe=.3)); s.assertIsInstance(s.a.modell(n)._da(), type(lambda: 0))
        s.tu(n, B('baustand_setzen', guids=[so], ab='')); s.tu(n, B('baustand_loeschen', guid=g['Dachausbau 2008'])); s.assertEqual(s.a.modell(n).pruefen(), [])
    def test_2_netzform(s):
        n = s.objekt(); B = lambda b, **k: dict(befehl=b, **k); v = [0, 0, 0, 1000, 0, 0, 0, 500, 0, 0, 0, 800]; f = [0, 2, 1, 0, 1, 3, 0, 3, 2, 1, 2, 3]; D = dict(name='Form', kategorie='moebel', breite=1, tiefe=.5, hoehe=.8, netze=[dict(farbe='#ff0000', v=v, f=f), dict(farbe='#0000ff', durchsichtig=.5, v=[x + 100 for x in v], f=f)])
        a = s.tu(n, B('objekt_anlegen', definition=D, geschoss='EG', x=3, y=8))[0]; x = s.sicht(n); t = x['objekttypen'][-1]; d = t['definition']; s.assertNotIn('netze', d); s.assertEqual(d['netzmass'], [1.1, .6, .9]); k = next(q for q in x['koerper'] if q['guid'] == a); s.assertEqual([q[4] for q in k['farben']], [4, 4])
        b = s.tu(n, B('objekt_anlegen', typ=t['guid'], geschoss='EG', x=4, y=8, drehung=90))[0]; s.assertEqual(len(s.a.modell(n).f.by_type('IfcTriangulatedFaceSet')), 2); s.tu(n, B('objekt_aendern', guid=b, definition=dict(d, breite=2.2))); o = {q['guid']: q for q in s.sicht(n)['objekte']}; s.assertAlmostEqual(o[b]['breite'], 2.2, 2); s.assertAlmostEqual(o[a]['breite'], 1, 1); s.tu(n, B('objekt_loeschen', guid=a, typ_auch=True)); s.assertEqual(s.a.modell(n).pruefen(), []); s.sicht(n)
        s.assertEqual(s.ruf('POST', f'objekte/{n}/befehle', dict(basis=s.a.aktuell(n), befehle=[B('objekt_anlegen', definition=dict(D, netze=[dict(v=v, f=[0, 1, 9])]), geschoss='EG', x=3, y=8)]))[0], 400)
        e = s.sicht(n)['modelle'][1]['guid']; c, teil = s.ruf('GET', f'objekte/{n}/ifc?modell={e}'); m = s.objekt(); c, r = s.ruf('POST', f'objekte/{m}/teilmodell?name=E', teil); s.assertEqual(c, 201, r); s.assertEqual(len([q for q in s.sicht(m)['koerper'] if q['guid'] == b and q.get('farben')]), 1)
    def test_3_sicherung(s):
        import sicherung as S
        n = s.objekt(); c, b = s.ruf('POST', 'sicherung-alle', dict(zeichnungen=dict(alt=dict(rooms=[1])), )); s.assertEqual(c, 200); d = S.lesen(b); s.assertIn(n, [o['id'] for o in d['objekte']]); s.assertIn('zeichnung', [o['art'] for o in d['objekte']])
        c, r = s.ruf('PUT', 'sicherungen', b); s.assertEqual(c, 201, r); s.assertEqual(s.ruf('PUT', 'sicherungen', b'x')[0], 422); c, l = s.ruf('GET', 'sicherungen'); s.assertEqual(l[0]['datei'], r['datei']); c, x = s.ruf('POST', f'objekte/zurueck1/aus-sicherung', dict(sicherung=r['datei'], objekt=n)); s.assertEqual(c, 201, x); s.assertEqual(len(s.sicht('zurueck1')['raeume']), len(s.sicht(n)['raeume']))
        s.assertEqual(s.ruf('POST', f'objekte/zurueck1/aus-sicherung', dict(sicherung=r['datei'], objekt=n))[0], 409); s.assertEqual(s.ruf('GET', 'sicherungen/..%2Fsitzungen.json')[0], 404); s.assertEqual(s.ruf('GET', f"sicherungen/{r['datei']}?objekt=alt")[1], dict(rooms=[1])); s.assertEqual(s.ruf('PUT', 'objekte/x2', b)[0], 422)
        m = s.objekt(); q = os.path.join(os.path.dirname(s.a.w), 'sicherungen', S.ablegen(os.path.dirname(s.a.w), S.packen(s.a.w), 'hand')); k = S.teil(q, [m]); s.assertEqual([x['id'] for x in S.lesen(k)['objekte']], [m]); s.assertNotIn(n.encode(), k)
        t, a = S.automatisch(c_d := os.path.dirname(s.a.w)); s.assertTrue(a); s.assertIn('nichts', S.automatisch(c_d)[0])
        o = os.path.join(c_d, 'sicherungen')
        for i in range(120):
            z = datetime.datetime(2026, 1, 1) + datetime.timedelta(days=2 * i); shutil.copy(os.path.join(o, a), os.path.join(o, f'auto_{z:%Y%m%d-%H%M%S}.zip'))
        S.aufraeumen(c_d); k = len([x for x in os.listdir(o) if x.startswith('auto')]); s.assertTrue(18 <= k <= 34, k)


if __name__ == '__main__': unittest.main()
