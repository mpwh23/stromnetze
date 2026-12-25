# -*- coding: utf-8 -*-
"""STROM186: Datensicherung. Alle Hausmodelle (neueste Version, Fotos, gemerkte Ansichten, Verlauf) in einem ZIP.

Laeuft im Dienst (Knopf in der App) und taeglich ueber strom-sicherung.timer:  python sicherung.py auto <Datenordner>
Nur Standardbibliothek, damit eine Sicherung auch dann geht, wenn am Modelldienst etwas klemmt."""
import datetime, gzip, hashlib, io, json, os, re, sys, tempfile, zipfile

NAME = re.compile(r'(auto|hand|hoch)_\d{8}-\d{6}(_[A-Za-z0-9-]{1,64})?\.zip')
FORMAT = 'strom-sicherung'

def _ordner(daten): o = os.path.join(daten, 'sicherungen'); os.makedirs(o, mode=0o700, exist_ok=True); return o
def _objekte(wurzel): return sorted(d for d in (os.listdir(wurzel) if os.path.isdir(wurzel) else ()) if os.path.isfile(os.path.join(wurzel, d, 'verlauf.jsonl')))
def _verlauf(p):
    with open(os.path.join(p, 'verlauf.jsonl'), encoding='utf-8') as h: return [json.loads(z) for z in h if z.strip()]
def _name(p, sonst='', datei='name.txt'):
    try:
        with open(os.path.join(p, datei), encoding='utf-8') as h: return h.read().strip()[:120] or sonst
    except OSError: return sonst
def _ifc(p, v):
    q = os.path.join(p, f'v{v:06d}.ifc')
    if os.path.isfile(q):
        with open(q, 'rb') as h: return h.read()
    with gzip.open(q + '.gz', 'rb') as h: return h.read()
def _sauber(n): return re.sub(r'[^0-9A-Za-zÄÖÜäöüß ._-]', '', n).strip(' .')[:60] or 'Projekt'

