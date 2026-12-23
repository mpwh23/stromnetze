# -*- coding: utf-8 -*-
"""Tests: python3 -m unittest -v   (IFC_TESTMODELL = Pfad zum Hausmodell)"""
import json, math, os, shutil, tempfile, threading, unittest, urllib.error, urllib.request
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
        c.d = tempfile.mkdtemp(); c.a = K.Ablage(c.d); c.srv = ThreadingHTTPServer(('127.0.0.1', 0), mache_dienst(c.a, TOK)); c.port = c.srv.server_address[1]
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
        s.assertEqual(s.ruf('GET', f'objekte/{o}/ansicht', kopf={'If-None-Match': f'"{o}-1-183"'})[0], 304)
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
        s.assertEqual([x for x in os.listdir(os.path.join(s.d, o)) if x.endswith('.tmp')], [])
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

    def test_23_weiterverwendetes_modell(s):
        o = s.objekt(); s.ruf('GET', f'objekte/{o}/ansicht'); a = s.ruf('GET', f'objekte/{o}/ansicht')[1]; t = next(x for x in a['oeffnungen'] if x['name'] == 'T06')['guid']
        c, r = s.bef(o, 1, dict(befehl='einbau_anlegen', typ='steckdose', ort='WE-O', links=1, hoehe=1), dict(befehl='raum_aendern', code='WE', name='Labor')); s.assertEqual(c, 200); s.assertEqual(s.bef(o, 2, dict(befehl='einbau_verschieben', guid=r['ergebnis'][0], links=2))[0], 200)
        s.assertEqual(s.bef(o, 3, dict(befehl='oeffnung_verschieben', guid=t, um=0.05, richtung='O'))[0], 200)
        jetzt = json.loads(s.a.ansicht(o)); neu = json.loads(json.dumps(K.Modell(s.a.pfad(o, 4)).ansicht())); jetzt.pop('objekt'); jetzt.pop('version'); s.maxDiff = 2000
        for k in neu: s.assertEqual(jetzt[k], neu[k], k)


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

if __name__ == '__main__': unittest.main()
