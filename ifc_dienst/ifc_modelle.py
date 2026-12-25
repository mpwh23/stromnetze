# -*- coding: utf-8 -*-
"""STROM185: Teilmodelle. Ein Objekt hat einen gemeinsamen Arbeitsstand; jedes Bauteil gehoert zu genau einem Teilmodell
(Haus, Einrichtung, weitere). Jedes Teilmodell laesst sich als eigenes IFC laden, austauschen, verschieben, sperren und ausgeben.

Im IFC steht die Zuordnung als IfcGroup mit ObjectType TEILMODELL. Was in keiner Gruppe ist, gehoert zum Haus."""
import math
import ifcopenshell, ifcopenshell.api, ifcopenshell.guid
import ifcopenshell.util.element as U
import ifcopenshell.util.placement as PL
import numpy as np
from ifc_bau import _fehler, _zahl, stock_von

api = ifcopenshell.api.run
FARBE = ('#c2783c', '#2f7fb8', '#7a5cc0', '#3f9a5b', '#b8476a', '#8a7a2f')
VORGABE = ('moebel', 'elektro')
ANGABEN = ('bau', 'auslaesse', 'leitungen', 'moebel', 'elektro', 'sanitaer', 'heizung', 'speicher', 'solar', 'lueftung', 'aussen', 'sonstiges')
FREI = ('punkt_', 'foto_', 'notiz_', 'annahme_', 'aufnahme_', 'modell_', 'verbinden', 'netz_', 'kreis_')      # beziehen sich auf Bauteile, aendern sie aber nicht


