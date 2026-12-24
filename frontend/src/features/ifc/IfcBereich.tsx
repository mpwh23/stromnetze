// STROM184_IFC_BEREICH: Rahmen fuer alle Rubriken. Ein IFC, sechs Ansichten: Blueprint, Wanddetail, Objekte, Verteiler, 3D Haus, Modell.
import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react'
import './ifc.css'
import StromIcon from '../../components/StromIcon'
import Blueprint, { type Modus, type PlanGriff } from './Blueprint'
import Wandblatt, { type WandGriff } from './Wandblatt'
import Objekte from './Objekte'
import Verbinden from './Verbinden'
import Punkte, { type NeuerPunkt } from './Punkte'
import Eigenschaften from './Eigenschaften'
import Erfassen from './Erfassen'
import Verteiler from './Verteiler'
import Daten from './Daten'
import { flugTempo, setzeFlugTempo, useUebergang, type Gruppe, type Tempo } from './flug'
import type { Szene } from './Szene'
import Hilfe from './Hilfe'
import { anlegen, befehle, gemerkt, ich, IFC_EREIGNIS, ifcAnmelden, IfcFehler, ifcOhnePasswort, importieren, listeSpeichern, merken, neuesModell, sicht as ladeSicht, stand, typen as ladeTypen, typenMerken, umwandeln, wiederherstellen, type Aenderungen, type Befehl, type Definition, type Punkt, type Sicht, type Sitzung, type Stelle, type Typen } from './api'

const Viewer3D = lazy(() => import('./Viewer3D'))
export type IfcAnsicht = '3d' | 'grundriss' | 'wand' | 'objekte' | 'verteiler' | 'daten'
type Props = { objektId: string; objektName: string; nutzer: { id: string; name: string }; ansicht: IfcAnsicht; onAnsicht: (a: IfcAnsicht) => void; onDa: () => void; klassisch?: () => void; altRaeume: () => Promise<number>; altesProjekt: () => Promise<unknown> }
type Zustand = 'laedt' | 'anmelden' | 'leer' | 'da' | 'weg'

