// STROM182_IFC_BEREICH: Rahmen fuer alles, was aus dem IFC kommt. Ein Modell, vier Ansichten, eine Quelle.
import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react'
import './ifc.css'
import Plan2D from './Plan2D'
import Eigenschaften from './Eigenschaften'
import Erfassen from './Erfassen'
import Verteiler from './Verteiler'
import Daten from './Daten'
import { OeffnungDialog, WandDialog, type NeueWand } from './Bauen'
import { anlegen, befehle, gemerkt, ich, IFC_EREIGNIS, ifcAnmelden, IfcFehler, ifcOhnePasswort, KURZ, listeSpeichern, merken, sicht as ladeSicht, typen as ladeTypen, wiederherstellen, type Aenderungen, type Befehl, type Sicht, type Sitzung, type Stelle, type Typen } from './api'

const Viewer3D = lazy(() => import('./Viewer3D'))
export type IfcAnsicht = '3d' | 'grundriss' | 'wand' | 'verteiler' | 'daten'
type Props = { objektId: string; objektName: string; nutzer: { id: string; name: string }; ansicht: IfcAnsicht; onAnsicht: (a: IfcAnsicht) => void; onDa: () => void; klassisch?: () => void }
type Zustand = 'laedt' | 'anmelden' | 'leer' | 'da' | 'weg'

