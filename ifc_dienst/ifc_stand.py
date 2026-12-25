# -*- coding: utf-8 -*-
"""STROM186: Baustaende. Ein Modell zeigt das Haus zu verschiedenen Zeiten: gebaute Staende der Reihe nach, geplante als Varianten auf dem heutigen Stand.

Im IFC: IfcGroup mit ObjectType BAUSTAND und Strom_Baustand (Jahr, Geplant, Reihe). Am Bauteil Strom_Bauzeit: Ab (Stand, in dem es
entsteht), Bis (gebauter Stand, in dem es verschwindet), Abbruch (geplante Staende, in denen es wegfaellt, durch Komma getrennt).
Ohne Angabe gilt ein Bauteil als immer vorhanden. Waende mit Nur_Ansicht zaehlen bei der Raumberechnung nicht mit."""
import collections, math, re
import ifcopenshell, ifcopenshell.api
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from shapely.geometry import LineString, Polygon
from ifc_bau import WANDART, _fehler, _zahl, stock_von

api = ifcopenshell.api.run
BZ = 'Strom_Bauzeit'
LOESCHEN = ('objekt_loeschen', 'einbau_loeschen', 'wand_loeschen', 'oeffnung_loeschen', 'bauteil_loeschen', 'netz_loeschen', 'dach_loeschen')
# betreffen immer das ganze Modell und gehen deshalb nur im aktuellen Stand
UEBERALL = ('oeffnung_anlegen', 'oeffnung_aendern', 'oeffnung_verschieben', 'wand_verschieben', 'wand_dicke', 'wand_ende', 'wand_hoehe', 'bauteil_mass', 'bauteil_schieben', 'einbau_mass', 'modell_schieben', 'modell_loeschen', 'raum_aendern', 'objekttyp_aendern', 'netz_abnehmen')


