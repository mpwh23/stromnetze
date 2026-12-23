// STROM182_IFC_EIGENSCHAFTEN: alle Angaben eines Bauteils, dazu die Bearbeitung von Einbauten, Raeumen, Tueren und Fenstern.
import { useEffect, useState } from 'react'
import { bauteil, klasseName, m2, SEITE, TYPNAME, zahl, type Bauteil, type Befehl, type Seite, type Sicht } from './api'

type Props = { sicht: Sicht; auswahl: string[]; setAuswahl: (g: string[]) => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>; zurWand: (c: string) => void; zeig: (g: string[]) => void; onZu: () => void; arbeitet: boolean }
const GRUPPE: Record<string, string> = { Haus415: 'Hausmodell', Haus415_Einbau: 'Erfasst', Haus415_Notiz: 'Notiz', Haus415_Stromkreis: 'Stromkreis', Haus415_Schutz: 'Schutzgerät' }
const wert = (v: unknown) => typeof v === 'number' ? (Number.isInteger(v) ? String(v) : m2(v)) : typeof v === 'boolean' ? (v ? 'ja' : 'nein') : String(v ?? '')
const MASSE: Record<string, string> = { X: 'Ost–West', Y: 'Nord–Süd', Hoehe: 'Höhe', Unterkante: 'Unterkante', Oberkante: 'Oberkante', Volumen: 'Volumen' }

export default function Eigenschaften(p: Props) {
  const { sicht, auswahl } = p; const guid = auswahl.length === 1 ? auswahl[0] : null
  const [b, setB] = useState<Bauteil | null>(null); const [fehler, setFehler] = useState('')
  useEffect(() => { let da = true; setFehler(''); if (!guid) { setB(null); return } setB((v) => (v?.guid === guid ? v : null)); bauteil(sicht.objekt, guid).then((x) => { if (da) setB(x) }, (e: Error) => { if (da) setFehler(e.message) }); return () => { da = false } }, [guid, sicht])
  if (!auswahl.length) return null
  const e = sicht.einbauten.find((x) => x.guid === guid); const r = sicht.raeume.find((x) => x.guid === guid); const o = sicht.oeffnungen.find((x) => x.guid === guid); const viele = sicht.koerper.filter((k) => auswahl.includes(k.guid)); const eigene = sicht.einbauten.filter((x) => auswahl.includes(x.guid))
  const anzahl = new Map<string, number>(); viele.forEach((k) => anzahl.set(klasseName(k.klasse), (anzahl.get(klasseName(k.klasse)) ?? 0) + 1))
  return (
    <aside className="ifc-eigen" aria-label="Eigenschaften">
      <header><h3>{guid ? b?.lang ? `${b.name} ${b.lang}` : b?.name ?? '…' : `${auswahl.length} Bauteile`}</h3><button type="button" className="ifc-zu" aria-label="Schließen" onClick={p.onZu}>×</button></header>
      {fehler && <p className="ifc-fehl">{fehler}</p>}
      {!guid && <><dl>{[...anzahl].map(([n, z]) => <div key={n}><dt>{n}</dt><dd>{z}</dd></div>)}</dl>{eigene.length > 0 && <Kreiswahl sicht={sicht} guids={eigene.map((x) => x.guid)} wert="" befehl={p.befehl} arbeitet={p.arbeitet} />}</>}
      {b && <>
        <p className="ifc-art">{klasseName(b.klasse)}{b.geschoss ? ` · ${b.geschoss}` : ''}<br /><small>{b.klasse}</small></p>
        {b.beschreibung && <p>{b.beschreibung}</p>}
        <button type="button" className="ifc-alles" onClick={() => p.zeig([b.guid])}>Im 3D zeigen</button>
        {e && <EinbauForm key={`${e.guid}-${sicht.version}`} {...p} guid={e.guid} />}
        {r && <RaumForm key={`${r.guid}-${sicht.version}`} {...p} code={r.code} />}
        {o?.inwand && <Schieben key={o.guid} {...p} guid={o.guid} quer={(o.loch ?? [o.min, o.max])[1][0] - (o.loch ?? [o.min, o.max])[0][0] >= (o.loch ?? [o.min, o.max])[1][1] - (o.loch ?? [o.min, o.max])[0][1]} masse={o.loch ? `${m2(Math.max(o.loch[1][0] - o.loch[0][0], o.loch[1][1] - o.loch[0][1]) === o.loch[1][0] - o.loch[0][0] ? o.loch[1][0] - o.loch[0][0] : o.loch[1][1] - o.loch[0][1])} × ${m2(o.loch[1][2] - o.loch[0][2])} m` : ''} />}
        {b.masse && <details open><summary>Abmessungen</summary><dl>{Object.entries(b.masse).filter(([k, v]) => k !== 'Volumen' || v >= 0.001).map(([k, v]) => <div key={k}><dt>{MASSE[k] ?? k}</dt><dd>{m2(v)} {k === 'Volumen' ? 'm³' : 'm'}</dd></div>)}{b.material && <div><dt>Material</dt><dd>{b.material}</dd></div>}</dl></details>}
        {Object.entries(b.eigenschaften).map(([n, w]) => <details open key={n}><summary>{GRUPPE[n] ?? n}</summary><dl>{Object.entries(w).filter(([, v]) => v !== null && v !== '').map(([k, v]) => <div key={k} className={k === 'Annahme' ? 'annahme' : ''}><dt>{k.replace(/_/g, ' ')}</dt><dd>{k === 'Typ' ? TYPNAME[String(v)] ?? wert(v) : k === 'Von' || k === 'Nach' ? sicht.einbauten.find((x) => x.guid === v)?.name ?? 'nicht mehr vorhanden' : wert(v)}</dd></div>)}</dl></details>)}
        {b.gruppen.length > 0 && <details open><summary>Gehört zu</summary><ul>{b.gruppen.map((g) => <li key={g}>{g}</li>)}</ul></details>}
        <Notiz key={`n-${b.guid}-${String(b.eigenschaften.Haus415_Notiz?.Notiz ?? '')}`} guid={b.guid} text={String(b.eigenschaften.Haus415_Notiz?.Notiz ?? '')} befehl={p.befehl} arbeitet={p.arbeitet} />
        <p className="ifc-guid">GUID {b.guid}</p>
      </>}
    </aside>
  )
}

