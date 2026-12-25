// STROM182_IFC_EIGENSCHAFTEN: alle Angaben eines Bauteils, dazu die Bearbeitung von Einbauten, Raeumen, Tueren und Fenstern.
import { useEffect, useState } from 'react'
import Wandmass from './Bezug'
import { AnnahmeForm, BauteilForm, TreppeForm } from './Bauteile'
import { adresse, bauteil, fotoHochladen, gemerkt, klasseName, m2, merken, modellVon, SEITE, TYPNAME, zahl, type Bauteil, type Befehl, type Dach, type Einbau, type Sicht } from './api'
import { OeffnungForm, WandForm } from './Bauen'
import { ObjektForm } from './Objekte'
import { nameVon } from './Verbinden'
import { Punktkarte } from './Punkte'
import { verkleinern } from './Wandblatt'
import { Bauzeitfeld } from './Baustaende'

type Props = { sicht: Sicht; auswahl: string[]; setAuswahl: (g: string[]) => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>; zurWand: (c: string) => void; zeig: (g: string[]) => void; onZu: () => void; arbeitet: boolean; onFehler: (t: string) => void }
const GRUPPE: Record<string, string> = { ...Object.fromEntries(['Haus415', 'Strom'].flatMap((x) => [[x, 'Hausmodell'], [`${x}_Einbau`, 'Erfasst'], [`${x}_Notiz`, 'Notiz'], [`${x}_Stromkreis`, 'Stromkreis'], [`${x}_Schutz`, 'Schutzgerät'], [`${x}_Objekt`, 'Objekt']])), Strom_Dach: 'Dachfläche', Pset_WallCommon: 'Wand' }
const VERDECKT = ['Strom_Boden', 'Strom_Gekappt', 'Strom_Geschoss', 'Strom_Objekttyp', 'Strom_Import', 'Strom_Punkt', 'Strom_Netzplan', 'Strom_Bauzeit']
const wert = (v: unknown) => typeof v === 'number' ? (Number.isInteger(v) ? String(v) : m2(v)) : typeof v === 'boolean' ? (v ? 'ja' : 'nein') : String(v ?? '')
const MASSE: Record<string, string> = { X: 'Ost–West', Y: 'Nord–Süd', Hoehe: 'Höhe', Unterkante: 'Unterkante', Oberkante: 'Oberkante', Volumen: 'Volumen' }

