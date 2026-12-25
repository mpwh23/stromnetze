# -*- coding: utf-8 -*-
"""Anmeldung fuer den IFC-Dienst.

Passwoerter und Objektrechte bleiben in der Stromnetze-API: Der Dienst fragt sie dort nach und gibt selbst nur eine Sitzung aus.
Sitzungen liegen nur als Pruefsumme auf der Platte."""
import hashlib, ipaddress, json, os, re, secrets, threading, time, urllib.error, urllib.parse, urllib.request
from ifc_kern import Fehler

DAUER = 14 * 86400
KEKS = 'strom_ifc'

def _adr(t):
    try: a = ipaddress.ip_address(str(t).strip().split('%')[0])
    except ValueError: return None
    return getattr(a, 'ipv4_mapped', None) or a

def im_heimnetz(von, server='', weiter=()):
    """Kommt der Aufruf aus dem Heimnetz? Private Adressen, bei IPv6 auch dasselbe /64 wie der Server.
    weiter = Adressen aus X-Forwarded-For und aehnlichen Koepfen; eine fremde darin genuegt fuer nein."""
    s = _adr(server) if server else None
    def nah(t):
        a = _adr(t)
        if a is None: return False
        if a.is_loopback or a.is_link_local or (a.is_private and not a.is_unspecified): return True
        return bool(s and a.version == s.version == 6 and int(a) >> 64 == int(s) >> 64)
    return all(nah(t) for t in [von, *[w for w in weiter if str(w).strip()]])

class StromApi:
    """Zugriff auf die vorhandene API (nur auf demselben Rechner)"""
    def __init__(s, basis): s.basis = basis.rstrip('/')
    def _ruf(s, pfad, daten=None):
        r = urllib.request.Request(s.basis + pfad, data=None if daten is None else json.dumps(daten).encode(), headers={'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(r, timeout=10) as x: return x.status, json.loads(x.read() or b'null')
        except urllib.error.HTTPError as e: e.read(); return e.code, None
        except (OSError, ValueError): raise Fehler('Die Stromnetze-API antwortet nicht', 502)
    def anmelden(s, nutzer, passwort):
        c, d = s._ruf('/users/login', dict(userId=nutzer, password=passwort))
        if c >= 500: raise Fehler('Die Stromnetze-API meldet einen Fehler', 502)
        return d if c == 200 and isinstance(d, dict) and d.get('id') else None
    def objekte(s, nutzer):
        c, d = s._ruf('/objects?userId=' + urllib.parse.quote(nutzer))
        if c != 200: raise Fehler('Objektliste nicht lesbar', 502)
        return {str(o['id']): o.get('name') for o in d or []}

class Anmeldung:
    def __init__(s, api, datei, uhr=time.time):
        s.api, s.datei, s.uhr = api, datei, uhr; s._g = threading.Lock(); s._fehl = {}; s._rechte = {}; s._s = {}
        if os.path.isfile(datei):
            try:
                with open(datei, encoding='utf-8') as h: s._s = {k: v for k, v in json.load(h).items() if v['bis'] > uhr()}
            except (ValueError, KeyError, TypeError): s._s = {}
    @staticmethod
    def _h(t): return hashlib.sha256(t.encode()).hexdigest()
    def _sichern(s):
        t = s.datei + '.tmp'
        with os.fdopen(os.open(t, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'w', encoding='utf-8') as h: json.dump(s._s, h)
        os.replace(t, s.datei)
    def _bremse(s, k):
        j = s.uhr(); l = [t for t in s._fehl.get(k, []) if j - t < 300]; s._fehl[k] = l
        if len(s._fehl) > 5000: s._fehl = {a: b for a, b in s._fehl.items() if b and j - b[-1] < 300}
        return len(l)
    def anmelden(s, nutzer, passwort, von='?', intern=False):
        """Konten ohne Passwort (so in der App angelegt) kommen nur aus dem Heimnetz herein."""
        nutzer = str(nutzer or '').strip(); passwort = str(passwort or '')
        if not re.fullmatch(r'[A-Za-z0-9-]{1,64}', nutzer): raise Fehler('Nutzer fehlt')
        with s._g:
            if s._bremse('n:' + nutzer) >= 6 or s._bremse('a:' + von) >= 20: raise Fehler('Zu viele Fehlversuche. Bitte fünf Minuten warten.', 429)
        d = s.api.anmelden(nutzer, passwort)
        if not d:
            if not passwort: raise Fehler('Bitte das Passwort eingeben', 401)
            with s._g:
                for k in ('n:' + nutzer, 'a:' + von): s._fehl.setdefault(k, []).append(s.uhr())
            raise Fehler('Passwort stimmt nicht', 401)
        # Die API laesst Konten ohne Passwort mit jeder Eingabe herein: daran sind sie zu erkennen
        offen = bool(s.api.anmelden(nutzer, secrets.token_urlsafe(24)))
        if offen and not intern: raise Fehler('Dieses Konto hat kein Passwort. Das Hausmodell ist damit nur im Heimnetz erreichbar.', 403)
        t = secrets.token_urlsafe(32)
        with s._g:
            j = s.uhr(); s._s = {k: v for k, v in s._s.items() if v['bis'] > j}
            s._s[s._h(t)] = dict(id=str(d['id']), name=str(d.get('name') or ''), bis=j + DAUER, offen=offen); s._fehl.pop('n:' + nutzer, None); s._sichern()
        return t, dict(id=str(d['id']), name=str(d.get('name') or ''))
    def wer(s, t):
        v = s._s.get(s._h(t)) if t else None
        return v if v and v['bis'] > s.uhr() else None
    def abmelden(s, t):
        with s._g:
            if t and s._s.pop(s._h(t), None): s._sichern()
    def darf(s, nutzer, objekt):
        """Objektrechte 30 s merken, damit nicht jeder Aufruf nachfragt"""
        z, o = s._rechte.get(nutzer, (0, {}))
        if s.uhr() - z > 30 or objekt not in o:
            o = s.api.objekte(nutzer); s._rechte[nutzer] = (s.uhr(), o)
        return objekt in o
    def namen(s, nutzer): o = s.api.objekte(nutzer); s._rechte[nutzer] = (s.uhr(), o); return dict(o)