export function Kreiswahl({ sicht, guids, wert: w, befehl, arbeitet }: { sicht: Sicht; guids: string[]; wert: string; befehl: Props['befehl']; arbeitet: boolean }) {
  return <label className="ifc-feld">Stromkreis<select value={w} disabled={arbeitet || !sicht.stromkreise.length} onChange={(e) => { if (e.target.value) void befehl(guids.map((guid) => ({ befehl: 'kreis_zuordnen', guid, kreis: e.target.value })), `Stromkreis ${e.target.value} zugeordnet`) }}><option value="">{sicht.stromkreise.length ? 'noch offen' : 'noch keine Kreise angelegt'}</option>{sicht.stromkreise.map((k) => <option key={k.guid}>{k.name}</option>)}</select></label>
}

function EinbauForm(p: Props & { guid: string }) {
  const e = p.sicht.einbauten.find((x) => x.guid === p.guid)!; const q = e.eigenschaften; const [name, setName] = useState(e.name); const [l, setL] = useState(m2(Number(q.Abstand_links ?? 0))); const [h, setH] = useState(m2(Number(q.Hoehe ?? 0))); const [ort, setOrt] = useState(String(q.Ort)); const [f, setF] = useState('')
  const raum = p.sicht.raeume.find((r) => r.code === q.Raum); const lage = Boolean(e.seite); const anders = name.trim() !== e.name || (lage && (ort !== q.Ort || zahl(l) !== Number(q.Abstand_links) || zahl(h) !== Number(q.Hoehe)))
  const sichern = () => { const a = zahl(l); const b = zahl(h); if (lage && (a === null || b === null)) { setF('Maße bitte als Zahl in Metern.'); return } setF(''); const c: Befehl[] = []; if (name.trim() && name.trim() !== e.name) c.push({ befehl: 'einbau_aendern', guid: e.guid, name: name.trim() }); if (lage && (ort !== q.Ort || a !== q.Abstand_links || b !== q.Hoehe)) c.push({ befehl: 'einbau_verschieben', guid: e.guid, ort, links: a, hoehe: b }); void p.befehl(c, `${e.name} geändert`) }
  return <form className="ifc-form" onSubmit={(x) => { x.preventDefault(); sichern() }}>
    <label className="ifc-feld">Name<input value={name} maxLength={80} onChange={(x) => setName(x.target.value)} /></label>
    {lage && <><label className="ifc-feld">Wand<select value={ort} onChange={(x) => setOrt(x.target.value)}>{raum?.waende.map((w) => <option key={w.code} value={w.code}>{w.code} · {SEITE[w.seite]} · {m2(w.laenge)} m</option>)}</select></label><div className="ifc-paar"><label className="ifc-feld">Von links<input inputMode="decimal" value={l} onChange={(x) => setL(x.target.value)} /></label><label className="ifc-feld">Höhe<input inputMode="decimal" value={h} onChange={(x) => setH(x.target.value)} /></label></div></>}
    <Kreiswahl sicht={p.sicht} guids={[e.guid]} wert={e.stromkreis ?? ''} befehl={p.befehl} arbeitet={p.arbeitet} />
    {f && <p className="ifc-fehl">{f}</p>}
    <div className="ifc-knoepfe">{anders && <button type="submit" disabled={p.arbeitet}>Speichern</button>}{lage && <button type="button" className="leise" onClick={() => p.zurWand(String(q.Ort))}>Wandansicht</button>}<button type="button" className="rot" disabled={p.arbeitet} onClick={() => { if (window.confirm(`„${e.name}“ löschen?`)) void p.befehl([{ befehl: 'einbau_loeschen', guid: e.guid }], `${e.name} gelöscht`).then((r) => { if (r) p.setAuswahl([]) }) }}>Löschen</button></div>
  </form>
}