export default function Eigenschaften(p: Props & { zumNetz: (g: string) => void }) {
  const { sicht, auswahl } = p; const guid = auswahl.length === 1 ? auswahl[0] : null
  const [auf, setAuf] = useState(gemerkt('eigen-auf') === 'ja'); const [b, setB] = useState<Bauteil | null>(null); const [fehler, setFehler] = useState('')
  useEffect(() => { let da = true; setFehler(''); if (!guid) { setB(null); return } setB((v) => (v?.guid === guid ? v : null)); bauteil(sicht.objekt, guid).then((x) => { if (da) setB(x) }, (e: Error) => { if (da) setFehler(e.message) }); return () => { da = false } }, [guid, sicht])
  if (!auswahl.length) return null
  const punkt = sicht.punkte.find((x) => x.guid === guid); if (punkt) return <aside className="ifc-eigen" aria-label="Offener Punkt"><header><h3>{punkt.titel}</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={p.onZu}>×</button></header><Punktkarte key={punkt.guid + sicht.version} p={punkt} befehl={p.befehl} arbeitet={p.arbeitet} /></aside>
  const ob = sicht.objekte.find((x) => x.guid === guid); const dach = sicht.dach.find((x) => x.guid === guid); const leitung = sicht.einbauten.find((x) => x.guid === guid && x.punkte); const punkte = sicht.punkte.filter((x) => x.bezug === guid && x.status !== 'erledigt')
  const e = sicht.einbauten.find((x) => x.guid === guid); const r = sicht.raeume.find((x) => x.guid === guid); const o = sicht.oeffnungen.find((x) => x.guid === guid); const wt = sicht.waende.find((x) => x.guid === guid); const viele = sicht.koerper.filter((k) => auswahl.includes(k.guid)); const eigene = sicht.einbauten.filter((x) => auswahl.includes(x.guid))
  const tp = sicht.treppen.find((x) => x.guid === guid && x.stufen.length > 0); const annahme = b?.eigenschaften.Haus415?.Annahme ?? b?.eigenschaften.Strom?.Annahme; const anzahl = new Map<string, number>(); viele.forEach((k) => anzahl.set(klasseName(k.klasse), (anzahl.get(klasseName(k.klasse)) ?? 0) + 1))
  return (
    <aside className={`ifc-eigen${auf ? '' : ' knapp'}`} aria-label="Eigenschaften">
      <header><h3>{guid ? b?.lang ? `${b.name} ${b.lang}` : b?.name ?? '…' : `${auswahl.length} Bauteile`}{e && !leitung && e.eigenschaften.Abstand_links !== undefined && <small className="nur-knapp">{m2(Number(e.eigenschaften.Abstand_links))} von links · {m2(Number(e.eigenschaften.Hoehe))} hoch</small>}</h3><button type="button" className="leise eig-auf" aria-expanded={auf} onClick={() => { setAuf(!auf); merken('eigen-auf', auf ? '' : 'ja') }}>{auf ? 'Weniger' : 'Mehr'}</button><button type="button" className="ifc-zu" aria-label="Schließen" onClick={p.onZu}>×</button></header>
      {fehler && <p className="ifc-fehl">{fehler}</p>}
      {!guid && <><dl>{[...anzahl].map(([n, z]) => <div key={n}><dt>{n}</dt><dd>{z}</dd></div>)}</dl>{eigene.length > 0 && <Kreiswahl sicht={sicht} guids={eigene.map((x) => x.guid)} wert="" befehl={p.befehl} arbeitet={p.arbeitet} />}</>}
      {b && <>
        <p className="ifc-art">{klasseName(b.klasse)}{b.geschoss ? ` · ${b.geschoss}` : ''}<br /><small>{b.klasse}</small></p>
        {b.beschreibung && <p>{b.beschreibung}</p>}
        <button type="button" className="ifc-alles" onClick={() => p.zeig([b.guid])}>Im 3D zeigen</button>
        {punkte.length > 0 && <p className="ifc-klein">Offen: {punkte.map((x) => x.titel).join(', ')}</p>}
        {typeof annahme === 'string' && <AnnahmeForm key={b.guid + annahme} a={{ guid: b.guid, name: b.name ?? '', text: annahme }} befehl={p.befehl} arbeitet={p.arbeitet} />}
        {tp && <TreppeForm key={`${tp.guid}-${sicht.version}`} t={tp} sicht={sicht} befehl={p.befehl} arbeitet={p.arbeitet} setAuswahl={p.setAuswahl} />}
        {!tp && !ob && !dach && !leitung && !e && !r && !o && !wt && b.masse && <BauteilForm key={`${b.guid}-${sicht.version}`} nord={sicht.nord} b={b} befehl={p.befehl} arbeitet={p.arbeitet} setAuswahl={p.setAuswahl} leitungen={sicht.einbauten.filter((x) => x.eigenschaften.Von === b.guid || x.eigenschaften.Nach === b.guid).length} />}
        {ob && <ObjektForm key={`${ob.guid}-${sicht.version}`} sicht={sicht} o={ob} befehl={p.befehl} arbeitet={p.arbeitet} setAuswahl={p.setAuswahl} />}
        {dach && <DachForm key={`${dach.guid}-${sicht.version}`} {...p} d={dach} />}
        {leitung && <LeitungForm key={`${leitung.guid}-${sicht.version}`} {...p} e={leitung} />}
        {e && !leitung && <EinbauForm key={`${e.guid}-${sicht.version}`} {...p} guid={e.guid} />}
        {r && <RaumForm key={`${r.guid}-${sicht.version}`} {...p} code={r.code} />}
        {o?.inwand && <OeffnungForm key={`${o.guid}-${sicht.version}`} sicht={sicht} guid={o.guid} befehl={p.befehl} arbeitet={p.arbeitet} setAuswahl={p.setAuswahl} zurWand={p.zurWand} />}
        {wt && <WandForm key={`${wt.guid}-${sicht.version}`} sicht={sicht} guid={wt.guid} befehl={p.befehl} arbeitet={p.arbeitet} setAuswahl={p.setAuswahl} />}
        {sicht.staende.length > 0 && !r && <details open={Boolean(sicht.zeiten[b.guid])}><summary>Baustand</summary><Bauzeitfeld key={`bz-${b.guid}-${sicht.version}`} sicht={sicht} guids={[b.guid]} befehl={p.befehl} arbeitet={p.arbeitet} /></details>}
        <Zugehoerig key={`z-${b.guid}-${sicht.version}`} {...p} guid={b.guid} />
        {b.masse && <details open><summary>Abmessungen</summary><dl>{Object.entries(b.masse).filter(([k, v]) => k !== 'Volumen' || v >= 0.001).map(([k, v]) => <div key={k}><dt>{MASSE[k] ?? k}</dt><dd>{m2(v)} {k === 'Volumen' ? 'm³' : 'm'}</dd></div>)}{b.material && <div><dt>Material</dt><dd>{b.material}</dd></div>}</dl></details>}
        {Object.entries(b.eigenschaften).filter(([n]) => !VERDECKT.includes(n)).map(([n, w]) => <details open={Boolean(GRUPPE[n])} key={n}><summary>{GRUPPE[n] ?? n}</summary><dl>{Object.entries(w).filter(([, v]) => v !== null && v !== '').map(([k, v]) => <div key={k} className={k === 'Annahme' ? 'annahme' : ''}><dt>{k.replace(/_/g, ' ')}</dt><dd>{k === 'Typ' ? TYPNAME[String(v)] ?? wert(v) : k === 'Von' || k === 'Nach' ? nameVon(sicht, String(v)) : wert(v)}</dd></div>)}</dl></details>)}
        {b.gruppen.length > 0 && <details open><summary>Gehört zu</summary><ul>{b.gruppen.map((g) => <li key={g}>{g}</li>)}</ul></details>}
        <Notiz key={`n-${b.guid}-${String((b.eigenschaften.Haus415_Notiz ?? b.eigenschaften.Strom_Notiz)?.Notiz ?? '')}`} guid={b.guid} text={String((b.eigenschaften.Haus415_Notiz ?? b.eigenschaften.Strom_Notiz)?.Notiz ?? '')} befehl={p.befehl} arbeitet={p.arbeitet} />
        <Fotos {...p} guid={b.guid} />
        <p className="ifc-guid">GUID {b.guid}</p>
      </>}
    </aside>
  )
}