export default function IfcBereich(p: Props) {
  const [zustand, setZustand] = useState<Zustand>('laedt'); const [sitzung, setSitzung] = useState<Sitzung | null>(null); const [a, setA] = useState<Sicht | null>(null); const [t, setT] = useState<Typen | null>(null); const [auswahl, setAuswahl] = useState<string[]>([]); const [eigen, setEigen] = useState(true)
  const [sperrtext, setSperrtext] = useState(''); const [meldung, setMeldung] = useState<{ t: string; gut: boolean } | null>(null); const [arbeitet, setArbeitet] = useState(false); const [erfassen, setErfassen] = useState<{ s: Stelle | null } | null>(null); const [bau, setBau] = useState<{ wand?: NeueWand; stelle?: Stelle } | null>(null); const [zeigGuid, setZeigGuid] = useState<{ guid: string[]; nr: number } | null>(null); const [vergleich, setVergleich] = useState<{ von: number; d: Aenderungen } | null>(null)
  const [geschoss, setGeschossRoh] = useState(gemerkt('geschoss') ?? 'EG'); const [wand, setWand] = useState(''); const [zurueck, setZurueck] = useState<number[]>([]); const war3d = useRef(false); if (p.ansicht === '3d') war3d.current = true; const sperre = useRef(false); const aRef = useRef<Sicht | null>(null); aRef.current = a; const lauf = useRef(0)
  const fehler = useCallback((x: string) => setMeldung({ t: x, gut: false }), []); const gut = useCallback((x: string) => setMeldung({ t: x, gut: true }), [])
  useEffect(() => { if (!meldung?.gut) return; const x = window.setTimeout(() => setMeldung(null), 3500); return () => window.clearTimeout(x) }, [meldung])

  const da = useRef(p.onDa); da.current = p.onDa
  const laden = useCallback(async () => {
    const nr = lauf.current += 1; const ok = () => nr === lauf.current
    try {
      let s: Sitzung | null = null
      try { s = await ich() } catch (e) { if (!(e instanceof IfcFehler && e.code === 401)) throw e }
      if (!s || s.id !== p.nutzer.id) { const g = await ifcOhnePasswort(p.nutzer.id); if (!ok()) return; if (g) { setSperrtext(g === 'passwort' ? '' : g); setZustand('anmelden'); return } s = await ich() }
      if (!ok()) return
      setSitzung(s); const [x, y] = await Promise.all([ladeSicht(p.objektId), ladeTypen()]); if (!ok()) return; aRef.current = x; setA(x); setT(y); setZustand('da'); da.current(); setAuswahl((l) => l.filter((g) => x.koerper.some((k) => k.guid === g) || x.oeffnungen.some((k) => k.guid === g)))
      setWand((w) => (x.raeume.some((r) => r.waende.some((q) => q.code === w)) ? w : [...(x.raeume[0]?.waende ?? [])].sort((q, r) => r.laenge - q.laenge)[0]?.code ?? ''))
      setGeschossRoh((g) => (x.geschosse.some((q) => q.name === g || ['KG', 'EG', 'OG', 'DG', 'SP'].includes(g)) ? g : x.geschosse[0]?.name ?? ''))
    } catch (e) { if (!ok()) return; const c = e instanceof IfcFehler ? e.code : -1; if (c === 401) setZustand('anmelden'); else if (c === 404) { setA(null); setZustand('leer') } else if (aRef.current) fehler((e as Error).message); else { setZustand('weg'); fehler((e as Error).message) } }
  }, [p.objektId, p.nutzer.id, fehler])
  useEffect(() => { setZustand('laedt'); setA(null); setAuswahl([]); setZurueck([]); setErfassen(null); setBau(null); setVergleich(null); setMeldung(null); void laden() }, [laden])
  useEffect(() => { const f = () => { void laden() }; window.addEventListener(IFC_EREIGNIS, f); return () => window.removeEventListener(IFC_EREIGNIS, f) }, [laden])

  /** Alle Aenderungen laufen hier durch: senden, neu laden, Rueckgaengig merken */
  const mache = async (f: (s: Sicht) => Promise<{ ergebnis?: string[] }>, text: string, merkeZurueck = true): Promise<string[] | null> => {
    const s = aRef.current; if (!s || sperre.current) return null; sperre.current = true; setArbeitet(true)
    try { const r = await f(s); if (merkeZurueck) setZurueck((l) => [...l, s.version].slice(-30)); await laden(); gut(text); return r.ergebnis ?? [] } catch (e) {
      if (e instanceof IfcFehler && e.code === 409 && e.daten.aktuell) { await laden(); setZurueck([]); fehler('Das Modell wurde inzwischen an anderer Stelle geändert. Der neue Stand ist geladen, bitte noch einmal versuchen.') } else if (e instanceof IfcFehler && e.code === 401) setZustand('anmelden'); else { const nr = e instanceof IfcFehler && typeof e.daten.befehl_nr === 'number' && e.daten.befehl_nr > 1 ? ` (Eintrag ${e.daten.befehl_nr})` : ''; fehler((e as Error).message + nr) } return null
    } finally { sperre.current = false; setArbeitet(false) }
  }
  const befehl = (l: Befehl[], was: string) => mache((s) => befehle(s.objekt, s.version, l, was), was)
  const rueck = () => { const z = zurueck[zurueck.length - 1]; if (z) void mache((s) => wiederherstellen(s.objekt, s.version, z).then(() => ({})), 'Rückgängig gemacht', false).then((r) => { if (r) setZurueck((l) => l.slice(0, -1)) }) }
  const setGeschoss = (g: string) => { merken('geschoss', g); setGeschossRoh(g) }
  const waehle = (g: string[]) => { setAuswahl(g); if (g.length) setEigen(true) }
  const zeig = (g: string[]) => { setAuswahl(g); setZeigGuid({ guid: g, nr: Date.now() }); p.onAnsicht('3d') }
  useEffect(() => {                         // Auswahl beim Wechsel mitnehmen
    const x = aRef.current; const g = auswahl.length === 1 ? auswahl[0] : ''; if (!x || !g) return; const e = x.einbauten.find((q) => q.guid === g)
    if (p.ansicht === 'grundriss') { const n = x.raeume.find((r) => r.code === e?.eigenschaften.Raum || r.guid === g)?.geschoss ?? x.koerper.find((k) => k.guid === g)?.geschoss; if (n) setGeschoss(KURZ[n] ?? n) } else if (p.ansicht === 'wand' && e?.seite) setWand(String(e.eigenschaften.Ort))
  }, [p.ansicht])
  const zurWand = (c: string) => { if (!a?.einbauten.some((e) => auswahl.includes(e.guid) && e.eigenschaften.Ort === c)) setAuswahl([]); setWand(c); p.onAnsicht('wand') }

  if (zustand === 'laedt') return <div className="ifc"><div className="ifc-mitte"><span className="ifc-dreher" />Modell wird geladen …</div></div>
  if (zustand === 'anmelden') return <Anmelden {...p} hinweis={sperrtext} onFertig={laden} />
  if (zustand === 'weg') return <div className="ifc"><div className="ifc-mitte"><p>{meldung?.t}</p><button type="button" onClick={() => { setZustand('laedt'); void laden() }}>Noch einmal versuchen</button>{p.klassisch && <button type="button" className="leise" onClick={p.klassisch}>Zur bisherigen Ansicht</button>}</div></div>
  if (zustand === 'leer' || !a || !t) return <Hochladen {...p} onFertig={laden} />

  const seite = eigen && auswahl.length > 0 ? <Eigenschaften sicht={a} auswahl={auswahl} setAuswahl={waehle} befehl={befehl} zurWand={zurWand} zeig={zeig} onZu={() => setEigen(false)} arbeitet={arbeitet} /> : null
  return (
    <div className={`ifc ansicht-${p.ansicht}`}>
      <div className="ifc-kopfzeile"><b>{p.objektName}</b><span className="ifc-stand" title={`Angemeldet als ${sitzung?.name ?? ''}`}>IFC · Version {a.version}</span>{arbeitet && <span className="ifc-dreher klein" aria-label="speichert" />}<span className="ifc-frei" />
        <button type="button" className="leise" disabled={!zurueck.length || arbeitet} onClick={rueck}>Rückgängig</button><button type="button" onClick={() => setErfassen({ s: null })}>Einbau erfassen</button>{p.klassisch && <button type="button" className="leise" title="Zeigt die bisherige Zeichnung aus der Datenbank. Sie wird nicht mit dem Modell abgeglichen." onClick={p.klassisch}>Bisherige Zeichnung</button>}</div>
      {meldung && <div className={`ifc-meldung${meldung.gut ? ' gut' : ''}`} role={meldung.gut ? 'status' : 'alert'}><span>{meldung.t}</span><button type="button" aria-label="Meldung schließen" onClick={() => setMeldung(null)}>×</button></div>}
      <div className="ifc-inhalt">
        {war3d.current && <div className="ifc-lage" hidden={p.ansicht !== '3d'}><Suspense fallback={<div className="ifc-mitte"><span className="ifc-dreher" />3D wird geladen …</div>}><Viewer3D key={p.objektId} sicht={a} aktiv={p.ansicht === '3d'} auswahl={auswahl} setAuswahl={waehle} vergleich={vergleich} onVergleichEnde={() => setVergleich(null)} onStelle={(s) => setErfassen({ s })} onFehler={fehler} zeigGuid={zeigGuid} rechts={p.ansicht === '3d' ? seite : null} rechtsAuf={() => setEigen(true)} /></Suspense></div>}
        {(p.ansicht === 'grundriss' || p.ansicht === 'wand') && <Plan2D key={p.ansicht} art={p.ansicht} sicht={a} auswahl={auswahl} setAuswahl={waehle} befehl={befehl} onStelle={(s) => { setBau(null); setErfassen({ s }) }} onOeffnung={(stelle) => { setErfassen(null); setBau({ stelle }) }} onWand={(wand) => { setErfassen(null); setBau({ wand }) }} geschoss={geschoss} setGeschoss={setGeschoss} wand={wand} setWand={setWand} zurWand={zurWand} arbeitet={arbeitet} rechts={seite} />}
        {p.ansicht === 'verteiler' && <Verteiler sicht={a} befehl={befehl} arbeitet={arbeitet} zeig={zeig} erfassen={() => { merken('typ', 'verteiler'); setErfassen({ s: null }) }} />}
        {p.ansicht === 'daten' && <Daten sicht={a} laden={async () => { setZurueck([]); await laden() }} onFehler={fehler} onGut={gut} vergleiche={(von, d) => { if (!d.neu.length && !d.geaendert.length && !d.geloescht.length) { gut('Kein Unterschied zwischen den beiden Versionen.'); return } setVergleich({ von, d }); p.onAnsicht('3d') }} />}
        {bau?.wand && <WandDialog key={JSON.stringify(bau.wand)} sicht={a} neu={bau.wand} befehl={befehl} arbeitet={arbeitet} onZu={() => setBau(null)} setAuswahl={waehle} />}
        {bau?.stelle && <OeffnungDialog sicht={a} start={bau.stelle} befehl={befehl} arbeitet={arbeitet} onZu={() => setBau(null)} setAuswahl={waehle} />}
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

function Hochladen(p: Props & { onFertig: () => Promise<void> }) {
  const [f, setF] = useState(''); const [l, setL] = useState(false); const [ueber, setUeber] = useState(false)
  const los = (d?: File) => { if (!d) return; if (!/\.ifc$/i.test(d.name)) { setF('Bitte eine Datei mit der Endung .ifc wählen.'); return } setL(true); setF(''); anlegen(p.objektId, d).then(p.onFertig, (e: Error) => setF(e.message)).finally(() => setL(false)) }
  return <div className="ifc"><div className={`ifc-mitte ifc-karte ifc-ablage${ueber ? ' ueber' : ''}`} onDragOver={(e) => { e.preventDefault(); setUeber(true) }} onDragLeave={() => setUeber(false)} onDrop={(e) => { e.preventDefault(); setUeber(false); los(e.dataTransfer.files[0]) }}>
    <h3>Noch kein Modell für „{p.objektName}“</h3><p>Lade die IFC-Datei des Hauses hoch oder ziehe sie hierher. Danach kommen Grundriss, 3D, Wandansichten und Listen aus dieser Datei.</p>
    <label className="knopf">{l ? 'Wird geprüft und gespeichert …' : 'IFC-Datei wählen'}<input type="file" accept=".ifc" hidden disabled={l} onChange={(e) => { los(e.target.files?.[0]); e.target.value = '' }} /></label>{f && <p className="ifc-fehl" role="alert">{f}</p>}</div></div>
}