def packen(wurzel, objekte=None, namen=None, zeichnungen=None):
    """ZIP als Bytes. zeichnungen: {id: Projektdatei} fuer Objekte, die noch kein IFC haben"""
    namen = namen or {}; b = io.BytesIO(); inhalt = []; belegt = set()
    def ordner(n):
        n = _sauber(n); m = n; i = 2
        while m.lower() in belegt: m = f'{n} ({i})'; i += 1
        belegt.add(m.lower()); return m
    with zipfile.ZipFile(b, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for o in _objekte(wurzel) if objekte is None else [x for x in objekte if x in set(_objekte(wurzel))]:
            p = os.path.join(wurzel, o); l = _verlauf(p); v = l[-1]['version']; n = namen.get(o) or _name(p, f'Projekt {o[:8]}'); d = ordner(n); fotos = 0
            z.writestr(f'{d}/Hausmodell.ifc', _ifc(p, v)); z.writestr(f'{d}/verlauf.txt', '\n'.join(f"V{e['version']}  {e['zeit']}  {e['wer']}: {e['was']}" for e in l))
            a = os.path.join(p, 'ansichten.json')
            if os.path.isfile(a): z.write(a, f'{d}/ansichten.json')
            f = os.path.join(p, 'fotos')
            for x in sorted(os.listdir(f)) if os.path.isdir(f) else ():
                if x.endswith(('.jpg', '.png', '.webp')): z.write(os.path.join(f, x), f'{d}/fotos/{x}', zipfile.ZIP_STORED); fotos += 1
            inhalt.append(dict(id=o, name=n, ordner=d, art='ifc', version=v, zeit=l[-1]['zeit'], fotos=fotos, besitzer=_name(p, datei='besitzer.txt') or None))
        for o, x in (zeichnungen or {}).items():
            n = namen.get(o) or o; d = ordner(n); z.writestr(f'{d}/Zeichnung.strom.json', json.dumps(x, ensure_ascii=False)); inhalt.append(dict(id=o, name=n, ordner=d, art='zeichnung', version=None, zeit=None, fotos=0))
        kennung = hashlib.sha256(json.dumps([(x['id'], x['version'], x['fotos'], x['name']) for x in inhalt]).encode()).hexdigest()[:16]
        z.writestr('inhalt.json', json.dumps(dict(format=FORMAT, version=1, zeit=datetime.datetime.now().astimezone().isoformat(timespec='seconds'), kennung=kennung, objekte=inhalt), ensure_ascii=False, indent=1))
        z.writestr('LIESMICH.txt', 'Sicherung der Stromnetze-App. Je Projekt ein Ordner mit Hausmodell.ifc, Fotos und Verlauf.\nZurueckspielen: in der App unter Nutzer & Objekt, Sicherungen. Vorhandene Projekte bleiben dabei unveraendert.\nDie IFC-Dateien lassen sich auch mit jedem anderen IFC-Programm oeffnen.\n')
    return b.getvalue()
def lesen(datei):
    """inhalt.json einer Sicherung (Pfad oder Bytes)"""
    with zipfile.ZipFile(io.BytesIO(datei) if isinstance(datei, bytes) else datei) as z:
        if sum(i.file_size for i in z.infolist()) > 4 << 30: raise ValueError('zu gross')
        d = json.loads(z.read('inhalt.json'))
    if d.get('format') != FORMAT: raise ValueError('kein Format der App')
    return d
def einzeln(datei, objekt):
    """Ein Projekt aus einer Sicherung: (art, Bytes). IFC-Projekte als ZIP, wie es der Import versteht"""
    x = next((q for q in lesen(datei)['objekte'] if q['id'] == objekt), None)
    if not x: raise KeyError(objekt)
    with zipfile.ZipFile(datei) as z:
        if x['art'] == 'zeichnung': return 'zeichnung', x, z.read(f"{x['ordner']}/Zeichnung.strom.json")
        b = io.BytesIO()
        with zipfile.ZipFile(b, 'w', zipfile.ZIP_STORED) as n:
            for i in z.infolist():
                if i.filename.startswith(x['ordner'] + '/') and not i.is_dir(): n.writestr(i.filename[len(x['ordner']) + 1:], z.read(i))
        return 'ifc', x, b.getvalue()
def teil(datei, ids):
    """Dieselbe Sicherung, aber nur mit diesen Projekten"""
    d = lesen(datei); d['objekte'] = [x for x in d['objekte'] if x['id'] in ids]; ordner = tuple(x['ordner'] + '/' for x in d['objekte']); b = io.BytesIO()
    with zipfile.ZipFile(datei) as z, zipfile.ZipFile(b, 'w', zipfile.ZIP_DEFLATED) as n:
        for i in z.infolist():
            if ordner and i.filename.startswith(ordner) or i.filename == 'LIESMICH.txt': n.writestr(i.filename, z.read(i))
        n.writestr('inhalt.json', json.dumps(d, ensure_ascii=False, indent=1))
    return b.getvalue()
def ablegen(daten, b, art, nutzer=''):
    o = _ordner(daten); n = f"{art}_{datetime.datetime.now():%Y%m%d-%H%M%S}{'_' + nutzer if nutzer else ''}.zip"; fd, t = tempfile.mkstemp(dir=o, suffix='.tmp')
    try:
        with os.fdopen(fd, 'wb') as h: h.write(b); h.flush(); os.fsync(h.fileno())
        lesen(t); os.replace(t, os.path.join(o, n))                              # erst pruefen, dann gueltig machen
    finally:
        if os.path.exists(t): os.unlink(t)
    return n
def liste(daten):
    o = _ordner(daten); aus = []
    for n in sorted((x for x in os.listdir(o) if NAME.fullmatch(x)), key=lambda x: x.split('_')[1], reverse=True):
        try: d = lesen(os.path.join(o, n))
        except (OSError, ValueError, KeyError, zipfile.BadZipFile): continue
        t = n[:-4].split('_'); aus.append(dict(datei=n, art=t[0], nutzer='_'.join(t[2:]), zeit=d['zeit'], groesse=os.path.getsize(os.path.join(o, n)), kennung=d.get('kennung'), objekte=d['objekte']))
    return aus
def aufraeumen(daten, tage=14, wochen=8, monate=12, hand=20):
    """Automatische: 14 Tage, 8 Wochen, 12 Monate je eine; von Hand angelegte und hochgeladene: die letzten 20"""
    o = _ordner(daten); alle = sorted((x for x in os.listdir(o) if NAME.fullmatch(x)), key=lambda x: x.split('_')[1], reverse=True); auto = [x for x in alle if x.startswith('auto_')]; bleibt = set([x for x in alle if not x.startswith('auto_')][:hand])
    for anzahl, form in ((tage, '%Y-%m-%d'), (wochen, '%G-%V'), (monate, '%Y-%m')):
        da = []
        for x in auto:
            k = datetime.datetime.strptime(x.split('_')[1].split('.')[0], '%Y%m%d-%H%M%S').strftime(form)
            if k not in da and len(da) < anzahl: da.append(k); bleibt.add(x)
    for x in alle:
        if x not in bleibt: os.unlink(os.path.join(o, x))
def automatisch(daten):
    wurzel = os.path.join(daten, 'objekte'); b = packen(wurzel); d = lesen(b); vor = next((x for x in liste(daten) if x['art'] == 'auto'), None)
    if not d['objekte']: return 'Keine Projekte vorhanden.', None
    if vor and vor['kennung'] == d['kennung']: return f"Seit {vor['zeit']} hat sich nichts geaendert.", vor['datei']
    n = ablegen(daten, b, 'auto'); aufraeumen(daten); return f"{n}: {len(d['objekte'])} Projekte, {len(b) / 1e6:.1f} MB", n

if __name__ == '__main__':
    if len(sys.argv) != 3 or sys.argv[1] != 'auto': sys.exit('Aufruf: sicherung.py auto <Datenordner>')
    os.umask(0o077); print(automatisch(sys.argv[2])[0])