/** STROM185: Teilmodell und Netzplan */
function Zugehoerig({ sicht, guid, befehl, arbeitet, zumNetz, setAuswahl }: Props & { guid: string; zumNetz: (g: string) => void }) {
  const k = sicht.koerper.find((x) => x.guid === guid); if (!k || k.klasse === 'IfcSpace') return null; const bau = ['IfcWall', 'IfcSlab', 'IfcRoof', 'IfcDoor', 'IfcWindow'].includes(k.klasse); const e = sicht.einbauten.find((x) => x.guid === guid); const o = sicht.objekte.find((x) => x.guid === guid)
  const netz = Boolean((e && e.eigenschaften.Typ !== 'durchfuehrung' && (!e.punkte || e.eigenschaften.Von)) || o?.anschluesse.length); const an = sicht.einbauten.some((x) => x.punkte && [guid, ...(o?.anschluesse.map((a) => a.guid) ?? [])].some((g) => x.eigenschaften.Von === g || x.eigenschaften.Nach === g)) || sicht.netz.kanten.some((x) => [guid, ...(o?.anschluesse.map((a) => a.guid) ?? [])].some((g) => x.von === g || x.nach === g))
  return <>{!bau && sicht.modelle.length > 1 && <label className="ifc-feld">Teilmodell<select value={modellVon(sicht, guid)} disabled={arbeitet} onChange={(x) => { const m = sicht.modelle.find((q) => q.guid === x.target.value)!; void befehl([{ befehl: 'modell_zuordnen', guids: [guid], modell: m.guid }], `Nach „${m.name}“ verschoben`) }}>{sicht.modelle.map((m) => <option key={m.guid} value={m.guid}>{m.name}</option>)}</select></label>}
    {netz && <div className="ifc-knoepfe"><button type="button" className="leise" onClick={() => zumNetz(guid)}>Im Netzplan{!an && !e?.punkte ? ' verbinden' : ' zeigen'}</button><button type="button" className="leise" disabled={arbeitet} title={e?.punkte ? 'Der Weg verschwindet, die Verbindung bleibt im Netzplan' : 'Nimmt das Teil aus dem Haus. Im Netzplan bleibt es mit allen Verbindungen.'} onClick={() => void befehl([{ befehl: 'netz_abnehmen', guid }], e?.punkte ? 'Leitung ist wieder zu verlegen' : 'Wieder zu platzieren').then((r) => { if (r) setAuswahl([]) })}>{e?.punkte ? 'Weg aufheben' : 'Platz aufheben'}</button></div>}</>
}
export function Kreiswahl({ sicht, guids, wert: w, befehl, arbeitet }: { sicht: Sicht; guids: string[]; wert: string; befehl: Props['befehl']; arbeitet: boolean }) {
  return <label className="ifc-feld">Stromkreis<select value={w} disabled={arbeitet || !sicht.stromkreise.length} onChange={(e) => { if (e.target.value) void befehl(guids.map((guid) => ({ befehl: 'kreis_zuordnen', guid, kreis: e.target.value })), `Stromkreis ${e.target.value} zugeordnet`) }}><option value="">{sicht.stromkreise.length ? 'noch offen' : 'noch keine Kreise angelegt'}</option>{sicht.stromkreise.map((k) => <option key={k.guid}>{k.name}</option>)}</select></label>
}