function RaumForm(p: Props & { code: string }) {
  const r = p.sicht.raeume.find((x) => x.code === p.code)!; const [n, setN] = useState(r.name)
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); if (n.trim() && n.trim() !== r.name) void p.befehl([{ befehl: 'raum_aendern', code: r.code, name: n.trim() }], `Raum ${r.code} umbenannt`) }}>
    <label className="ifc-feld">Raumname<input value={n} maxLength={60} onChange={(e) => setN(e.target.value)} /></label>{n.trim() !== r.name && <div className="ifc-knoepfe"><button type="submit" disabled={p.arbeitet}>Speichern</button></div>}
    <p className="ifc-klein">Fläche {m2(r.flaeche, 2)} m². Wände:</p><div className="ifc-wahl">{r.waende.map((w) => <button type="button" key={w.code} title={`${SEITE[w.seite]}, ${m2(w.laenge)} m`} onClick={() => p.zurWand(w.code)}>{w.code.split('-')[1]}</button>)}</div></form>
}

function Schieben(p: Props & { guid: string; quer: boolean; masse: string }) {
  const [cm, setCm] = useState('1'); const [f, setF] = useState(''); const los = (r: Seite) => { const v = zahl(cm); if (!v || v <= 0) { setF('Bitte ein Maß in cm eintragen.'); return } setF(''); void p.befehl([{ befehl: 'oeffnung_verschieben', guid: p.guid, um: Math.round(v * 10) / 1000, richtung: r }], `Öffnung um ${cm} cm nach ${SEITE[r]} verschoben`) }
  return <div className="ifc-form"><p className="ifc-klein">Rohbauöffnung {p.masse}</p><label className="ifc-feld">Verschieben um (cm)<input inputMode="decimal" value={cm} onChange={(e) => setCm(e.target.value)} /></label><div className="ifc-knoepfe">{(p.quer ? ['O', 'W'] as Seite[] : ['N', 'S'] as Seite[]).map((r) => <button type="button" key={r} className="leise" disabled={p.arbeitet} onClick={() => los(r)}>nach {SEITE[r]}</button>)}</div>{f && <p className="ifc-fehl">{f}</p>}</div>
}

function Notiz({ guid, text, befehl, arbeitet }: { guid: string; text: string; befehl: Props['befehl']; arbeitet: boolean }) {
  const [t, setT] = useState(text)
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); void befehl([{ befehl: 'notiz_setzen', guid, notiz: t }], 'Notiz gespeichert') }}><label className="ifc-feld">Notiz zum Bauteil<textarea rows={2} maxLength={1000} value={t} onChange={(e) => setT(e.target.value)} /></label>{t !== text && <div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Notiz speichern</button></div>}</form>
}