export default function IfcBereich(p: Props) {
  const [zustand, setZustand] = useState<Zustand>('laedt'); const [sitzung, setSitzung] = useState<Sitzung | null>(null); const [a, setA] = useState<Sicht | null>(null); const [t, setT] = useState<Typen | null>(null); const [auswahl, setAuswahl] = useState<string[]>([]); const [eigen, setEigen] = useState(true); const [alt, setAlt] = useState(0)
  const [sperrtext, setSperrtext] = useState(''); const [meldung, setMeldung] = useState<{ t: string; gut: boolean } | null>(null); const [arbeitet, setArbeitet] = useState(false); const [erfassen, setErfassen] = useState<{ s: Stelle | null } | null>(null); const [zeigGuid, setZeigGuid] = useState<{ guid: string[]; nr: number } | null>(null); const [vergleich, setVergleich] = useState<{ von: number; d: Aenderungen } | null>(null)
  const [geschoss, setGeschossRoh] = useState(gemerkt(`geschoss-${p.objektId}`) ?? ''); const [wand, setWand] = useState(gemerkt(`wand-${p.objektId}`) ?? ''); const [zurueck, setZurueck] = useState<number[]>([]); const [vorwaerts, setVorwaerts] = useState<number[]>([]); const [warm, setWarm] = useState(false); const sperre = useRef(false); const aRef = useRef<Sicht | null>(null); aRef.current = a; const lauf = useRef(0); const [einst, setEinst] = useState(false); const [tempo, setTempo] = useState<Tempo>(flugTempo())
  const [hilfe, setHilfe] = useState(false); const [platz, setPlatz] = useState<{ definition: Definition; typ?: string } | null>(null); const [von, setVon] = useState<string | null>(null); const [leitungArt, setLeitungArt] = useState(''); const [kreis, setKreis] = useState(''); const [kasten, setKasten] = useState(false); const [punkteAn, setPunkteAn] = useState(false); const [neuerPunkt, setNeuerPunkt] = useState<NeuerPunkt | null>(null); const [zeigPunkt, setZeigPunkt] = useState<{ p: Punkt; nr: number } | null>(null)
  const szene = useRef<Szene | null>(null); const planGriff = useRef<PlanGriff | null>(null); const wandGriff = useRef<WandGriff | null>(null)
  const planArt = p.ansicht === 'grundriss' || p.ansicht === 'objekte' || (p.ansicht === 'verteiler' && !kasten); const gruppe: Gruppe = p.ansicht === '3d' ? '3d' : p.ansicht === 'wand' ? 'wand' : planArt ? 'plan' : 'andere'; const modus = useRef<Modus>('grundriss'); if (planArt) modus.current = p.ansicht as Modus
  const { schau, blende, abkuerzen } = useUebergang(gruppe, a, geschoss, wand, szene, planGriff, wandGriff); const blendet = useRef(false); blendet.current = Boolean(blende); const warPlan = useRef(false); const warWand = useRef(false); const war3d = useRef(false); if (gruppe === 'plan' || schau === 'plan') warPlan.current = true; if (gruppe === 'wand') warWand.current = true; if (gruppe === '3d' || warm) war3d.current = true
  const fehler = useCallback((x: string) => setMeldung({ t: x, gut: false }), []); const gut = useCallback((x: string) => setMeldung({ t: x, gut: true }), [])
  useEffect(() => { if (!meldung?.gut) return; const x = window.setTimeout(() => setMeldung(null), 2600); return () => window.clearTimeout(x) }, [meldung])
  useEffect(() => { if (zustand !== 'da') return; const x = window.setTimeout(() => setWarm(true), 900); return () => window.clearTimeout(x) }, [zustand])      // 3D vorwaermen, damit der Flug sofort losgeht

  const da = useRef(p.onDa); da.current = p.onDa; const props = useRef(p); props.current = p
  const laden = useCallback(async () => {
    const nr = lauf.current += 1; const ok = () => nr === lauf.current
    try {
      let s: Sitzung | null = null
      try { s = await ich() } catch (e) { if (!(e instanceof IfcFehler && e.code === 401)) throw e }
      if (!s || s.id !== p.nutzer.id) { const g = await ifcOhnePasswort(p.nutzer.id); if (!ok()) return; if (g) { setSperrtext(g === 'passwort' ? '' : g); setZustand('anmelden'); return } s = await ich() }
      if (!ok()) return
      let x: Sicht; const y = await ladeTypen(); typenMerken(y)
      try { x = await ladeSicht(p.objektId) } catch (e) {
        if (!(e instanceof IfcFehler && e.code === 404)) throw e
        const n = await props.current.altRaeume(); if (!ok()) return; setSitzung(s); setT(y); setAlt(n)
        if (n > 0) { setA(null); setZustand('leer'); return }                 // bisherige Zeichnung vorhanden: fragen
        await neuesModell(p.objektId, props.current.objektName).catch((f: unknown) => { if (!(f instanceof IfcFehler && f.code === 409)) throw f }); x = await ladeSicht(p.objektId)      // leere Blueprint: IFC entsteht von selbst
      }
      if (!ok()) return; aRef.current = x; setSitzung(s); setA(x); setT(y); setZustand('da'); da.current(); const alle = new Set([...x.koerper.map((k) => k.guid), ...x.oeffnungen.map((k) => k.guid), ...x.punkte.map((k) => k.guid)]); setAuswahl((l) => l.filter((g) => alle.has(g)))
      setWand((w) => (x.raeume.some((r) => r.waende.some((q) => q.code === w)) ? w : [...(x.raeume.find((r) => Math.abs(r.z0) < 0.5) ?? x.raeume[0])?.waende ?? []].sort((q, r) => r.laenge - q.laenge)[0]?.code ?? ''))
      setGeschossRoh((g) => (x.geschosse.some((q) => q.name === g) ? g : (x.geschosse.find((q) => Math.abs(q.okff) < 0.3) ?? x.geschosse[0])?.name ?? ''))
    } catch (e) { if (!ok()) return; const c = e instanceof IfcFehler ? e.code : -1; if (c === 401) setZustand('anmelden'); else if (aRef.current) fehler((e as Error).message); else { setZustand('weg'); fehler((e as Error).message) } }
  }, [p.objektId, p.nutzer.id, fehler])
  useEffect(() => { setZustand('laedt'); setA(null); aRef.current = null; setAuswahl([]); setZurueck([]); setVorwaerts([]); setErfassen(null); setVergleich(null); setMeldung(null); setPlatz(null); setVon(null); setPunkteAn(false); void laden() }, [laden])
  useEffect(() => { const f = () => { void laden() }; window.addEventListener(IFC_EREIGNIS, f); return () => window.removeEventListener(IFC_EREIGNIS, f) }, [laden])
  // Aenderungen von anderen Geraeten: beim Zurueckkehren nachladen
  useEffect(() => { const f = () => { if (document.visibilityState === 'visible' && aRef.current && !sperre.current) void ladeSicht(aRef.current.objekt).then((x) => { if (aRef.current && x.version !== aRef.current.version && !sperre.current) { setZurueck([]); setVorwaerts([]); void laden() } }, () => undefined) }; document.addEventListener('visibilitychange', f); return () => document.removeEventListener('visibilitychange', f) }, [laden])

  // Zweites Geraet (Handy am Verteiler, Mac am Schreibtisch): alle paar Sekunden nach einer neuen Version fragen
  useEffect(() => { const f = window.setInterval(() => { const a0 = aRef.current; if (document.visibilityState !== 'visible' || !a0 || sperre.current || blendet.current) return; void stand(a0.objekt).then((x) => { const j = aRef.current; if (!j || j.objekt !== a0.objekt || x.version <= j.version || sperre.current || blendet.current) return; setZurueck([]); setVorwaerts([]); void laden().then(() => gut(`${x.wer}: ${x.was}`)) }, () => undefined) }, 5000); return () => window.clearInterval(f) }, [laden, gut])

  /** Alle Aenderungen laufen hier durch: senden, neu laden, Rueckgaengig merken */
  const mache = async (f: (s: Sicht) => Promise<{ ergebnis?: string[]; version?: number; gemischt?: string[] }>, text: string, merkeZurueck = true): Promise<string[] | null> => {
    const s = aRef.current; if (!s || sperre.current) return null; sperre.current = true; setArbeitet(true)
    try { const r = await f(s); if (merkeZurueck) { setZurueck((l) => (r.gemischt && r.version ? [r.version - 1] : [...l, s.version].slice(-60))); setVorwaerts([]) } await laden(); gut(text); return r.ergebnis ?? [] } catch (e) {
      if (e instanceof IfcFehler && e.code === 409 && e.daten.aktuell) { await laden(); setZurueck([]); setVorwaerts([]); fehler('Das Modell wurde inzwischen an anderer Stelle geändert. Der neue Stand ist geladen, bitte noch einmal versuchen.') } else if (e instanceof IfcFehler && e.code === 401) setZustand('anmelden'); else { const nr = e instanceof IfcFehler && typeof e.daten.befehl_nr === 'number' && e.daten.befehl_nr > 1 ? ` (Eintrag ${e.daten.befehl_nr})` : ''; fehler((e as Error).message + nr); const b = e instanceof IfcFehler ? e.daten.bauteil ?? e.daten.einbau : null; if (typeof b === 'string') setAuswahl([b]) } return null
    } finally { sperre.current = false; setArbeitet(false) }
  }
  const befehl = (l: Befehl[], was: string) => mache((s) => befehle(s.objekt, s.version, l, was), was)
  const springe = (stapel: 'zurueck' | 'vor') => { const l = stapel === 'zurueck' ? zurueck : vorwaerts; const z = l[l.length - 1]; const jetzt = aRef.current?.version; if (!z || !jetzt) return; void mache((s) => wiederherstellen(s.objekt, s.version, z).then(() => ({})), stapel === 'zurueck' ? 'Rückgängig gemacht' : 'Wiederholt', false).then((r) => { if (!r) return; if (stapel === 'zurueck') { setZurueck((q) => q.slice(0, -1)); setVorwaerts((q) => [...q, jetzt]) } else { setVorwaerts((q) => q.slice(0, -1)); setZurueck((q) => [...q, jetzt]) } }) }
  useEffect(() => { const k = (e: KeyboardEvent) => { if (!(e.ctrlKey || e.metaKey) || (e.target as HTMLElement)?.closest?.('input,textarea,select')) return; const z = e.key.toLowerCase(); if (z === 'z') { e.preventDefault(); springe(e.shiftKey ? 'vor' : 'zurueck') } else if (z === 'y') { e.preventDefault(); springe('vor') } }; window.addEventListener('keydown', k); return () => window.removeEventListener('keydown', k) })
  const setGeschoss = (g: string) => { merken(`geschoss-${p.objektId}`, g); setGeschossRoh(g) }; const waehleWand = (c: string) => { merken(`wand-${p.objektId}`, c); setWand(c); if (p.ansicht === 'wand') setAuswahl((l) => l.filter((x) => aRef.current?.einbauten.some((e) => e.guid === x && e.eigenschaften.Ort === c))); const g = aRef.current?.raeume.find((r) => r.waende.some((w) => w.code === c))?.geschoss; if (g) setGeschoss(g) }
  const waehle = (g: string[]) => { setAuswahl(g); if (g.length) setEigen(true) }
  const zeig = (g: string[]) => { setAuswahl(g); setZeigGuid({ guid: g, nr: Date.now() }); p.onAnsicht('3d') }
  useEffect(() => {                         // Auswahl beim Wechsel mitnehmen
    if (p.ansicht === 'verteiler') setEigen(false); if (p.ansicht !== 'objekte') setPlatz(null)
    const x = aRef.current; const g = auswahl.length === 1 ? auswahl[0] : ''; if (!x || !g) return; const e = x.einbauten.find((q) => q.guid === g)
    if (planArt) { const n = x.raeume.find((r) => r.code === e?.eigenschaften.Raum || r.guid === g)?.geschoss ?? x.koerper.find((k) => k.guid === g)?.geschoss; if (n) setGeschoss(n) }
    else if (p.ansicht === 'wand') { if (e?.seite) waehleWand(String(e.eigenschaften.Ort)); else { const r = x.raeume.find((q) => q.guid === g) ?? x.raeume.find((q) => q.waende.some((w) => w.oeffnungen.some((o) => o.guid === g))); const w = r?.waende.find((q) => q.oeffnungen.some((o) => o.guid === g)) ?? (r ? [...r.waende].sort((m, n) => n.laenge - m.laenge)[0] : undefined); if (w && r && !r.waende.some((q) => q.code === wand)) waehleWand(w.code) } }
  }, [p.ansicht])
  const zurWand = (c: string) => { if (!a?.einbauten.some((e) => auswahl.includes(e.guid) && e.eigenschaften.Ort === c)) setAuswahl([]); waehleWand(c); p.onAnsicht('wand') }

  if (zustand === 'laedt') return <div className="ifc"><div className="ifc-mitte"><span className="ifc-dreher" />Modell wird geladen …</div></div>
  if (zustand === 'anmelden') return <Anmelden {...p} hinweis={sperrtext} onFertig={laden} />
  if (zustand === 'weg') return <div className="ifc"><div className="ifc-mitte"><p>{meldung?.t}</p><button type="button" onClick={() => { setZustand('laedt'); void laden() }}>Noch einmal versuchen</button>{p.klassisch && <button type="button" className="leise" onClick={p.klassisch}>Zur bisherigen Ansicht</button>}</div></div>
  if (zustand === 'leer' || !a || !t) return <Anfang {...p} raeume={alt} onFertig={laden} />

  const seite = eigen && auswahl.length > 0 && !platz ? <Eigenschaften sicht={a} auswahl={auswahl} setAuswahl={waehle} befehl={befehl} zurWand={zurWand} zeig={zeig} onZu={() => setEigen(false)} arbeitet={arbeitet} onFehler={fehler} /> : null
  const planSeite = p.ansicht === 'objekte' ? (auswahl.some((g) => a.objekte.some((o) => o.guid === g)) ? seite : null) ?? <Objekte sicht={a} platziere={(definition, typ) => setPlatz({ definition, ...(typ ? { typ } : {}) })} aktiv={platz?.typ ?? null} waehle={(g) => { waehle(g); const o = a.objekte.find((x) => x.guid === g[0]); if (o?.geschoss) setGeschoss(o.geschoss) }} befehl={befehl} arbeitet={arbeitet} /> : p.ansicht === 'verteiler' ? seite ?? <Verbinden sicht={a} art={leitungArt} setArt={setLeitungArt} kreis={kreis} setKreis={setKreis} von={von} setVon={setVon} waehle={waehle} zeigKreis={() => setKasten(true)} befehl={befehl} arbeitet={arbeitet} /> : seite
  const punktBei = (x: NeuerPunkt) => { setNeuerPunkt(x); setPunkteAn(true) }; const stil = (an: boolean, o: number | undefined): React.CSSProperties => (blende ? { opacity: o, visibility: an || (o ?? 0) > 0 || blende.ms > 0 ? 'visible' : 'hidden', transition: blende.ms ? `opacity ${blende.ms}ms linear` : 'none', pointerEvents: 'none' } : { visibility: an ? 'visible' : 'hidden' })
  const offen = a.punkte.filter((x) => x.status !== 'erledigt').length; const okff = a.geschosse.find((g) => g.name === geschoss)?.okff ?? 0
  return (
    <div className={`ifc ansicht-${p.ansicht}${blende ? ' fliegt' : ''}`}>
      <div className="ifc-kopfzeile"><b>{p.objektName}</b><span className="ifc-stand" title={`Angemeldet als ${sitzung?.name ?? ''}`}>IFC · Version {a.version}</span>{arbeitet && <span className="ifc-dreher klein" aria-label="speichert" />}<span className="ifc-frei" />
        <button type="button" className="leise nur-bild" disabled={!zurueck.length || arbeitet} title="Rückgängig (Strg Z)" aria-label="Rückgängig" onClick={() => springe('zurueck')}><StromIcon name="undo" size={18} /></button><button type="button" className="leise nur-bild" disabled={!vorwaerts.length || arbeitet} title="Wiederholen (Strg Umschalt Z)" aria-label="Wiederholen" onClick={() => springe('vor')}><StromIcon name="redo" size={18} /></button>
        <button type="button" className={`leise${punkteAn ? ' an' : ''}`} onClick={() => { setNeuerPunkt(null); setPunkteAn(!punkteAn) }} title="Offene Punkte"><StromIcon name="target" size={18} /><span className="kopf-wort">Offene Punkte</span>{offen ? <span className="ifc-zahl2">{offen}</span> : null}</button><button type="button" className="leise" title="Auslässe als Formular oder Liste eintragen" onClick={() => setErfassen({ s: null })}><StromIcon name="edit" size={18} /><span className="kopf-wort">Liste erfassen</span></button>
        <button type="button" className={`leise nur-bild${einst ? ' an' : ''}`} aria-label="Einstellungen" title="Einstellungen" onClick={() => setEinst(!einst)}>⋯</button>
        {einst && <div className="ifc-einst" onMouseLeave={() => setEinst(false)}><button type="button" className="ifc-alles" onClick={() => { setEinst(false); setHilfe(true) }}>Kurzanleitung zu dieser Rubrik</button><b>Übergang zwischen den Ansichten</b><div className="ifc-wahl">{([['normal', 'Flug'], ['schnell', 'Schneller Flug'], ['aus', 'Ohne']] as const).map(([k, n]) => <button type="button" key={k} className={tempo === k ? 'an' : ''} onClick={() => { setTempo(k); setzeFlugTempo(k) }}>{n}</button>)}</div>{p.klassisch && <button type="button" className="ifc-alles" onClick={p.klassisch}>Bisherige Zeichnung ansehen</button>}</div>}</div>
      {meldung && <div className={`ifc-meldung${meldung.gut ? ' gut' : ''}`} role={meldung.gut ? 'status' : 'alert'}><span>{meldung.t}</span><button type="button" aria-label="Meldung schließen" onClick={() => setMeldung(null)}>×</button></div>}
      <div className="ifc-inhalt" onPointerDownCapture={blende ? () => abkuerzen() : undefined}>
        {war3d.current && <div className="ifc-schicht s-3d" style={blende ? { visibility: 'visible' } : stil(schau === '3d', 1)}><Suspense fallback={gruppe === '3d' ? <div className="ifc-mitte"><span className="ifc-dreher" />3D wird geladen …</div> : null}><Viewer3D key={p.objektId} sicht={a} aktiv={p.ansicht === '3d' && !blende} still={gruppe !== '3d' || Boolean(blende)} onSzene={(s) => { szene.current = s }} auswahl={auswahl} setAuswahl={waehle} vergleich={vergleich} onVergleichEnde={() => setVergleich(null)} onStelle={(s) => setErfassen({ s })} onFehler={fehler} zeigGuid={zeigGuid} rechts={p.ansicht === '3d' ? seite : null} rechtsAuf={() => setEigen(true)} onPunkt={(x) => punktBei({ lage: x.lage, guid: x.guid, kamera: x.kamera })} onMarke={(g) => { setAuswahl([g]); setNeuerPunkt(null); setPunkteAn(true) }} zeigPunkt={zeigPunkt} zurWand={zurWand} zumPlan={(g) => { setGeschoss(g); p.onAnsicht('grundriss') }} /></Suspense></div>}
        {warPlan.current && <div className="ifc-schicht s-plan" style={stil(schau === 'plan', blende?.plan)}><Blueprint sicht={a} typen={t} modus={modus.current} aktiv={planArt && !blende} auswahl={auswahl} setAuswahl={waehle} befehl={befehl} geschoss={geschoss} setGeschoss={setGeschoss} arbeitet={arbeitet} zurWand={zurWand} rechts={planSeite} griff={planGriff} platz={platz} setPlatz={() => setPlatz(null)} von={von} setVon={setVon} leitungArt={leitungArt} kreis={kreis} onStelle={(s) => setErfassen({ s })} onFehler={fehler} onPunkt={(x) => punktBei({ lage: [x.x, x.y, okff + 1], geschoss, ...(x.guid ? { guid: x.guid } : {}) })} onDatei={(d) => void mache((s) => importieren(s.objekt, s.version, d, false).then(() => ({})), 'IFC geladen').then((r) => { if (r) setZurueck([]) })} /></div>}
        {warWand.current && <div className="ifc-schicht s-wand" style={stil(schau === 'wand', blende?.wand)}><Wandblatt sicht={a} typen={t} aktiv={p.ansicht === 'wand' && !blende} wand={wand} setWand={waehleWand} auswahl={auswahl} setAuswahl={waehle} befehl={befehl} arbeitet={arbeitet} rechts={p.ansicht === 'wand' ? seite : null} griff={wandGriff} onFehler={fehler} onPunkt={(x) => punktBei({ lage: [x.x, x.y, x.z], ...(x.guid ? { guid: x.guid } : {}) })} zumPlan={() => p.onAnsicht('grundriss')} /></div>}
        {p.ansicht === 'verteiler' && kasten && <div className="ifc-schicht oben"><button type="button" className="ifc-alles" onClick={() => setKasten(false)}>‹ Zurück zum Verbinden im Plan</button><Verteiler sicht={a} befehl={befehl} arbeitet={arbeitet} zeig={zeig} erfassen={() => { merken('typ', 'verteiler'); setErfassen({ s: null }) }} /></div>}
        {p.ansicht === 'daten' && <div className="ifc-schicht oben"><Daten sicht={a} zeig={zeig} laden={async () => { setZurueck([]); await laden() }} onFehler={fehler} onGut={gut} vergleiche={(v, d) => { if (!d.neu.length && !d.geaendert.length && !d.geloescht.length) { gut('Kein Unterschied zwischen den beiden Versionen.'); return } setVergleich({ von: v, d }); p.onAnsicht('3d') }} /></div>}
        {hilfe && <Hilfe ansicht={p.ansicht} onZu={() => setHilfe(false)} />}
        {punkteAn && <Punkte zeigTeil={(g) => { zeig([g]); setEigen(true) }} sicht={a} neu={neuerPunkt} setNeu={setNeuerPunkt} befehl={befehl} arbeitet={arbeitet} onZu={() => { setPunkteAn(false); setNeuerPunkt(null) }} zeig={(x) => { setZeigPunkt({ p: x, nr: Date.now() }); if (x.bezug) setAuswahl([x.bezug]); p.onAnsicht('3d') }} />}
        {erfassen && <Erfassen sicht={a} typen={t} start={erfassen.s} onZu={() => setErfassen(null)} befehl={befehl} arbeitet={arbeitet} setAuswahl={waehle} listeSpeichern={async (x) => Boolean(await mache((s) => listeSpeichern(s.objekt, s.version, x), 'Liste übernommen'))} />}
      </div>
    </div>
  )
}