function EinbauForm(p: Props & { guid: string }) {
  const e = p.sicht.einbauten.find((x) => x.guid === p.guid)!; const q = e.eigenschaften; const [name, setName] = useState(e.name); const [l, setL] = useState(m2(Number(q.Abstand_links ?? 0))); const [h, setH] = useState(m2(Number(q.Hoehe ?? 0))); const [ort, setOrt] = useState(String(q.Ort)); const [f, setF] = useState('')
  const raum = p.sicht.raeume.find((r) => r.code === q.Raum); const lage = Boolean(e.seite); const anders = name.trim() !== e.name || (lage && (ort !== q.Ort || zahl(l) !== Number(q.Abstand_links) || zahl(h) !== Number(q.Hoehe)))
  const wand = raum?.waende.find((w) => w.code === ort)
  const sichern = () => { const a = zahl(l); const b = zahl(h); if (lage && (a === null || b === null)) { setF('Maße bitte als Zahl in Metern.'); return } setF(''); const c: Befehl[] = []; if (name.trim() && name.trim() !== e.name) c.push({ befehl: 'einbau_aendern', guid: e.guid, name: name.trim() }); if (lage && (ort !== q.Ort || a !== q.Abstand_links || b !== q.Hoehe)) c.push({ befehl: 'einbau_verschieben', guid: e.guid, ort, links: a, hoehe: b }); void p.befehl(c, `${e.name} geändert`) }
  return <form className="ifc-form" onSubmit={(x) => { x.preventDefault(); sichern() }}>
    <label className="ifc-feld">Name<input value={name} maxLength={80} onChange={(x) => setName(x.target.value)} /></label>
    {lage && <><label className="ifc-feld">Wand<select value={ort} onChange={(x) => setOrt(x.target.value)}>{raum?.waende.map((w) => <option key={w.code} value={w.code}>{w.code} · {SEITE[w.seite]} · {m2(w.laenge)} m</option>)}</select></label>{wand && raum && <Wandmass sicht={p.sicht} wand={wand} raumhoehe={raum.hoehe} links={l} hoehe={h} setLinks={setL} setHoehe={setH} />}</>}
    <Groesse key={`g-${e.guid}-${p.sicht.version}`} {...p} e={e} />
    <Kreiswahl sicht={p.sicht} guids={[e.guid]} wert={e.stromkreis ?? ''} befehl={p.befehl} arbeitet={p.arbeitet} />
    {f && <p className="ifc-fehl">{f}</p>}
    <div className="ifc-knoepfe">{anders && <button type="submit" disabled={p.arbeitet}>Speichern</button>}{lage && <button type="button" className="leise" onClick={() => p.zurWand(String(q.Ort))}>Wandansicht</button>}<button type="button" className="rot" disabled={p.arbeitet} onClick={() => { if (window.confirm(`„${e.name}“ löschen?`)) void p.befehl([{ befehl: 'einbau_loeschen', guid: e.guid, leitungen: true }], `${e.name} gelöscht`).then((r) => { if (r) p.setAuswahl([]) }) }}>Löschen</button></div>
  </form>
}

