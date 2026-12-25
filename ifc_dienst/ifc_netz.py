# -*- coding: utf-8 -*-
"""STROM185: Netzplan. Knoten sind Bauteile des IFC, Kanten sind Leitungen des IFC.

Was im Netzplan entsteht, steht sofort im IFC, zunaechst ohne Lage: ein Bauteil ohne Platzierung ("zu platzieren") oder eine
Leitung ohne Koerper ("zu verlegen"). Beim Platzieren und Verlegen bekommt genau dieses Bauteil Lage und Koerper, die GUID bleibt.
Angaben dazu im Eigenschaftssatz Strom_Netzplan: Typ, Offen, Art, Von, Nach, Von_An, Nach_An, Lage_<Blatt> (x;y im Plan)."""
import ifcopenshell, ifcopenshell.api
import ifcopenshell.util.element as U
from ifc_bau import _fehler, _zahl

api = ifcopenshell.api.run
NP = 'Strom_Netzplan'
BLAETTER = ('strom', 'wasser', 'gas', 'heizung', 'daten')
LEITER = ('LS', 'FI/LS', 'SICHERUNG')                                            # Geraete, hinter denen ein Stromkreis beginnt
FEST = ('Typ', 'Offen', 'Art', 'Von', 'Nach', 'Von_An', 'Nach_An', 'Objekt')


