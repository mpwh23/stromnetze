# -*- coding: utf-8 -*-
"""HTTP-Dienst um ifc_kern. Lauscht nur auf 127.0.0.1, davor steht nginx.

Zwei Zugaenge: Browser mit Sitzung (Cookie, Anmeldung ueber die Stromnetze-API) und Programme mit IFC_TOKEN (Authorization: Bearer).
Umgebung: IFC_DATEN (Ordner), IFC_PORT (8096), STROM_API (http://127.0.0.1:8088/api), IFC_TOKEN (optional, mind. 24 Zeichen)."""
import hmac, json, os, re, sys, threading, traceback
from http.cookies import SimpleCookie, CookieError
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, quote, unquote, urlsplit
import ifc_plan
from anmeldung import DAUER, KEKS, Anmeldung, StromApi, im_heimnetz
from ifc_kern import HERKUNFT, LEITUNG, SCHUTZ, TYPEN, Ablage, Fehler, aus_text, vergleich

STAND = '182'
MAX = 30 * 1024 * 1024
CSP = {'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox"}

def mache_dienst(ablage, token=None, anmeldung=None):
    eins = threading.RLock()                    # Geometrie und Lesemodell gehoeren immer nur einem Aufruf
    class H(BaseHTTPRequestHandler):
        server_version = 'ifc-dienst'; sys_version = ''; protocol_version = 'HTTP/1.1'; timeout = 60
        def log_message(s, fmt, *a): sys.stderr.write('%s %s %s\n' % (s.command, urlsplit(s.path).path, a[1] if len(a) > 1 else ''))
        def raus(s, code, d, typ='application/json; charset=utf-8', kopf=None):
            b = d if isinstance(d, bytes) else json.dumps(d, ensure_ascii=False).encode()
            s.send_response(code); s.send_header('X-Content-Type-Options', 'nosniff')
            if code != 304: s.send_header('Content-Type', typ); s.send_header('Content-Length', str(len(b)))
            kopf = {'Cache-Control': 'no-store', **(kopf or {})}
            for k, v in kopf.items(): s.send_header(k, v)
            s.end_headers()
            if code != 304: s.wfile.write(b)
        def koerper(s):
            try: n = int(s.headers.get('Content-Length') or 0)
            except ValueError: n = -1
            if s.headers.get('Transfer-Encoding') or not 0 <= n <= MAX: s.close_connection = True; raise Fehler('Datei zu groß oder Länge fehlt', 413)
            return s.rfile.read(n)
        def json_(s, roh):
            try: d = json.loads(roh or b'{}')
            except ValueError: raise Fehler('Kein gültiges JSON')
            if not isinstance(d, dict): raise Fehler('Kein gültiges JSON')
            return d
        def keks(s):
            try: k = SimpleCookie(s.headers.get('Cookie') or '').get(KEKS)
            except CookieError: k = None
            return k.value if k else None
        def intern(s):
            h = s.headers; return im_heimnetz(h.get('X-Real-IP') or s.client_address[0], h.get('X-Server-Addr') or '', [x for k in ('X-Forwarded-For', 'CF-Connecting-IP') for x in (h.get(k) or '').split(',')])
        def setze(s, wert, dauer):
            pfad = s.headers.get('X-Forwarded-Prefix') or '/'
            if not re.fullmatch(r'/[A-Za-z0-9/_-]*', pfad): pfad = '/'
            return {'Set-Cookie': f'{KEKS}={wert}; Path={pfad}; Max-Age={dauer}; HttpOnly; SameSite=Strict' + ('; Secure' if s.headers.get('X-Forwarded-Proto') == 'https' else '')}
        def tun(s):
            try:
                roh = s.koerper(); u = urlsplit(s.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}; t = [unquote(x) for x in u.path.strip('/').split('/')]
                if t == ['gesund']: return s.raus(200, dict(ok=True, stand=STAND))
                wer, nutzer = None, None; a = s.headers.get('Authorization', '')
                if a:
                    if not token or not hmac.compare_digest(a.encode(), ('Bearer ' + token).encode()): raise Fehler('Nicht angemeldet', 401)
                    wer = unquote(s.headers.get('X-Nutzer') or 'Programm')
                else:
                    if not anmeldung: raise Fehler('Nicht angemeldet', 401)
                    # Fremde Seiten koennen diesen Kopf nicht ohne Erlaubnis mitschicken
                    if s.command != 'GET' and s.headers.get('X-Strom') != '1': raise Fehler('Aufruf nicht erlaubt', 403)
                    if t == ['anmelden'] and s.command == 'POST':
                        d = s.json_(roh); k, n = anmeldung.anmelden(d.get('nutzer'), d.get('passwort'), s.headers.get('X-Real-IP') or s.client_address[0], s.intern())
                        return s.raus(200, n, kopf=s.setze(k, DAUER))
                    if t == ['abmelden'] and s.command == 'POST': anmeldung.abmelden(s.keks()); return s.raus(200, dict(ok=True), kopf=s.setze('', 0))
                    nutzer = anmeldung.wer(s.keks())
                    if not nutzer: raise Fehler('Nicht angemeldet', 401)
                    if nutzer.get('offen') and not s.intern(): raise Fehler('Dieses Konto hat kein Passwort. Das Hausmodell ist damit nur im Heimnetz erreichbar.', 403)
                    wer = nutzer['name']
                    if t == ['ich']: return s.raus(200, dict(id=nutzer['id'], name=nutzer['name']))
                    if len(t) >= 2 and t[0] == 'objekte' and not anmeldung.darf(nutzer['id'], t[1]): raise Fehler('Dieses Objekt gibt es nicht oder es gehört dir nicht', 404)
                with eins: s.weg(t, q, roh, wer, nutzer)
            except Fehler as e: s.raus(e.code, dict(fehler=str(e), **e.daten))
            except (BrokenPipeError, ConnectionResetError, TimeoutError): s.close_connection = True
            except Exception:
                traceback.print_exc(); s.raus(500, dict(fehler='Interner Fehler, nichts gespeichert'))
        def weg(s, t, q, roh, wer, nutzer):
            G = s.command == 'GET'
            if t == ['typen'] and G: return s.raus(200, dict(typen=[dict(typ=k, breite=v[2], hoehe=v[3], tiefe=v[4], gewerk=v[5]) for k, v in TYPEN.items()], leitungen=list(LEITUNG), schutz=list(SCHUTZ), herkunft=list(HERKUNFT)))
            if t == ['objekte'] and G: return s.raus(200, [o for o in ablage.objekte() if not nutzer or anmeldung.darf(nutzer['id'], o)])
            if len(t) < 2 or t[0] != 'objekte': raise Fehler('Unbekannte Adresse', 404)
            o, r = t[1], t[2:]; v = q.get('version')
            if v is not None and not v.isdigit(): raise Fehler('Version muss eine Zahl sein')
            if s.command == 'PUT':
                if not r: return s.raus(201, ablage.anlegen(o, roh, wer))
                if r == ['ansichten']:
                    try: d = json.loads(roh)
                    except ValueError: raise Fehler('Kein gültiges JSON')
                    return s.raus(200, ablage.ansichten(o, d))
            if G:
                if r in ([], ['verlauf']): return s.raus(200, ablage.verlauf(o))
                if r == ['ansichten']: return s.raus(200, ablage.ansichten(o))
                if r == ['ansicht']:
                    e = f'"{o}-{v or ablage.aktuell(o)}-{STAND}"'
                    return s.raus(304, b'') if s.headers.get('If-None-Match') == e else s.raus(200, ablage.ansicht(o, v), kopf={'ETag': e, 'Cache-Control': 'private, no-cache'})
                if r == ['ifc']:
                    v = int(v or ablage.aktuell(o))
                    with open(ablage.pfad(o, v), 'rb') as h: return s.raus(200, h.read(), 'application/x-step', {'Content-Disposition': f'attachment; filename="Hausmodell_v{v}.ifc"'})
                if len(r) == 2 and r[0] == 'bauteile': return s.raus(200, ablage.modell(o, v).bauteil(r[1]))
                if r == ['aenderungen']:
                    if not (q.get('von', '').isdigit() and q.get('bis', '').isdigit()): raise Fehler('von und bis angeben')
                    return s.raus(200, vergleich(ablage.modell(o, q['von']), ablage.modell(o, q['bis'])))
                if len(r) == 2 and r[0] == 'plan':
                    n, typ, d = ifc_plan.ausgeben(ablage.modell(o, v), r[1], q, int(v or ablage.aktuell(o)))
                    k = dict(CSP) if 'svg' in typ else {}
                    if q.get('laden') == '1': k['Content-Disposition'] = "attachment; filename*=UTF-8''" + quote(n)
                    return s.raus(200, d.encode('utf-8'), typ, k)
            if s.command == 'POST':
                if r == ['befehle']:
                    d = s.json_(roh); l, falsch = [], {}
                    if not isinstance(d.get('befehle') or [], list): raise Fehler('befehle muss eine Liste sein')
                    l += d.get('befehle') or []; pruefen = bool(d.get('pruefen'))
                    for z in str(d.get('text') or '').splitlines():
                        if not z.strip() or z.strip().startswith('#'): continue
                        try: l.append(aus_text(z))
                        except Fehler as e:
                            if not pruefen: e.daten['befehl_nr'] = len(l) + 1; raise
                            falsch[len(l)] = str(e); l.append(dict(befehl='-'))
                    if len(l) > 500: raise Fehler('Höchstens 500 Einträge auf einmal')
                    a = ablage.befehle(o, d.get('basis'), l, wer, d.get('was'), nur_pruefen=pruefen)
                    for i, x in falsch.items(): a['vorschau'][i].update(fehler=x, moeglich=None)
                    return s.raus(200, a)
                if r == ['import']:
                    if not q.get('basis', '').isdigit(): raise Fehler('Basisversion fehlt', 428, aktuell=ablage.aktuell(o))
                    return s.raus(200, ablage.importieren(o, roh, q['basis'], wer, q.get('pruefen') == '1'))
                if r == ['wiederherstellen']:
                    d = s.json_(roh)
                    if not str(d.get('version', '')).isdigit(): raise Fehler('Version fehlt')
                    return s.raus(200, ablage.wiederherstellen(o, d.get('basis'), int(d['version']), wer))
            raise Fehler('Unbekannte Adresse', 404)
        do_GET = do_POST = do_PUT = tun
    return H

if __name__ == '__main__':
    tok = os.environ.get('IFC_TOKEN') or None
    if tok and len(tok) < 24: sys.exit('IFC_TOKEN ist kürzer als 24 Zeichen')
    daten = os.environ.get('IFC_DATEN', './daten'); ab = Ablage(os.path.join(daten, 'objekte')); port = int(os.environ.get('IFC_PORT', '8096'))
    an = Anmeldung(StromApi(os.environ.get('STROM_API', 'http://127.0.0.1:8088/api')), os.path.join(daten, 'sitzungen.json'))
    print(f'IFC-Dienst {STAND} auf 127.0.0.1:{port}', flush=True); ThreadingHTTPServer(('127.0.0.1', port), mache_dienst(ab, tok, an)).serve_forever()