function Anmelden(p: Props & { hinweis: string; onFertig: () => Promise<void> }) {
  const [w, setW] = useState(''); const [f, setF] = useState(p.hinweis); const [l, setL] = useState(false)
  return <div className="ifc"><form className="ifc-mitte ifc-karte" onSubmit={(e) => { e.preventDefault(); setL(true); setF(''); ifcAnmelden(p.nutzer.id, w).then(p.onFertig, (x: Error) => setF(x.message)).finally(() => setL(false)) }}>
    <h3>Hausmodell öffnen</h3><p>Das Modell enthält den genauen Aufbau des Hauses. Deshalb fragt die App hier noch einmal nach dem Passwort von {p.nutzer.name}.</p>
    <input type="text" name="username" autoComplete="username" value={p.nutzer.name} readOnly hidden /><label className="ifc-feld">Passwort<input type="password" autoComplete="current-password" value={w} onChange={(e) => setW(e.target.value)} autoFocus /></label>{f && <p className="ifc-fehl" role="alert">{f}</p>}
    <div className="ifc-knoepfe"><button type="submit" disabled={l || !w}>{l ? 'Prüfe …' : 'Öffnen'}</button>{p.klassisch && <button type="button" className="leise" onClick={p.klassisch}>Zur bisherigen Zeichnung</button>}</div></form></div>
}