class Netz:
    NETZ = ('netz_anlegen', 'netz_aendern', 'netz_loeschen', 'netz_lage', 'netz_verbinden', 'netz_platzieren', 'netz_abnehmen', 'netz_verlegen', 'netz_aufnehmen')

    def _np(s, e): return {k: v for k, v in (U.get_pset(e, NP) or {}).items() if k != 'id'}
    def _psetweg(s, e, name):
        for r in list(getattr(e, 'IsDefinedBy', ())):
            if r.is_a('IfcRelDefinesByProperties') and r.RelatingPropertyDefinition.is_a('IfcPropertySet') and r.RelatingPropertyDefinition.Name == name: api('pset.remove_pset', s.f, product=e, pset=r.RelatingPropertyDefinition)
    def _eltern(s, e):
        """Klemme -> Dose, Schutzgeraet -> Verteiler, Anschluss -> Objekt; sonst das Bauteil selbst"""
        while True:
            o = next((r.RelatingObject for r in (*getattr(e, 'Nests', ()), *getattr(e, 'Decomposes', ()))), None)
            if o is None or not o.is_a('IfcElement'): return e
            e = o
    def _kabelpsets(s, e):
        p = U.get_pset(e, s.PSET) or {}
        if p.get('Von') and p.get('Nach'): return p['Von'], p['Nach'], p.get('Typ')
        p = s._np(e); return (p.get('Von'), p.get('Nach'), p.get('Art')) if p.get('Von') else (None, None, None)

    # ---- lesen
    def _netzsicht(s):
        off, kl, kan, lagen = [], [], [], {}
        kreis = lambda e: next((r.RelatingGroup.Name for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup') and r.RelatingGroup.is_a('IfcDistributionCircuit')), None)
        gw = lambda e: next((r.RelatingGroup.ObjectType for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup') and r.RelatingGroup.is_a() == 'IfcDistributionSystem'), None)
        for e in s.f.by_type('IfcElement'):
            p = s._np(e)
            if not p: continue
            la = {}
            for b in BLAETTER:
                try: x, y = str(p['Lage_' + b]).split(';'); la[b] = [float(x), float(y)]
                except (KeyError, ValueError): pass
            if la: lagen[e.GlobalId] = la
            eig = {k: v for k, v in p.items() if k not in FEST and not k.startswith('Lage_')}
            if p.get('Art') == 'klemme': o = s._eltern(e); kl.append({'guid': e.GlobalId, 'name': e.Name, 'plaetze': int(p.get('Plaetze') or 3), 'in': o.GlobalId if o != e else None, 'stromkreis': kreis(e)})
            elif not p.get('Offen'): continue
            elif p.get('Von'): kan.append(dict(guid=e.GlobalId, name=e.Name, art=p.get('Art'), gewerk=gw(e), von=p['Von'], nach=p['Nach'], von_an=p.get('Von_An') or None, nach_an=p.get('Nach_An') or None, eigenschaften=eig, stromkreis=kreis(e)))
            else: t = U.get_type(e) if p.get('Objekt') else None; off.append(dict(guid=e.GlobalId, name=e.Name, typ=p.get('Typ'), objekt=bool(p.get('Objekt')), gewerk=gw(e), typguid=t.GlobalId if t else None, definition=s._typdef(t) if t else None, eigenschaften=eig, stromkreis=kreis(e)))
        return dict(offen=off, klemmen=kl, kanten=kan, lagen=lagen)

    # ---- anlegen
    def _freierplatz(s, v, te):
        g = next(x for x in s.verteiler() if x['guid'] == v.GlobalId)['geraete']
        for r in range(1, 13):
            zu = {i for q in g if int(q['eigenschaften'].get('Reihe', 1)) == r for i in range(int(q['eigenschaften'].get('Platz', 1)), int(q['eigenschaften'].get('Platz', 1)) + int(q['eigenschaften'].get('Breite_TE', 1)))}
            for p in range(1, 14 - te):
                if not zu & set(range(p, p + te)): return r, p
        raise _fehler('In diesem Verteiler ist kein Platz mehr frei')
    def _lagen(s, e, l):
        w = {}
        for b, q in (l or {}).items():
            if b not in BLAETTER or not isinstance(q, (list, tuple)) or len(q) != 2: raise _fehler('Blatt oder Lage im Netzplan ungültig')
            w['Lage_' + b] = f"{_zahl(q[0], 'x', -1e6, 1e6):.0f};{_zahl(q[1], 'y', -1e6, 1e6):.0f}"
        if w: s._pset(e, NP, w)
    def _eig(s, b): return {str(k): v for k, v in (b.get('eigenschaften') or {}).items() if isinstance(v, (str, int, float, bool)) and k not in FEST and not str(k).startswith('Lage_')}
    def netz_anlegen(s, b):
        """art: einbau (typ), objekt (typguid oder definition), klemme (plaetze, in), schutz (typ, in). Lage im Plan: lage={blatt: [x, y]}"""
        from ifc_kern import SCHUTZ, TYPEN, TYPINFO
        from ifc_objekte import OBJEKTART
        art = str(b.get('art') or 'einbau'); name = str(b.get('name') or '').strip()[:80]
        if art == 'schutz':
            v = s.hole(b.get('in')) if b.get('in') else next(iter(s.f.by_type('IfcElectricDistributionBoard')), None)
            if v is None or not v.is_a('IfcElectricDistributionBoard'): raise _fehler('Schutzgeräte gehören in einen Verteiler. Bitte zuerst einen Verteiler anlegen.')
            typ = str(b.get('typ') or 'ls').lower(); te = int(_zahl(b.get('breite_te') or {'fi': 4, 'hauptschalter': 3, 'überspannung': 4}.get(typ, 1), 'breite_te', 1, 12)); r, p = s._freierplatz(v, te)
            if not name:
                n = 1; da = {q['name'] for q in next(x for x in s.verteiler() if x['guid'] == v.GlobalId)['geraete']}; k = {'ls': 'F', 'fi': 'FI ', 'fi/ls': 'FI/LS ', 'sicherung': 'Sicherung ', 'überspannung': 'Überspannungsschutz ', 'hauptschalter': 'Hauptschalter '}.get(typ, typ + ' ')
                while f'{k}{n}' in da: n += 1
                name = f'{k}{n}'
            e = s.hole(s.schutz_anlegen(dict(verteiler=v.GlobalId, art=typ, reihe=r, platz=p, breite_te=te, name=name, eigenschaften=b.get('eigenschaften'), schluessel=b.get('schluessel')))); s._lagen(e, b.get('lage')); return e.GlobalId
        if art == 'klemme':
            d = s.hole(b.get('in')) if b.get('in') else None; n = int(_zahl(b.get('plaetze') or 3, 'plaetze', 2, 12))
            if d is None or not (d.is_a('IfcJunctionBox') or d.is_a('IfcElectricDistributionBoard') or d.is_a('IfcOutlet') or d.is_a('IfcSwitchingDevice')): raise _fehler('Klemmen sitzen in einer Dose oder einem Verteiler. Zieh sie auf eine Abzweigdose, einen Schalter oder einen Verteiler.')
            da = [x for r in d.IsDecomposedBy for x in r.RelatedObjects if x.is_a('IfcCableFitting')]; e = s._neu('IfcCableFitting', name or f'Klemme {len(da) + 1}', 'JUNCTION', b.get('schluessel')); api('aggregate.assign_object', s.f, products=[e], relating_object=d); s._pset(e, NP, dict(s._eig(b), Art='klemme', Plaetze=n)); s._ins_system(e, s._system('EL')); s._lagen(e, b.get('lage')); return e.GlobalId
        if art == 'objekt':
            t = s.hole(b['typguid']) if b.get('typguid') else s.hole(s.objekttyp_anlegen(dict(definition=b.get('definition')))); d = s._typdef(t)
            if not d: raise _fehler('Objekttyp unbekannt')
            kl, pt, _ = OBJEKTART[d['kategorie']]; e = s._neu(kl, name or s._frei_name(d['name']), pt, b.get('schluessel')); api('type.assign_type', s.f, related_objects=[e], relating_type=t, should_map_representations=False); s._pset(e, s.P + '_Objekt', dict(Kategorie=d['kategorie'])); s._pset(e, NP, dict(s._eig(b), Offen=True, Objekt=True))
        elif art == 'einbau':
            typ = str(b.get('typ') or '').lower()
            if typ not in TYPEN: raise _fehler(f'Typ „{typ}“ unbekannt', moeglich=sorted(TYPEN))
            kl, pt, *_, gw = TYPEN[typ]; e = s._neu(kl, name or s._frei_name(TYPINFO[typ][0]), pt, b.get('schluessel')); e.ObjectType = typ; s._pset(e, NP, dict(s._eig(b), Typ=typ, Offen=True)); s._ins_system(e, s._system(str(b.get('gewerk') or gw)))
        else: raise _fehler('Art unbekannt', moeglich=['einbau', 'objekt', 'klemme', 'schutz'])
        s._lagen(e, b.get('lage')); return e.GlobalId
    def netz_aufnehmen(s, b):
        """Mehrere Anlagen auf einmal; spaetere Eintraege duerfen frueher angelegte ueber '#n' nennen"""
        g = []
        def ein(x): return g[int(x[1:])] if isinstance(x, str) and x[:1] == '#' and x[1:].isdigit() and int(x[1:]) < len(g) else x
        for q in (b.get('befehle') or [])[:200]:
            if q.get('befehl') not in ('netz_anlegen', 'netz_verbinden'): raise _fehler('Hier gehen nur Bauteile und Verbindungen')
            g.append(getattr(s, q['befehl'])({k: ein(v) for k, v in q.items()}))
        if not g: raise _fehler('Nichts angegeben')
        return g[0]
    def netz_aendern(s, b):
        """name, eigenschaften, plaetze, in (Klemme oder Schutzgeraet umsetzen)"""
        e = s.hole(b.get('guid')); p = s._np(e); w = s._eig(b)
        if str(b.get('name') or '').strip(): e.Name = str(b['name']).strip()[:80]
        if p.get('Art') == 'klemme':
            if b.get('plaetze'): w['Plaetze'] = int(_zahl(b['plaetze'], 'plaetze', 2, 12))
            if b.get('in'): d = s.hole(b['in']); api('aggregate.assign_object', s.f, products=[e], relating_object=d)
        if w: s._pset(e, s.P + '_Schutz' if e.is_a('IfcProtectiveDevice') else s.PSET if U.get_pset(e, s.PSET) else s.P + '_Objekt' if U.get_pset(e, s.P + '_Objekt') and not p.get('Offen') else NP, w)
        return e.GlobalId
    def netz_lage(s, b):
        """lagen: {guid: {blatt: [x, y]}}"""
        l = b.get('lagen')
        if not isinstance(l, dict) or not l: raise _fehler('Keine Lage angegeben')
        for g, q in l.items(): s._lagen(s.hole(g), q)
        return next(iter(l))

    # ---- verbinden
    def _name(s, e): o = s._eltern(e); return e.Name if o == e else f'{o.Name} {e.Name}'
    def netz_verbinden(s, b):
        """von, nach (Bauteil, Klemme, Schutzgeraet oder Anschluss), art, von_an/nach_an (Name des Anschlusses bei Objekten ohne Lage)"""
        from ifc_kern import LEITUNG
        A, B = s.hole(b.get('von')), s.hole(b.get('nach')); art = str(b.get('art') or 'kabel').lower()
        if A == B: raise _fehler('Anfang und Ende sind gleich')
        if art not in LEITUNG: raise _fehler(f'Leitungsart „{art}“ unbekannt', moeglich=sorted(LEITUNG))
        for x in (A, B):
            if not x.is_a('IfcProduct') or x.is_a('IfcFlowSegment') or not s._technik(x): raise _fehler(f'An „{x.Name}“ lässt sich nichts anschließen')
        for e in s.f.by_type('IfcFlowSegment'):
            v, n, a = s._kabelpsets(e)
            if {v, n} == {A.GlobalId, B.GlobalId} and a == art and not b.get('doppelt') and (s._np(e).get('Von_An'), s._np(e).get('Nach_An')) in ((b.get('von_an'), b.get('nach_an')), (None, None)): raise _fehler('Diese Verbindung gibt es schon', 409, guid=e.GlobalId)
        kl, pt, d, gw = LEITUNG[art]; e = s._neu(kl, str(b.get('name') or f'{s._name(A)} – {s._name(B)}')[:120], pt, b.get('schluessel')); s._pset(e, NP, dict(s._eig(b), Offen=True, Art=art, Von=A.GlobalId, Nach=B.GlobalId, **({'Von_An': str(b['von_an'])} if b.get('von_an') else {}), **({'Nach_An': str(b['nach_an'])} if b.get('nach_an') else {})))
        s._ins_system(e, s._system(str(b.get('gewerk') or gw)))
        if b.get('stromkreis'): s.kreis_zuordnen(dict(guid=e.GlobalId, kreis=b['stromkreis']))
        if art == 'kabel': s._kreise_nachfuehren()
        return e.GlobalId
    def _technik(s, x): return x.is_a('IfcDistributionElement') or x.is_a('IfcDistributionPort') or bool(U.get_pset(x, s.PSET)) or bool(U.get_pset(x, s.P + '_Objekt')) or bool(s._np(x))
    def _kreise_nachfuehren(s):
        """Alles, was hinter genau einem Leitungsschutzschalter haengt, gehoert in dessen Stromkreis"""
        nach = {}; el = {}
        def dazu(g):
            if g not in el:
                try: el[g] = s.f.by_guid(g)
                except Exception: el[g] = None
            return el[g]
        kanten = []
        for e in s.f.by_type('IfcCableSegment'):
            v, n, a = s._kabelpsets(e)
            if a != 'kabel' or dazu(v) is None or dazu(n) is None: continue
            v, n = (s._eltern(el[g]).GlobalId if el[g].is_a('IfcDistributionPort') else g for g in (v, n)); dazu(v); dazu(n); kanten.append(e); nach.setdefault(v, []).append((n, e)); nach.setdefault(n, []).append((v, e))
        typ = lambda x: (U.get_pset(x, s.PSET) or {}).get('Typ') or s._np(x).get('Typ')
        sperre = lambda x: x.is_a('IfcProtectiveDevice') or x.is_a('IfcElectricDistributionBoard') or typ(x) in ('stromzaehler', 'hausanschluss_strom', 'potentialausgleich')
        treffer = {}; wege = {}
        for g in s.f.by_type('IfcProtectiveDevice'):
            if (U.get_pset(g, s.P + '_Schutz') or {}).get('Art') not in LEITER or g.GlobalId not in nach: continue
            offen, da = [g.GlobalId], {g.GlobalId}
            while offen:
                for n, e in nach.get(offen.pop(), ()):
                    if sperre(el[n]): continue
                    wege.setdefault(e, set()).add(g)
                    if n in da: continue
                    da.add(n); offen.append(n); treffer.setdefault(el[n], set()).add(g)
                    o = s._eltern(el[n])
                    if o != el[n] and not sperre(o): treffer.setdefault(o, set()).add(g)
        kr = lambda e: next((r.RelatingGroup for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup') and r.RelatingGroup.is_a('IfcDistributionCircuit')), None)
        for g in {x for q in (treffer, wege) for v in q.values() if len(v) == 1 for x in v}:
            l = [e for q in (treffer, wege) for e, v in q.items() if v == {g}]; k = kr(g)
            if not k:
                da = {kr(e) for e in l} - {None}; da = [x for x in da if not any(o.is_a('IfcProtectiveDevice') for r in x.IsGroupedBy for o in r.RelatedObjects)]
                if len(da) == 1: s._ins_system(g, da[0]); k = da[0]
                else:
                    n = g.Name or 'Stromkreis'; nr = 2
                    while any(x.Name == n for x in s.f.by_type('IfcDistributionCircuit')): n = f'{g.Name} ({nr})'; nr += 1
                    k = s.hole(s.kreis_anlegen(dict(name=n, schutz=g.GlobalId)))
            for e in l:
                if kr(e) != k: s.kreis_zuordnen(dict(guid=e.GlobalId, kreis=k.GlobalId))
    def _netz_aufraeumen(s):
        """Leitungen ohne Koerper verschwinden mit ihrem Ende"""
        for e in s.f.by_type('IfcFlowSegment'):
            p = s._np(e)
            if not p.get('Offen'): continue
            for g in (p.get('Von'), p.get('Nach')):
                try: s.f.by_guid(g)
                except Exception: api('root.remove_product', s.f, product=e); break

    # ---- ins Haus setzen
    def _uebernehmen(s, alt, neu):
        """Lage, Koerper und Angaben von neu auf alt uebertragen; alt behaelt GUID, Name und Verbindungen"""
        c = U.get_container(neu); t = U.get_type(neu); alt.ObjectPlacement, neu.ObjectPlacement = neu.ObjectPlacement, None; alt.Representation, neu.Representation = neu.Representation, None; alt.ObjectType = neu.ObjectType or alt.ObjectType
        for n in (s.PSET, s.P + '_Objekt'):
            p = {k: v for k, v in (U.get_pset(neu, n) or {}).items() if k != 'id'}
            if p: s._pset(alt, n, p)
        for r in list(getattr(neu, 'IsNestedBy', ())): r.RelatingObject = alt
        if c is not None: api('spatial.assign_container', s.f, products=[alt], relating_structure=c)
        if t is not None and U.get_type(alt) != t: api('type.assign_type', s.f, related_objects=[alt], relating_type=t, should_map_representations=False)
        api('root.remove_product', s.f, product=neu); s._veraendert(alt); return alt
    def netz_platzieren(s, b):
        """guid und dieselben Lageangaben wie einbau_anlegen (ort, links, hoehe ...) oder objekt_anlegen (geschoss, x, y, drehung)"""
        e = s.hole(b.get('guid')); p = s._np(e)
        if not p.get('Offen') or p.get('Von'): raise _fehler(f'„{e.Name}“ hat schon einen Platz')
        q = {k: v for k, v in b.items() if k not in ('guid', 'befehl', 'typ', 'definition', 'schluessel', 'stromkreis', 'modell')}; eig = {k: v for k, v in p.items() if k not in FEST and not k.startswith('Lage_')}; q['name'] = b.get('name') or e.Name
        if p.get('Objekt'):
            t = U.get_type(e); s._uebernehmen(e, s.hole(s.objekt_anlegen(dict(q, typ=t.GlobalId)))); an = {x.Name: x.GlobalId for r in e.IsNestedBy for x in r.RelatedObjects} if e.is_a('IfcDistributionElement') else {}
            for k in s.f.by_type('IfcFlowSegment'):
                w = s._np(k)
                for x in ('Von', 'Nach'):
                    if w.get(x) == e.GlobalId and an.get(w.get(x + '_An')): s._pset(k, NP, {x: an[w[x + '_An']], x + '_An': ''})
            if eig: s._pset(e, s.P + '_Objekt', eig)
        else: s._uebernehmen(e, s.hole(s.einbau_anlegen(dict(q, typ=p['Typ'], eigenschaften={**eig, **(b.get('eigenschaften') or {})}))))
        e.Name = q['name']; s._pset(e, NP, dict(Offen=False)); return e.GlobalId
    def netz_abnehmen(s, b):
        """Zurueck nach 'zu platzieren': Lage weg, Bauteil und Verbindungen bleiben im Netzplan"""
        e = s.hole(b.get('guid')); p = U.get_pset(e, s.PSET) or {}; o = U.get_pset(e, s.P + '_Objekt') or {}; t = U.get_type(e)
        if e.is_a('IfcFlowSegment'):
            if not p.get('Von'): raise _fehler('Diese Leitung hat keine festen Enden')
            s._loesen(e); return e.GlobalId
        if not e.ObjectPlacement or not (p.get('Typ') or o and t is not None and s._typdef(t)): raise _fehler('Dieses Bauteil lässt sich nicht aus dem Haus nehmen')
        an = {x.GlobalId: x.Name for r in getattr(e, 'IsNestedBy', ()) for x in r.RelatedObjects}
        for k in s._an(e.GlobalId): s._loesen(k)
        for k in s.f.by_type('IfcFlowSegment'):
            w = s._np(k)
            for x in ('Von', 'Nach'):
                if w.get(x) in an: s._pset(k, NP, {x: e.GlobalId, x + '_An': an[w[x]]})
        for r in list(getattr(e, 'IsNestedBy', ())):
            for x in list(r.RelatedObjects): api('root.remove_product', s.f, product=x)
        eig = {k: v for k, v in (p or o).items() if k not in ('id', 'Typ', 'Ort', 'Raum', 'Abstand_links', 'Hoehe', 'Abstand_Nord', 'Abstand_West', 'Herkunft', 'Erfasst_am', 'Montage', 'Kategorie')}; s._ohne_lage(e); s._psetweg(e, s.PSET); s._pset(e, NP, dict(eig, Offen=True, **(dict(Typ=p['Typ']) if p.get('Typ') else dict(Objekt=True)))); return e.GlobalId
    def _ohne_lage(s, e):
        s._veraendert(e); alt, e.Representation = e.Representation, None; pl, e.ObjectPlacement = e.ObjectPlacement, None
        if alt is not None: s._darstellung_weg(alt)
        if pl is not None and not s.f.get_inverse(pl): U.remove_deep2(s.f, pl)
        if U.get_container(e) is not None: api('spatial.unassign_container', s.f, products=[e])
    def _loesen(s, k):
        """Verlegte Leitung wieder zur Luftlinie machen"""
        p = {a: v for a, v in (U.get_pset(k, s.PSET) or {}).items() if a not in ('id', 'Ort', 'Herkunft', 'Montage', 'Erfasst_am', 'Laenge', 'Weg', 'Raum')}; s._ohne_lage(k); s._psetweg(k, s.PSET); s._pset(k, NP, dict({a: v for a, v in p.items() if a not in ('Typ', 'Von', 'Nach')}, Offen=True, Art=p.get('Typ') or 'kabel', Von=p['Von'], Nach=p['Nach']))
    def _imselben(s, v, n): return s._eltern(v) == s._eltern(n)
    def netz_verlegen(s, b):
        """Leitungen des Netzplans durchs Haus fuehren. guids oder alle, deren Enden beide einen Platz haben. zone, direkt, punkte wie bei verbinden"""
        l = [s.hole(g) for g in b['guids']] if b.get('guids') else [e for e in s.f.by_type('IfcFlowSegment') if s._np(e).get('Offen')]; n = 0; r = None; grund = None
        for e in l:
            p = s._np(e)
            if not p.get('Offen') or not p.get('Von'): continue
            A, B = s.hole(p['Von']), s.hole(p['Nach'])
            if s._imselben(A, B): continue
            if not s._eltern(A).ObjectPlacement or not s._eltern(B).ObjectPlacement: grund = f'„{(A if not s._eltern(A).ObjectPlacement else B).Name}“ hat noch keinen Platz im Haus'; continue
            eig = {k: v for k, v in p.items() if k not in FEST and not k.startswith('Lage_') and k not in ('Durchmesser', 'Zone')}
            neu = s.hole(s.verbinden(dict(von=p['Von'], nach=p['Nach'], art=p['Art'], name=e.Name, eigenschaften=eig, durchmesser=p.get('Durchmesser'), _ohne=e, zone=b.get('zone') or p.get('Zone') or .3, direkt=b.get('direkt'), herkunft=b.get('herkunft') or 'vermutet'))); s._uebernehmen(e, neu)
            for k in ('Von', 'Nach', 'Von_An', 'Nach_An', 'Art'): p.pop(k, None)
            s._psetweg(e, NP); n += 1; r = e.GlobalId
        if not n: raise _fehler(grund or 'Es gibt nichts zu verlegen')
        s._kreise_nachfuehren(); return r
    def netz_loeschen(s, b):
        """Bauteil samt Verbindungen oder nur eine Verbindung loeschen, auch wenn es schon im Haus sitzt"""
        for g in b.get('guids') or [b.get('guid')]:
            try: e = s.f.by_guid(g)
            except Exception: continue
            if not s._technik(e): raise _fehler(f'„{e.Name}“ gehört nicht zum Netzplan')
            if not e.is_a('IfcFlowSegment'):
                an = [e.GlobalId, *(x.GlobalId for r in (*getattr(e, 'IsDecomposedBy', ()), *getattr(e, 'IsNestedBy', ())) for x in r.RelatedObjects)]
                for k in [k for k in s.f.by_type('IfcFlowSegment') if set(s._kabelpsets(k)[:2]) & set(an)]: s._veraendert(k); api('root.remove_product', s.f, product=k)
            s._weg(e)
        s._kreise_nachfuehren(); return b.get('guid') or (b.get('guids') or [None])[0]