/** Eigene Masse eines Auslasses, z. B. Verteilerkasten oder Durchfuehrung */
function Groesse(p: Props & { e: Einbau }) {
  const q = p.e.eigenschaften; const k = p.sicht.koerper.find((x) => x.guid === p.e.guid); const rund = q.Typ === 'durchfuehrung'; const [b, setB] = useState(q.Breite ? m2(Number(q.Breite)) : ''); const [h, setH] = useState(q.Hoch ? m2(Number(q.Hoch)) : ''); const [t, setT] = useState(q.Tiefe ? m2(Number(q.Tiefe)) : ''); if (!k) return null
  const los = () => { const c: Befehl = { befehl: 'einbau_mass', guid: p.e.guid }; const v = [zahl(b), zahl(h), zahl(t)]; if (v[0]) c.breite = v[0]; if (v[1]) c.hoch = v[1]; if (rund && v[0] && !v[1]) c.hoch = v[0]; if (v[2] && !rund) c.tiefe = v[2]; if (Object.keys(c).length > 2) void p.befehl([c], `${p.e.name}: Größe geändert`) }
  return <details open={Boolean(q.Breite) || rund || ['verteiler', 'stromzaehler'].includes(String(q.Typ))}><summary>Größe</summary><div className="bt-drei" style={{ marginTop: '.35rem' }}><label className="ifc-feld">{rund ? 'Ø oder Breite (m)' : 'Breite (m)'}<input inputMode="decimal" value={b} placeholder="üblich" onChange={(x) => setB(x.target.value)} /></label><label className="ifc-feld">{rund ? 'Höhe, wenn eckig' : 'Höhe (m)'}<input inputMode="decimal" value={h} placeholder={rund ? 'rund' : 'üblich'} onChange={(x) => setH(x.target.value)} /></label>{!rund && <label className="ifc-feld">Tiefe (m)<input inputMode="decimal" value={t} placeholder="üblich" onChange={(x) => setT(x.target.value)} /></label>}</div><div className="ifc-knoepfe" style={{ marginTop: '.4rem' }}><button type="button" className="leise" disabled={p.arbeitet || !(b || h || t)} onClick={los}>Größe übernehmen</button></div></details>
}