class Modelle:
    MODELLE = ('modell_anlegen', 'modell_aendern', 'modell_loeschen', 'modell_zuordnen', 'modell_schieben')

    def _tm(s): return [g for g in s.f.by_type('IfcGroup') if g.is_a() == 'IfcGroup' and g.ObjectType == 'TEILMODELL']
    def _tmp(s, g): return {k: v for k, v in (U.get_pset(g, 'Strom_Teilmodell') or {}).items() if k != 'id'}
    def _tminhalt(s, g): return [o for r in g.IsGroupedBy for o in r.RelatedObjects]
    def _zuteil(s): return {o.GlobalId: g.GlobalId for g in s._tm() for o in s._tminhalt(g)}
    def _modell(s, w):
        if w in (None, '', 'haus'): return None
        g = next((g for g in s._tm() if w in (g.GlobalId, g.Name)), None)
        if not g: raise _fehler('Dieses Teilmodell gibt es nicht')
        return g
    def _hauspset(s):
        q = s.f.by_type('IfcBuilding') or s.f.by_type('IfcProject'); return q[0], {k: v for k, v in (U.get_pset(q[0], 'Strom_Teilmodell') or {}).items() if k != 'id'}
    def _modellliste(s):
        _, h = s._hauspset(); z = s._zuteil(); n = {}
        for g in z.values(): n[g] = n.get(g, 0) + 1
        alle = sum(1 for e in s.f.by_type('IfcElement') if not e.is_a('IfcOpeningElement') and not getattr(e, 'Decomposes', ()))
        return [dict(guid='haus', name=h.get('Name') or 'Haus', farbe=h.get('Farbe') or '#64748b', gesperrt=bool(h.get('Gesperrt')), nimmt=[], anzahl=alle - len(z), quelle=None)] + [
            dict(guid=g.GlobalId, name=g.Name, farbe=p.get('Farbe') or FARBE[i % len(FARBE)], gesperrt=bool(p.get('Gesperrt')), nimmt=[x for x in str(p.get('Nimmt') or '').split(',') if x], anzahl=n.get(g.GlobalId, 0), quelle=p.get('Quelle')) for i, g in enumerate(s._tm()) for p in (s._tmp(g),)]

    # ---- Zuordnung neuer Bauteile
    def _sorte(s, e):
        p = U.get_pset(e, s.P + '_Objekt')
        if p and p.get('Kategorie'): return p['Kategorie']
        if e.is_a('IfcFlowSegment'): return 'leitungen'
        if U.get_pset(e, s.PSET) or e.is_a('IfcProtectiveDevice'): return 'auslaesse'
        return 'bau'
    def _neue_zuordnen(s, vor, b):
        neu = [e for e in s.f.by_type('IfcElement') if e.id() not in vor and not e.is_a('IfcOpeningElement') and not getattr(e, 'Decomposes', ()) and not getattr(e, 'FillsVoids', ())]
        if not neu: return
        da = s._zuteil(); tm = s._tm()
        for e in neu:
            if e.GlobalId in da: continue
            if b.get('modell') and s._sorte(e) != 'bau': g = s._modell(b['modell'])
            else:
                k = s._sorte(e); g = next((g for g in tm if k in str(s._tmp(g).get('Nimmt') or '').split(',')), None)
                if g is None and k in VORGABE and not tm: g = s.f.by_guid(s.modell_anlegen(dict(name='Einrichtung', nimmt=list(VORGABE)))); tm = [g]
            if g is None:
                if b.get('modell') == 'haus' and s._hauspset()[1].get('Gesperrt'): raise _fehler('Das Teilmodell „Haus“ ist gesperrt')
                continue
            if s._tmp(g).get('Gesperrt'): raise _fehler(f'Das Teilmodell „{g.Name}“ ist gesperrt')
            api('group.assign_group', s.f, products=[e], group=g)
    def _gesperrt(s, b):
        """Gesperrte Teilmodelle duerfen gesehen und verbunden, aber nicht geaendert werden"""
        n = str(b.get('befehl')); zu = {g.GlobalId: g.Name for g in s._tm() if s._tmp(g).get('Gesperrt')}; h = s._hauspset()[1]; haus = bool(h.get('Gesperrt'))
        if not zu and not haus or n.startswith(FREI): return
        if haus and n in (*s.BAU, *s.ZEICHNEN, 'oeffnung_verschieben', 'raum_aendern') and n != 'verschieben': raise _fehler(f'Das Teilmodell „{h.get("Name") or "Haus"}“ ist gesperrt. Unter „Modelle“ lässt es sich entsperren.')
        z = s._zuteil()
        for w in [b.get('guid'), *(b.get('guids') or [])]:
            if not isinstance(w, str): continue
            if w in z:
                if z[w] in zu: raise _fehler(f'Das Teilmodell „{zu[z[w]]}“ ist gesperrt. Unter „Modelle“ lässt es sich entsperren.')
            elif haus:
                try: e = s.f.by_guid(w)
                except Exception: continue
                if e.is_a('IfcElement') or e.is_a('IfcSpace'): raise _fehler(f'Das Teilmodell „{h.get("Name") or "Haus"}“ ist gesperrt. Unter „Modelle“ lässt es sich entsperren.')

    # ---- Befehle
    def _modellangaben(s, g, b):
        w = {}
        if b.get('farbe'):
            if not (isinstance(b['farbe'], str) and len(b['farbe']) == 7 and b['farbe'][0] == '#' and all(c in '0123456789abcdefABCDEF' for c in b['farbe'][1:])): raise _fehler('Farbe als #rrggbb angeben')
            w['Farbe'] = b['farbe'].lower()
        if 'gesperrt' in b: w['Gesperrt'] = bool(b['gesperrt'])
        if b.get('nimmt') is not None:
            l = [str(x) for x in b['nimmt']]
            if any(x not in ANGABEN for x in l): raise _fehler('Vorgabe unbekannt', moeglich=list(ANGABEN))
            w['Nimmt'] = ','.join(l)
            for q in s._tm():                                                    # jede Sorte landet nur in einem Teilmodell
                if q != g: v = str(s._tmp(q).get('Nimmt') or '').split(','); r = [x for x in v if x and x not in l]; len(r) != len([x for x in v if x]) and s._pset(q, 'Strom_Teilmodell', dict(Nimmt=','.join(r)))
        if b.get('quelle'): w['Quelle'] = str(b['quelle'])[:200]
        return w
    def modell_anlegen(s, b):
        n = str(b.get('name') or '').strip()[:60]
        if not n: raise _fehler('Das Teilmodell braucht einen Namen')
        if n.lower() == 'haus' or any((g.Name or '').lower() == n.lower() for g in s._tm()): raise _fehler(f'Ein Teilmodell „{n}“ gibt es schon', 409)
        i = len(s._tm()); g = s._neu('IfcGroup', n, None, b.get('schluessel')); g.ObjectType = 'TEILMODELL'; s._pset(g, 'Strom_Teilmodell', {'Farbe': FARBE[i % len(FARBE)], 'Nimmt': '', **s._modellangaben(g, b)}); return g.GlobalId
    def modell_aendern(s, b):
        n = str(b.get('name') or '').strip()[:60]
        if b.get('guid') == 'haus':
            e, _ = s._hauspset(); w = s._modellangaben(None, {k: v for k, v in b.items() if k != 'nimmt'})
            if n: w['Name'] = n
            if w: s._pset(e, 'Strom_Teilmodell', w)
            return e.GlobalId
        g = s._modell(b.get('guid'))
        if n and n != g.Name:
            if any((q.Name or '').lower() == n.lower() for q in s._tm() if q != g): raise _fehler(f'Ein Teilmodell „{n}“ gibt es schon', 409)
            g.Name = n
        w = s._modellangaben(g, b)
        if w: s._pset(g, 'Strom_Teilmodell', w)
        return g.GlobalId
    def modell_loeschen(s, b):
        """inhalt=True loescht die Bauteile mit, sonst gehen sie ans Haus"""
        g = s._modell(b.get('guid'))
        if g is None: raise _fehler('Das Haus lässt sich nicht entfernen')
        if b.get('inhalt'): s._leeren(g)
        i = g.GlobalId; api('group.remove_group', s.f, group=g); return i
    def _leeren(s, g, kabel=True):
        l = [e.GlobalId for e in s._tminhalt(g)]; s._alleweg(([q.GlobalId for i in l for q in s._an(i)] if kabel else []) + l)
    def _alleweg(s, l):
        """Loeschen kann weitere Bauteile mitnehmen (Wand mit Tuer), deshalb jedes Mal neu nachsehen"""
        for i in l:
            try: e = s.f.by_guid(i)
            except Exception: continue
            s._weg(e)
        s._leere_beziehungen()
    def _leere_beziehungen(s):
        """Material-, Klassen- und Gruppenbeziehungen, deren letztes Bauteil geloescht wurde"""
        for r in list(s.f.by_type('IfcRelationship')):
            for k in ('RelatedObjects', 'RelatedElements', 'RelatedDefinitions', 'RelatedBuildings'):
                if k in r.get_info(recursive=False) and getattr(r, k) is not None and len(getattr(r, k)) == 0: s.f.remove(r); break
    def modell_zuordnen(s, b):
        """guids einem Teilmodell geben; modell='haus' nimmt sie aus allen Gruppen"""
        g = s._modell(b.get('modell')); l = [s.hole(x) for x in b.get('guids') or []]
        if not l: raise _fehler('Nichts ausgewählt')
        for e in l:
            if not e.is_a('IfcElement') or e.is_a('IfcOpeningElement'): raise _fehler('Räume und Öffnungen gehören immer zum Haus')
            if g is not None and (e.is_a('IfcWall') or getattr(e, 'FillsVoids', ()) or e.is_a('IfcSlab') or e.is_a('IfcRoof')): raise _fehler(f'„{e.Name}“ ist Teil des Hauses und bleibt dort')
            if getattr(e, 'Decomposes', ()): raise _fehler(f'„{e.Name}“ gehört zu einem anderen Bauteil und geht mit diesem mit')
            for q in s._tm():
                if e in s._tminhalt(q): api('group.unassign_group', s.f, products=[e], group=q)
        if g is not None: api('group.assign_group', s.f, products=l, group=g)
        return g.GlobalId if g is not None else 'haus'
    def modell_schieben(s, b):
        """Ganzes Teilmodell ausrichten: dx, dy, dz in m, drehung in Grad um die Mitte seiner Grundflaeche"""
        g = s._modell(b.get('guid'))
        if g is None: raise _fehler('Das Haus bleibt an seinem Platz. Verschiebe die anderen Teilmodelle.')
        l = [e for e in s._tminhalt(g) if e.is_a('IfcProduct')]; d = [_zahl(b.get(k, 0), k, -1000, 1000) for k in ('dx', 'dy', 'dz')]; w = math.radians(_zahl(b.get('drehung', 0), 'drehung', -360, 360))
        if not l: raise _fehler('Das Teilmodell ist leer')
        if not any(d) and not w: raise _fehler('Nichts zu verschieben')
        P = np.concatenate([s.netz(e)[0] for e in l if s.heil(e)] or [np.zeros((1, 3))]); c = (P.min(0) + P.max(0)) / 2; R = np.eye(4); R[:2, :2] = [[math.cos(w), -math.sin(w)], [math.sin(w), math.cos(w)]]; A = np.eye(4); A[:2, 3] = -c[:2]; B = np.eye(4); B[:3, 3] = (c[0] + d[0], c[1] + d[1], d[2]); s._tmbewegen(l, B @ R @ A); return g.GlobalId
    def _tmbewegen(s, l, T):
        teile = []
        def dazu(e):
            if e in teile: return
            teile.append(e)
            for r in (*getattr(e, 'IsDecomposedBy', ()), *getattr(e, 'IsNestedBy', ())):
                for x in r.RelatedObjects: dazu(x)
            for h in getattr(e, 'HasOpenings', ()): dazu(h.RelatedOpeningElement)
        for e in l: dazu(e)
        M = {}
        for e in teile:
            disk = [i for w in (e.Representation.Representations if getattr(e, 'Representation', None) else ()) for i in w.Items if i.is_a('IfcSweptDiskSolid') and i.Directrix.is_a('IfcPolyline')]
            if disk:                                                             # Leitungen tragen Weltpunkte
                for i in disk:
                    for p in i.Directrix.Points: p.Coordinates = tuple(float(x) for x in (T @ np.array([*p.Coordinates, 1.]))[:3])
            elif getattr(e, 'ObjectPlacement', None): M[e] = T @ PL.get_local_placement(e.ObjectPlacement)
        for e, m in M.items(): api('geometry.edit_object_placement', s.f, product=e, matrix=m, should_transform_children=False)
        hoch = sorted(s.f.by_type('IfcBuildingStorey'), key=lambda x: x.Elevation or 0)
        for e in teile: s._veraendert(e)
        if abs(T[2, 3]) > .5:
            for e in l:
                if s.heil(e) and stock_von(e): z = float(s.netz(e)[0][:, 2].min()) + .3; api('spatial.assign_container', s.f, products=[e], relating_structure=next((x for x in reversed(hoch) if (x.Elevation or 0) <= z), hoch[0]))
        for e in l: s._leitungen_nachziehen(e.GlobalId)

    # ---- Getrennt ausgeben
    def teil_ausgeben(s, w):
        """Eigenstaendiges IFC mit einem Teilmodell: gleiche Geschosse, gleiche GUIDs"""
        g = s._modell(w); n = ifcopenshell.file.from_string(s.f.to_string()); m = type(s)(ifc=n); z = s._zuteil(); raus = []
        for e in n.by_type('IfcElement'):
            if e.is_a('IfcOpeningElement') or getattr(e, 'Decomposes', ()): continue
            if (z.get(e.GlobalId) != g.GlobalId) if g is not None else (e.GlobalId in z): raus.append(e.GlobalId)
        m._alleweg(raus)
        if g is not None:
            for e in (*n.by_type('IfcSpace'), *n.by_type('IfcAnnotation')): api('root.remove_product', n, product=e)
            for p in n.by_type('IfcProject'): p.Name = f'{p.Name or "Haus"} – {g.Name}'
        for q in [q for q in m._tm() if g is None or q.GlobalId != g.GlobalId]: api('group.remove_group', n, group=q)
        for q in n.by_type('IfcDistributionSystem'):
            if not q.IsGroupedBy: api('system.remove_system', n, system=q)
        for r in n.by_type('IfcRelServicesBuildings'):
            if r.RelatingSystem is None: n.remove(r)
        for t in n.by_type('IfcTypeProduct'):
            if not U.get_types(t): api('root.remove_product', n, product=t)
        m._leere_beziehungen(); return n.to_string()

    # ---- Fremdes IFC als Teilmodell aufnehmen
    def teil_einlesen(s, q, g, nur=None, T=None):
        """q: Modell der fremden Datei, g: Gruppe. nur: Kategorien (wie in der App). Liefert Zahlen fuer die Meldung."""
        from ifc_objekte import kategorie
        f, h = s.f, q.f; T = np.eye(4) if T is None else T; alt = max((x.id() for x in f), default=0); nativ = f.schema == h.schema; vorhanden = {e.GlobalId for e in f.by_type('IfcRoot')}; unsere = {x.GlobalId: x for x in f.by_type('IfcBuildingStorey')}; namen = {x.Name: x for x in unsere.values()}; hoch = sorted(unsere.values(), key=lambda x: x.Elevation or 0); karte, rel, zahl, weg = {}, {}, {}, 0
        kat = lambda e: 'auslaesse' if U.get_pset(e, q.PSET) and not e.is_a('IfcFlowSegment') and kategorie(e) == 'objekte' else kategorie(e)
        oben = [e for e in h.by_type('IfcElement') if not e.is_a('IfcOpeningElement') and not getattr(e, 'Decomposes', ()) and (nur is None or kat(e) in nur)]; M = {}; far = {}; koerper = {}
        for e in h.by_type('IfcProduct'):
            if e.ObjectPlacement: M[e.GlobalId] = PL.get_local_placement(e.ObjectPlacement)
        for e in oben:
            for x in (e, *(y for r in e.IsDecomposedBy for y in r.RelatedObjects)):
                if x.Representation and q.heil(x): koerper[x.GlobalId] = q.form(x)
        stil = {}
        for y in h.by_type('IfcStyledItem'):
            if y.Item is not None: stil.setdefault(y.Item.id(), []).append(y)
        for r in h.by_type('IfcRoot'):
            if r.OwnerHistory is not None and h.schema == 'IFC4': r.OwnerHistory = None
        for e in h.by_type('IfcProduct'):                                        # Lage wird neu gesetzt, nur der Koerper zaehlt
            e.ObjectPlacement = None
            if e.Representation:
                l = [w for w in e.Representation.Representations if w.RepresentationIdentifier == 'Body'] or [w for w in e.Representation.Representations if w.RepresentationType not in ('Curve2D', 'BoundingBox', 'Annotation2D', 'FootPrint')][:1]
                if l: e.Representation.Representations = l
        def pset(e, n):
            for r in getattr(e, 'IsDefinedBy', ()):
                if not r.is_a('IfcRelDefinesByProperties'): continue
                d = r.RelatingPropertyDefinition
                if not d.is_a('IfcPropertySet'): continue
                if d.id() in rel: k = rel[d.id()]; k.RelatedObjects = (*k.RelatedObjects, n); continue
                p = f.add(d)
                if p.GlobalId in vorhanden: p.GlobalId = ifcopenshell.guid.new()
                if q.P != s.P and (p.Name or '').startswith(q.P): p.Name = s.P + p.Name[len(q.P):]
                rel[d.id()] = f.create_entity('IfcRelDefinesByProperties', GlobalId=ifcopenshell.guid.new(), RelatedObjects=[n], RelatingPropertyDefinition=p)
        def netzform(n, e):
            v, fc, farbe = koerper[e.GlobalId]; m = np.linalg.inv(M[e.GlobalId]); k = (np.c_[v, np.ones(len(v))] @ m.T)[:, :3]
            i = f.createIfcTriangulatedFaceSet(f.createIfcCartesianPointList3D([[float(x) for x in p] for p in k]), None, None, [[int(x) + 1 for x in t] for t in fc], None); n.Representation = f.createIfcProductDefinitionShape(None, None, [f.createIfcShapeRepresentation(s._body(), 'Body', 'Tessellation', [i])]); s._faerben(n, rgb=tuple(farbe[:3]))
        def hinein(e, eltern=None):
            nonlocal weg
            if e.GlobalId in karte: return karte[e.GlobalId]
            rep = e.Representation
            if rep and e.GlobalId not in koerper and not e.is_a('IfcDistributionPort') and not e.is_a('IfcOpeningElement'): weg += 1; e.Representation = None; rep = None
            if nativ:
                n = f.add(e)
                if rep:
                    gefaerbt = False
                    for x in h.traverse(rep):
                        for y in stil.get(x.id(), ()): f.add(y); gefaerbt = True
                    if not gefaerbt and e.GlobalId in koerper: far[n] = tuple(koerper[e.GlobalId][2][:3])
            else:
                n = f.create_entity(e.is_a(), GlobalId=e.GlobalId, Name=e.Name, Description=e.Description)
                for a in ('ObjectType', 'Tag', 'PredefinedType'):
                    try: setattr(n, a, getattr(e, a))
                    except Exception: pass
                if e.GlobalId in koerper: netzform(n, e)
            if n.GlobalId in vorhanden: n.GlobalId = ifcopenshell.guid.new()
            karte[e.GlobalId] = n; vorhanden.add(n.GlobalId)
            if e.GlobalId in M: api('geometry.edit_object_placement', f, product=n, matrix=T @ M[e.GlobalId], should_transform_children=False)
            if nativ:
                pset(e, n); t = U.get_type(e)
                if t is not None:
                    if t.id() not in rel:
                        try: k = f.by_guid(t.GlobalId)
                        except Exception: k = f.add(t)
                        rel[t.id()] = k
                    api('type.assign_type', f, related_objects=[n], relating_type=rel[t.id()], should_map_representations=False)
                kz = next((r.RelatingGroup.ObjectType for r in e.HasAssignments if r.is_a('IfcRelAssignsToGroup') and r.RelatingGroup.is_a() == 'IfcDistributionSystem'), None) if e.is_a('IfcObject') else None
                if kz:
                    try: s._ins_system(n, s._system(kz))
                    except Exception: pass
            else:
                p = {k: v for k, v in (U.get_psets(e, psets_only=True).get(q.PSET) or {}).items() if k != 'id'}
                if p: s._pset(n, s.PSET, p)
            for r in getattr(e, 'IsNestedBy', ()):
                k = [hinein(x) for x in r.RelatedObjects if x.is_a('IfcDistributionPort')]
                if k: f.create_entity('IfcRelNests', GlobalId=ifcopenshell.guid.new(), RelatingObject=n, RelatedObjects=k)
            for r in getattr(e, 'IsDecomposedBy', ()):
                k = [hinein(x) for x in r.RelatedObjects]
                if k: f.create_entity('IfcRelAggregates', GlobalId=ifcopenshell.guid.new(), RelatingObject=n, RelatedObjects=k)
            for r in getattr(e, 'HasOpenings', ()): f.create_entity('IfcRelVoidsElement', GlobalId=ifcopenshell.guid.new(), RelatingBuildingElement=n, RelatedOpeningElement=hinein(r.RelatedOpeningElement))
            return n
        stock = {e.GlobalId: stock_von(e) for e in oben}
        for e in oben:
            zahl[kat(e)] = zahl.get(kat(e), 0) + 1; c = stock[e.GlobalId]; n = hinein(e); z = None
            if n.ObjectPlacement: z = float((T @ np.r_[koerper[e.GlobalId][0].min(0), 1])[2]) if e.GlobalId in koerper else float(PL.get_local_placement(n.ObjectPlacement)[2, 3])
            st = (unsere.get(c.GlobalId) or (namen.get(c.Name) if abs((namen[c.Name].Elevation or 0) - (c.Elevation or 0) - T[2, 3]) < .5 else None) if c is not None and (c.GlobalId in unsere or c.Name in namen) else None) or (next((x for x in reversed(hoch) if (x.Elevation or 0) <= z + .3), hoch[0]) if z is not None else None)
            if st is not None: api('spatial.assign_container', f, products=[n], relating_structure=st)
        for e in h.by_type('IfcRelFillsElement'):
            a, b = karte.get(e.RelatingOpeningElement.GlobalId), karte.get(e.RelatedBuildingElement.GlobalId)
            if a and b: f.create_entity('IfcRelFillsElement', GlobalId=ifcopenshell.guid.new(), RelatingOpeningElement=a, RelatedBuildingElement=b)
        for x in [x for x in f.by_type('IfcShapeRepresentation') if x.id() > alt]: x.ContextOfItems = s._body()
        for x in [x for x in f.by_type('IfcRepresentationContext') if x.id() > alt and x != s._body() and not f.get_inverse(x)]: f.remove(x)
        for n, c in far.items(): s._faerben(n, rgb=c)
        l = [karte[e.GlobalId] for e in oben]
        if not l: raise _fehler('In der Datei ist davon nichts enthalten')
        if g is not None: api('group.assign_group', f, products=l, group=g)
        s._veraendert(); return dict(zahl=zahl, ohne_form=weg)