/** Noch kein IFC, aber eine bisherige Zeichnung: umwandeln, IFC laden oder leer anfangen */
function Anfang(p: Props & { raeume: number; onFertig: () => Promise<void> }) {
  const [f, setF] = useState(''); const [l, setL] = useState(''); const [prot, setProt] = useState<string[] | null>(null); const [ueber, setUeber] = useState(false)
  const tun = (t: string, g: () => Promise<unknown>) => { setL(t); setF(''); g().then(p.onFertig, (e: Error) => setF(e.message)).finally(() => setL('')) }
  const los = (d?: File) => { if (!d) return; if (!/\.ifc$/i.test(d.name)) { setF('Bitte eine Datei mit der Endung .ifc wählen.'); return } tun('Datei wird gelesen …', () => anlegen(p.objektId, d)) }
  if (prot) return <div className="ifc"><div className="ifc-mitte ifc-karte"><h3>Zeichnung übernommen</h3><p>Aus der bisherigen Zeichnung ist ein IFC geworden. Diese Stellen solltest du ansehen:</p><ul className="ifc-prot">{prot.map((x, i) => <li key={i}>{x}</li>)}</ul><div className="ifc-knoepfe"><button type="button" onClick={() => void p.onFertig()}>Zum Blueprint</button></div></div></div>
  return <div className="ifc"><div className={`ifc-mitte ifc-karte ifc-ablage${ueber ? ' ueber' : ''}`} onDragOver={(e) => { e.preventDefault(); setUeber(true) }} onDragLeave={() => setUeber(false)} onDrop={(e) => { e.preventDefault(); setUeber(false); los(e.dataTransfer.files[0]) }}>
    <h3>„{p.objektName}“ hat noch kein IFC</h3><p>Es gibt eine bisherige Zeichnung mit {p.raeume} Räumen. Die App arbeitet ab jetzt auf dem IFC. Die bisherige Zeichnung bleibt unverändert erhalten.</p>{l ? <p><span className="ifc-dreher klein" /> {l}</p> : <>
      <label className="knopf">IFC-Datei laden<input type="file" accept=".ifc" hidden onChange={(e) => { los(e.target.files?.[0]); e.target.value = '' }} /></label>
      <button type="button" className="leise" onClick={() => { setL('Zeichnung wird umgewandelt …'); setF(''); p.altesProjekt().then((x) => umwandeln(p.objektId, p.objektName, x)).then((r) => { if (r.schritte?.length) setProt(r.schritte); else void p.onFertig() }, (e: Error) => setF(e.message)).finally(() => setL('')) }}>Bisherige Zeichnung in ein IFC umwandeln</button>
      <button type="button" className="leise" onClick={() => tun('Leeres Modell entsteht …', () => neuesModell(p.objektId, p.objektName))}>Leer anfangen</button></>}{f && <p className="ifc-fehl" role="alert">{f}</p>}</div></div>
}