class Stand:
    STAND = ('baustand_anlegen', 'baustand_aendern', 'baustand_loeschen', 'baustand_setzen', 'baustaende_vorschlagen', 'baustand_ausfuehren')

    # ---- lesen
    def _bsp(s, g): return {k: v for k, v in (U.get_pset(g, 'Strom_Baustand') or {}).items() if k != 'id'}
    def _bs(s):
        """Gebaute Staende der Reihe nach, danach geplante"""
        l = [g for g in s.f.by_type('IfcGroup') if g.is_a() == 'IfcGroup' and g.ObjectType == 'BAUSTAND']
        def key(g): p = s._bsp(g); return bool(p.get('Geplant')), p.get('Jahr') or 9999, p.get('Reihe') or 0, g.Name or ''
        return sorted(l, key=key)
    def _baustand(s, w):
        g = next((g for g in s._bs() if w and w in (g.GlobalId, g.Name)), None)
        if not g: raise _fehler('Diesen Baustand gibt es nicht')
        return g
    def _bz(s, e): return {k: v for k, v in (U.get_pset(e, BZ) or {}).items() if k != 'id'}
    def _zeiten(s):
        aus = {}; da = {g.GlobalId for g in s._bs()}
        if not da: return aus
        for e in (*s.f.by_type('IfcElement'), *s.f.by_type('IfcSpace')):
            p = s._bz(e); q = {}
            if p.get('Ab') in da: q['ab'] = p['Ab']
            if p.get('Bis') in da: q['bis'] = p['Bis']
            ab = [x for x in str(p.get('Abbruch') or '').split(',') if x in da]
            if ab: q['abbruch'] = ab
            if q: aus[e.GlobalId] = q
        return aus
    def _standliste(s):
        z = s._zeiten(); return [dict(guid=g.GlobalId, name=g.Name, jahr=p.get('Jahr'), geplant=bool(p.get('Geplant')), notiz=p.get('Notiz') or '', neu=sum(q.get('ab') == g.GlobalId for q in z.values()), weg=sum(q.get('bis') == g.GlobalId or g.GlobalId in q.get('abbruch', ()) for q in z.values())) for g in s._bs() for p in (s._bsp(g),)]
    def _da(s, wann=None):
        """Funktion: Gibt es dieses Bauteil in diesem Stand? wann leer = heute (letzter gebauter Stand)"""
        l = s._bs(); gebaut = [g.GlobalId for g in l if not s._bsp(g).get('Geplant')]; plan = {g.GlobalId for g in l} - set(gebaut); z = s._zeiten(); nr = {g: i for i, g in enumerate(gebaut)}
        i = nr.get(wann, len(gebaut) - 1) if wann else len(gebaut) - 1
        def da(g):
            q = z.get(g)
            if not q: return True
            if wann in plan and q.get('ab') == wann: return True
            if q.get('ab') in plan or nr.get(q.get('ab'), -1) > i or 'bis' in q and nr.get(q['bis'], 1e9) <= i: return False
            return not (wann in plan and wann in q.get('abbruch', ()))
        return da
    def _nur_ansicht(s, e): return bool(s._bz(e).get('Nur_Ansicht'))

    # ---- Befehle im gewaehlten Stand
    def _im_stand(s, b):
        """b['baustand']: der Befehl gilt nur fuer diesen Stand. Liefert (fertig, Ergebnis)"""
        g = s._baustand(b['baustand']); n = b['befehl']; p = s._bsp(g); plan = bool(p.get('Geplant')); gebaut = [x for x in s._bs() if not s._bsp(x).get('Geplant')]
        if not plan and gebaut and g == gebaut[-1]: return False, None                     # der letzte gebaute Stand ist der heutige
        if n in UEBERALL or n in s.ZEICHNEN and n != 'dach_loeschen': raise _fehler(f'Das ändert das Haus in allen Bauständen. Bitte dafür oben auf „Aktuell“ wechseln. Im Stand „{g.Name}“ lassen sich Wände abbrechen und neu zeichnen, Geräte, Möbel, Auslässe und Leitungen frei ändern.')
        if n == 'wand_anlegen': return True, s._wand_im_stand(b)
        if n in LOESCHEN:
            l = [s.hole(x) for x in (b.get('guids') or [b.get('guid')])]
            if all(s._bz(e).get('Ab') == g.GlobalId for e in l): return False, None         # nur hier vorhanden: wirklich loeschen
            for e in l: s._weg_im_stand(e, g, plan)
            return True, l[0].GlobalId
        if n in ('objekt_aendern', 'einbau_verschieben'):
            e = s.hole(b.get('guid'))
            if s._bz(e).get('Ab') == g.GlobalId or n == 'objekt_aendern' and not any(b.get(k) not in (None, '') for k in ('x', 'y', 'z', 'drehung', 'geschoss', 'definition')): return False, None
            return True, s._kopie_im_stand(e, b, g, plan)
        return False, None
    def _danach(s, g):
        l = [x for x in s._bs() if not s._bsp(x).get('Geplant')]; i = l.index(g); return l[i + 1] if i + 1 < len(l) else None
    def _weg_im_stand(s, e, g, plan):
        if not e.is_a('IfcElement'): raise _fehler('Das lässt sich im Baustand nicht entfernen')
        an = s._an(e.GlobalId) if not e.is_a('IfcFlowSegment') else []; an += [x.RelatedBuildingElement for o in getattr(e, 'HasOpenings', None) or () for x in o.RelatedOpeningElement.HasFillings or ()]      # Tueren und Fenster gehen mit der Wand
        for x in (e, *an):
            p = s._bz(x)
            if p.get('Ab') == g.GlobalId: continue
            if plan: s._pset(x, BZ, dict(Abbruch=','.join(dict.fromkeys([*(y for y in str(p.get('Abbruch') or '').split(',') if y), g.GlobalId]))))
            else: s._pset(x, BZ, dict(Ab=s._danach(g).GlobalId))                              # in einem frueheren Stand entfernen heisst: gab es damals noch nicht
    def _kopie_im_stand(s, e, b, g, plan):
        """Versetzen in einem anderen Stand: das Stueck bleibt heute stehen, im Stand steht eine Kopie am neuen Platz"""
        if b['befehl'] == 'objekt_aendern':
            t = U.get_type(e); d = s._typdef(t) if t else None
            if not d: raise _fehler(f'„{e.Name}“ ist ein eingelesenes Bauteil ohne eigene Form und lässt sich im Baustand nur abbrechen, nicht versetzen.')
            k = s._kasten(e); st = stock_von(e); z0 = float(getattr(st, 'Elevation', 0) or 0); w = lambda a, v: b.get(a) if b.get(a) not in (None, '') else v
            n = s.objekt_anlegen(dict(typ=t.GlobalId, name=w('name', e.Name), geschoss=w('geschoss', st.GlobalId if st else None), x=w('x', k['x']), y=w('y', k['y']), z=w('z', k['z'] - z0), drehung=w('drehung', k['drehung'])))
            if b.get('definition'): s.objekt_aendern(dict(guid=n, definition=b['definition']))
        else:
            p = U.get_pset(e, s.PSET); w = lambda a, v: b.get(a) if b.get(a) not in (None, '') else v; q = dict(typ=p['Typ'], name=e.Name, herkunft=p.get('Herkunft', 'gemessen'), montage=p.get('Montage'), breite=p.get('Breite'), hoch=p.get('Hoch'), tiefe=p.get('Tiefe'))
            if 'Abstand_links' in p: q.update(ort=w('ort', p['Ort']), links=w('links', p['Abstand_links']), hoehe=w('hoehe', p['Hoehe']))
            else: o = PL.get_local_placement(e.ObjectPlacement); q.update(ort=p['Ort'], x=w('x', float(o[0, 3])), y=w('y', float(o[1, 3])))
            n = s.einbau_anlegen(q)
        s._weg_im_stand(e, g, plan); return n
    def _wand_im_stand(s, b):
        """Wand, die es nur in diesem Stand gibt: Quader ohne Einfluss auf die Raeume"""
        st = s._geschoss(b.get('geschoss')); art = str(b.get('art', 'leichtbau')).lower()
        if art not in WANDART: raise _fehler('Wandart unbekannt', moeglich=list(WANDART))
        try: A, B = ([_zahl(q, 'Punkt', -1e3, 1e3) for q in b[k]] for k in ('von', 'nach')); assert len(A) == len(B) == 2
        except (KeyError, TypeError, ValueError, AssertionError): raise _fehler('Anfang und Ende der Wand angeben')
        d = _zahl(b.get('dicke', 0.1), 'dicke', 0.02, 0.6); L = math.dist(A, B)
        if L < .05: raise _fehler('Die Wand ist kürzer als 5 cm')
        W = LineString([A, B]).buffer(d / 2, cap_style=2); r = [q for q in s._stockraeume(st) if q['poly'].intersection(W).area > 1e-4]; hoch = min((float(s.netz(q['ifc'])[0][:, 2].max()) - q['z0'] for q in r), default=s._gw(st)['hoehe']); h = _zahl(b['hoehe'], 'hoehe', 0.1, 12) if b.get('hoehe') else hoch
        w = s._wand_neu(st, Polygon(W.exterior.coords), h, art, str(b.get('name') or '').strip() or None, str(b.get('herkunft', 'plan')), b.get('schluessel')); s._setzen(); s._pset(w, BZ, dict(Nur_Ansicht=True)); return w.GlobalId
    def _neue_im_stand(s, vor, b):
        """Was in einem anderen Stand entsteht, gehoert nur dorthin"""
        g = s._baustand(b['baustand']); plan = bool(s._bsp(g).get('Geplant')); n = None if plan else s._danach(g)
        if not plan and n is None: return
        for e in s.f.by_type('IfcElement'):
            if e.id() in vor or e.is_a('IfcOpeningElement'): continue
            s._pset(e, BZ, dict(Ab=g.GlobalId, **({'Bis': n.GlobalId} if n else {})))

    # ---- Staende verwalten
    def _standangaben(s, b):
        w = {}
        if 'jahr' in b: w['Jahr'] = int(_zahl(b['jahr'], 'jahr', 1000, 2200)) if b['jahr'] not in (None, '') else 0
        if 'geplant' in b: w['Geplant'] = bool(b['geplant'])
        if 'notiz' in b: w['Notiz'] = str(b['notiz'] or '')[:1000]
        return w
    def baustand_anlegen(s, b):
        n = str(b.get('name') or '').strip()[:60]
        if not n: raise _fehler('Der Baustand braucht einen Namen')
        if any((g.Name or '').lower() == n.lower() for g in s._bs()): raise _fehler(f'Einen Baustand „{n}“ gibt es schon', 409)
        g = s._neu('IfcGroup', n, None, b.get('schluessel')); g.ObjectType = 'BAUSTAND'; s._pset(g, 'Strom_Baustand', {'Geplant': False, 'Reihe': len(s._bs()), **s._standangaben(b)}); return g.GlobalId
    def baustand_aendern(s, b):
        g = s._baustand(b.get('guid')); n = str(b.get('name') or '').strip()[:60]
        if n and any((q.Name or '').lower() == n.lower() for q in s._bs() if q != g): raise _fehler(f'Einen Baustand „{n}“ gibt es schon', 409)
        if n: g.Name = n
        if b.get('geplant') is False and s._bsp(g).get('Geplant'): raise _fehler('Ein geplanter Stand wird über „Umbau ist fertig“ zum gebauten Stand')
        w = s._standangaben(b)
        if w: s._pset(g, 'Strom_Baustand', w)
        return g.GlobalId
    def baustand_loeschen(s, b):
        """Stand entfernen. Geplante: was nur dort vorkommt, wird geloescht. Gebaute: die Zuordnung faellt weg."""
        g = s._baustand(b.get('guid')); i = g.GlobalId; plan = bool(s._bsp(g).get('Geplant')); weg = []
        for x, q in s._zeiten().items():
            e = s.f.by_guid(x); p = s._bz(e)
            if q.get('ab') == i:
                if plan: weg.append(x)
                else: s._pset(e, BZ, dict(Ab=''))
            if q.get('bis') == i: s._pset(e, BZ, dict(Bis=''))
            if i in q.get('abbruch', ()): s._pset(e, BZ, dict(Abbruch=','.join(y for y in str(p.get('Abbruch')).split(',') if y != i)))
        s._alleweg(weg); api('group.remove_group', s.f, group=g); return i
    def baustand_setzen(s, b):
        """guids; ab, bis (Stand oder leer); abbruch: {stand: true/false}"""
        l = [s.hole(x) for x in b.get('guids') or []]
        if not l: raise _fehler('Nichts ausgewählt')
        w = {}
        for k, n in (('ab', 'Ab'), ('bis', 'Bis')):
            if k in b: w[n] = s._baustand(b[k]).GlobalId if b[k] else ''
        if w.get('Bis') and s._bsp(s._baustand(w['Bis'])).get('Geplant'): raise _fehler('Der Abbruch in einem geplanten Stand wird dort selbst eingetragen')
        for e in l:
            if not (e.is_a('IfcElement') or e.is_a('IfcSpace')): raise _fehler('Das lässt sich keinem Baustand zuordnen')
            p = s._bz(e); q = dict(w); ab, bis = q.get('Ab', p.get('Ab')), q.get('Bis', p.get('Bis'))
            if ab and bis and not s._bsp(s._baustand(ab)).get('Geplant'):
                r = [x.GlobalId for x in s._bs()]
                if ab in r and bis in r and r.index(bis) <= r.index(ab): raise _fehler(f'„{e.Name}“ kann nicht verschwinden, bevor es gebaut ist')
            for k, an in (b.get('abbruch') or {}).items():
                g = s._baustand(k).GlobalId; z = [y for y in str(q.get('Abbruch', p.get('Abbruch')) or '').split(',') if y and y != g]; q['Abbruch'] = ','.join([*z, g] if an else z)
            if q: s._pset(e, BZ, q)
        return l[0].GlobalId
    def baustaende_vorschlagen(s, b):
        """Staende aus der Angabe Herkunft bilden: Jahreszahlen und 'bauzeitlich'"""
        bau = int(_zahl(b['baujahr'], 'baujahr', 1000, 2200)) if b.get('baujahr') else None; j = collections.defaultdict(list); text = collections.defaultdict(collections.Counter)
        for e in s.f.by_type('IfcElement'):
            t = str((U.get_pset(e, s.P) or {}).get('Herkunft') or ''); m = re.search(r'\b(1[89]\d\d|20\d\d)\b', t)
            if e.is_a('IfcOpeningElement') or s._bz(e).get('Ab'): continue
            if m: j[int(m[1])].append(e); text[int(m[1])][re.sub(r'\s*\(.*?\)', '', t).strip()] += 1
            elif t.lower().startswith('bauzeitlich') and bau: j[bau].append(e)
        if not j: raise _fehler('Im Modell stehen keine Angaben, aus denen sich Baustände ableiten lassen')
        da = {s._bsp(g).get('Jahr'): g for g in s._bs() if not s._bsp(g).get('Geplant')}
        if bau and bau not in da and bau not in j: j[bau] = []
        for jahr in sorted(j):
            n = next((t for t, _ in text[jahr].most_common() if re.fullmatch(r'[A-Za-zÄÖÜäöüß]+ \d{4}', t)), None) or ('Baujahr' if jahr == bau else 'Stand') + f' {jahr}'
            g = da.get(jahr) or s.hole(s.baustand_anlegen(dict(name=n, jahr=jahr)))
            for e in j[jahr]: s._pset(e, BZ, dict(Ab=g.GlobalId))
        return s._bs()[0].GlobalId
    def baustand_ausfuehren(s, b):
        """Umbau ist fertig: geplante Waende werden echte Waende, abgebrochene verschwinden heute und bleiben im frueheren Stand sichtbar"""
        g = s._baustand(b.get('guid')); p = s._bsp(g); i = g.GlobalId
        if not p.get('Geplant'): raise _fehler('Dieser Stand ist schon gebaut')
        jahr = int(_zahl(b.get('jahr') or p.get('Jahr') or 0, 'jahr', 0, 2200)); gebaut = [x for x in s._bs() if not s._bsp(x).get('Geplant')]
        if not jahr: raise _fehler('Bitte das Jahr des Umbaus angeben')
        if any((s._bsp(x).get('Jahr') or 0) > jahr for x in gebaut): raise _fehler('Es gibt schon einen gebauten Stand nach diesem Jahr')
        if not gebaut: gebaut = [s.hole(s.baustand_anlegen(dict(name='Vor dem Umbau', jahr=jahr - 1)))]
        z = s._zeiten(); neu = [s.f.by_guid(x) for x, q in z.items() if q.get('ab') == i]; weg = [s.f.by_guid(x) for x, q in z.items() if i in q.get('abbruch', ())]
        s._pset(g, 'Strom_Baustand', dict(Geplant=False, Jahr=jahr, Reihe=99))
        for e in weg: s._pset(e, BZ, dict(Bis=i, Abbruch=','.join(y for y in str(s._bz(e).get('Abbruch') or '').split(',') if y and y != i)))
        for e in [e for e in weg if e.is_a('IfcWall') and not s._nur_ansicht(e)]: s.wand_loeschen(dict(guid=e.GlobalId), behalten=True)      # Raeume zusammenlegen, Wand fuer frueher behalten
        for e in [e for e in neu if e.is_a('IfcWall') and s._nur_ansicht(e)]:
            st = stock_von(e); u, z0, zo = s._umriss(e); r = u.minimum_rotated_rectangle; c = list(r.exterior.coords); k = [math.dist(c[0], c[1]), math.dist(c[1], c[2])]; m = lambda a, q: [(a[0] + q[0]) / 2, (a[1] + q[1]) / 2]; A, B = (m(c[0], c[3]), m(c[1], c[2])) if k[0] >= k[1] else (m(c[0], c[1]), m(c[2], c[3])); n, h, gu, dick = e.Name, zo - z0, e.GlobalId, min(k); tm = s._zuteil().get(gu)
            s._weg(e); w = s.hole(s.wand_anlegen(dict(geschoss=st.GlobalId, von=A, nach=B, dicke=dick, art='massiv' if dick > .16 else 'leichtbau', name=n, herkunft='gemessen'))); w.GlobalId = gu; s._pset(w, BZ, dict(Ab=i)); w.Name = n
        s._veraendert(); return i
    def stand_ausgeben(s, w):
        """Eigenstaendiges IFC mit dem Haus zu einem Baustand"""
        g = s._baustand(w); n = ifcopenshell.file.from_string(s.f.to_string()); m = type(s)(ifc=n); da = s._da(g.GlobalId)
        m._alleweg([e.GlobalId for e in (*n.by_type('IfcElement'), *n.by_type('IfcSpace')) if not e.is_a('IfcOpeningElement') and not da(e.GlobalId)])
        for q in m._bs(): api('group.remove_group', n, group=q)
        for p in n.by_type('IfcProject'): p.Name = f'{p.Name or "Haus"} – {g.Name}'
        m._leere_beziehungen(); return n.to_string()