function RaumForm(p: Props & { code: string }) {
  const r = p.sicht.raeume.find((x) => x.code === p.code)!; const [n, setN] = useState(r.name); const [k, setK] = useState(r.code); const u = r.umriss; const xs = u.map((q) => q[0]); const ys = u.map((q) => q[1]); const b0 = Math.max(...xs) - Math.min(...xs); const t0 = Math.max(...ys) - Math.min(...ys); const eck = u.length === 4; const [b, setB] = useState(m2(b0)); const [t, setT] = useState(m2(t0)); const [f, setF] = useState('')
  const kante = (rechts: boolean) => { let w = 0; let v = -Infinity; u.forEach((q, i) => { const z = u[(i + 1) % u.length]; const m = rechts ? (q[0] + z[0]) / 2 : (q[1] + z[1]) / 2; const l = rechts ? Math.abs(q[0] - z[0]) : Math.abs(q[1] - z[1]); if (l < 0.01 && m > v) { v = m; w = i } }); return w }
  const los = () => { const c: Befehl[] = []; if ((n.trim() && n.trim() !== r.name) || (k.trim() && k.trim() !== r.code)) c.push({ befehl: 'raum_aendern', code: r.code, name: n.trim() || r.name, ...(k.trim() !== r.code ? { neu: k.trim() } : {}) }); const x = zahl(b); const y = zahl(t); if (eck && (x === null || y === null || x <= 0.1 || y <= 0.1)) { setF('Bitte Maße in Metern eintragen.'); return } setF(''); const code = k.trim() || r.code; if (eck && Math.abs(x! - b0) > 6e-4) c.push({ befehl: 'raumkante_verschieben', code, kante: kante(true), um: Math.round((x! - b0) * 1e4) / 1e4 }); if (eck && Math.abs(y! - t0) > 6e-4) c.push({ befehl: 'raumkante_verschieben', code, kante: kante(false), um: Math.round((y! - t0) * 1e4) / 1e4 }); if (c.length) void p.befehl(c, `${n.trim() || r.name} geändert`) }
  const anders = n.trim() !== r.name || k.trim() !== r.code || (eck && (b !== m2(b0) || t !== m2(t0)))
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); los() }}>
    <div className="ifc-paar" style={{ gridTemplateColumns: '1fr 70px' }}><label className="ifc-feld">Raumname<input value={n} maxLength={60} onChange={(e) => setN(e.target.value)} /></label><label className="ifc-feld">Kürzel<input value={k} maxLength={2} onChange={(e) => setK(e.target.value.toUpperCase())} /></label></div>
    {eck && <div className="ifc-paar"><label className="ifc-feld">Quer (m)<input inputMode="decimal" value={b} onChange={(e) => setB(e.target.value)} /></label><label className="ifc-feld">Längs (m)<input inputMode="decimal" value={t} onChange={(e) => setT(e.target.value)} /></label></div>}{f && <p className="ifc-fehl">{f}</p>}{anders && <div className="ifc-knoepfe"><button type="submit" disabled={p.arbeitet}>Übernehmen</button></div>}
    <p className="ifc-klein">Fläche {m2(r.flaeche, 2)} m², Höhe {m2(r.hoehe)} m. Wand öffnen:</p><div className="ifc-wahl">{r.waende.map((w) => <button type="button" key={w.code} title={`${SEITE[w.seite]}, ${m2(w.laenge)} m`} onClick={() => p.zurWand(w.code)}>{w.code.split('-')[1]}</button>)}</div></form>
}
function DachForm(p: Props & { d: Dach }) {
  const { d } = p; const [n, setN] = useState(m2(d.neigung, 1)); const [h, setH] = useState(m2(d.hoehe)); const [r, setR] = useState(m2(d.richtung, 1)); const [k, setK] = useState(m2(d.dicke * 100, 1)); const [f, setF] = useState('')
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); const [a, b, c, x] = [n, h, r, k].map((t) => zahl(t.replace('−', '-'))); if (a === null || b === null || c === null || x === null) { setF('Bitte Zahlen eintragen.'); return } setF(''); void p.befehl([{ befehl: 'dach_aendern', guid: d.guid, neigung: a, hoehe: b, richtung: c, dicke: x / 100 }], `${d.name} geändert`) }}>
    <div className="ifc-paar"><label className="ifc-feld">Neigung (Grad)<input value={n} onChange={(e) => setN(e.target.value)} /></label><label className="ifc-feld">Startlinie über Boden (m)<input value={h} onChange={(e) => setH(e.target.value)} /></label></div><div className="ifc-paar"><label className="ifc-feld">Steigt nach (Grad)<input value={r} onChange={(e) => setR(e.target.value)} /></label><label className="ifc-feld">Dicke (cm)<input value={k} onChange={(e) => setK(e.target.value)} /></label></div>{f && <p className="ifc-fehl">{f}</p>}
    <div className="ifc-knoepfe"><button type="submit" disabled={p.arbeitet}>Übernehmen</button><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void p.befehl([{ befehl: 'dach_aendern', guid: d.guid, richtung: (d.richtung + 180) % 360 }], 'Richtung umgekehrt')}>Umkehren</button><button type="button" className="rot" disabled={p.arbeitet} onClick={() => { if (window.confirm(`„${d.name}“ löschen?`)) void p.befehl([{ befehl: 'dach_loeschen', guid: d.guid }], `${d.name} gelöscht`).then((x) => { if (x) p.setAuswahl([]) }) }}>Löschen</button></div></form>
}
function LeitungForm(p: Props & { e: Einbau }) {
  const { e } = p; const q = e.eigenschaften; const [z, setZ] = useState(m2(Number(q.Zone ?? 0.3))); const enden = Boolean(q.Von && q.Nach)
  return <div className="ifc-form"><p className="ifc-klein">{m2(Number(q.Laenge ?? 0), 2)} m lang{q.Weg ? ` · Weg ${String(q.Weg)}` : ''}</p>{enden && <p className="ifc-klein">Von {nameVon(p.sicht, String(q.Von))} nach {nameVon(p.sicht, String(q.Nach))}</p>}<Kreiswahl sicht={p.sicht} guids={[e.guid]} wert={e.stromkreis ?? ''} befehl={p.befehl} arbeitet={p.arbeitet} />
    {enden && <><label className="ifc-feld">Abstand zur Decke (m)<input inputMode="decimal" value={z} onChange={(x) => setZ(x.target.value)} /></label><div className="ifc-knoepfe"><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void p.befehl([{ befehl: 'leitung_aendern', guid: e.guid, zone: zahl(z) ?? 0.3 }], 'Weg neu gesucht')}>Weg neu suchen</button><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void p.befehl([{ befehl: 'leitung_aendern', guid: e.guid, direkt: true }], 'Direkter Weg')}>Direkt</button></div></>}
    <div className="ifc-knoepfe">{q.Herkunft === 'vermutet' && <button type="button" className="leise" disabled={p.arbeitet} onClick={() => void p.befehl([{ befehl: 'einbau_aendern', guid: e.guid, eigenschaften: { Herkunft: 'gemessen' } }], 'Als geprüft vermerkt')}>Verlauf ist geprüft</button>}<button type="button" className="rot" disabled={p.arbeitet} onClick={() => { if (window.confirm(`„${e.name}“ löschen?`)) void p.befehl([{ befehl: 'einbau_loeschen', guid: e.guid }], 'Leitung gelöscht').then((x) => { if (x) p.setAuswahl([]) }) }}>Löschen</button></div></div>
}
/** Fotos an einem Bauteil */
function Fotos(p: Props & { guid: string }) {
  const l = p.sicht.fotos.filter((f) => f.guid === p.guid); const [laedt, setLaedt] = useState(false)
  const datei = async (d?: File) => { if (!d) return; setLaedt(true); try { const h = await fotoHochladen(p.sicht.objekt, await verkleinern(d)); await p.befehl([{ befehl: 'foto_anlegen', datei: h.datei, guid: p.guid, name: d.name.replace(/\.[^.]+$/, '').slice(0, 60) }], 'Foto gespeichert') } catch (e) { p.onFehler((e as Error).message) } finally { setLaedt(false) } }
  return <details open={l.length > 0}><summary>Fotos{l.length ? ` (${l.length})` : ''}</summary><div className="ifc-fotos">{l.map((f) => <figure key={f.id}><a href={adresse(p.sicht.objekt, `fotos/${f.datei}`)} target="_blank" rel="noreferrer"><img src={adresse(p.sicht.objekt, `fotos/${f.datei}`)} alt={f.name} loading="lazy" /></a><figcaption>{f.name}{f.ort ? ` · ${f.ort}` : ''}<button type="button" className="ifc-mini" aria-label={`${f.name} entfernen`} disabled={p.arbeitet} onClick={() => { if (window.confirm(`Foto „${f.name}“ entfernen?`)) void p.befehl([{ befehl: 'foto_loeschen', id: f.id }], 'Foto entfernt') }}>×</button></figcaption></figure>)}</div><label className="knopf leise">{laedt ? 'Lädt …' : 'Foto hinzufügen'}<input type="file" accept="image/*" hidden disabled={laedt} onChange={(e) => { void datei(e.target.files?.[0]); e.target.value = '' }} /></label></details>
}

function Notiz({ guid, text, befehl, arbeitet }: { guid: string; text: string; befehl: Props['befehl']; arbeitet: boolean }) {
  const [t, setT] = useState(text)
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); void befehl([{ befehl: 'notiz_setzen', guid, notiz: t }], 'Notiz gespeichert') }}><label className="ifc-feld">Notiz zum Bauteil<textarea rows={2} maxLength={1000} value={t} onChange={(e) => setT(e.target.value)} /></label>{t !== text && <div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Notiz speichern</button></div>}</form>
}
