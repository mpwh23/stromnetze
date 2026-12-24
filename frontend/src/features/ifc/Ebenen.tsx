// STROM184_EBENEN: Geschosse auswaehlen, anlegen, benennen, Hoehen setzen, loeschen; Nachbargeschosse einblenden.
import { useState } from 'react'
import StromIcon from '../../components/StromIcon'
import { m2, zahl, type Befehl, type Geschoss, type Sicht } from './api'

export type Sichtweise = 'solo' | 'nachbar' | 'alle'
type Props = { sicht: Sicht; aktiv: string; setAktiv: (g: string) => void; weise: Sichtweise; setWeise: (w: Sichtweise) => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>; arbeitet: boolean }
const NAMEN = ['Kellergeschoss', 'Erdgeschoss', 'Obergeschoss', 'Dachgeschoss', 'Spitzboden']

export default function Ebenen(p: Props) {
  const { sicht } = p; const [offen, setOffen] = useState(false); const [bearb, setBearb] = useState<string | null>(null); const l = [...sicht.geschosse].reverse()
  const neu = async (lage: 'oben' | 'unten') => { const da = sicht.geschosse.map((g) => g.name); const i = lage === 'oben' ? NAMEN.indexOf(da[da.length - 1]) + 1 : NAMEN.indexOf(da[0]) - 1; const v = NAMEN[i] && !da.includes(NAMEN[i]) ? NAMEN[i] : `Ebene ${da.length + 1}`; const n = window.prompt(`Name des neuen Geschosses ${lage === 'oben' ? 'ganz oben' : 'ganz unten'}`, v)?.trim(); if (!n) return; const r = await p.befehl([{ befehl: 'geschoss_anlegen', name: n, lage }], `${n} angelegt`); if (r) p.setAktiv(n) }
  return (
    <div className="bp-ebenen" role="group" aria-label="Geschosse">
      <div className="bp-ebenen-liste">{l.map((g) => <button type="button" key={g.guid} className={g.name === p.aktiv ? 'an' : ''} aria-pressed={g.name === p.aktiv} title={`${g.name}, Fußboden ${m2(g.okff)} m`} onClick={() => p.setAktiv(g.name)}>{offen ? g.name : g.kurz}</button>)}</div>
      <button type="button" className="bp-mehr" aria-expanded={offen} title="Geschosse bearbeiten" onClick={() => { setOffen(!offen); setBearb(null) }}><StromIcon name={offen ? 'chevron-left' : 'layers-all'} size={16} /></button>
      {offen && <div className="bp-ebenen-mehr">
        <div className="ifc-wahl" title="Nachbargeschosse als Umriss einblenden">{([['solo', 'Nur dieses'], ['nachbar', 'Mit Nachbarn'], ['alle', 'Alle']] as const).map(([k, t]) => <button type="button" key={k} className={p.weise === k ? 'an' : ''} onClick={() => p.setWeise(k)}>{t}</button>)}</div>
        <div className="ifc-knoepfe"><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void neu('oben')}>+ darüber</button><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void neu('unten')}>+ darunter</button><button type="button" className="leise" onClick={() => setBearb(bearb ? null : sicht.geschosse.find((g) => g.name === p.aktiv)?.guid ?? null)}>Bearbeiten</button></div>
        {bearb && sicht.geschosse.filter((g) => g.name === p.aktiv).map((g) => <Form key={`${g.guid}-${sicht.version}`} {...p} g={g} />)}
      </div>}
    </div>
  )
}
function Form(p: Props & { g: Geschoss }) {
  const { g, sicht } = p; const [n, setN] = useState(g.name); const [h, setH] = useState(m2(g.hoehe)); const [b, setB] = useState(m2(g.boden * 100, 1).replace(/,0$/, '')); const [o, setO] = useState(m2(g.okff)); const [f, setF] = useState(''); const i = sicht.geschosse.findIndex((x) => x.guid === g.guid); const nachbarn = sicht.geschosse.filter((x) => x.guid !== g.guid)
  const los = () => { const [x, y, z] = [h, b, o].map((t) => zahl(t.replace('−', '-'))); if (x === null || y === null || z === null) { setF('Bitte Zahlen eintragen.'); return } setF(''); const c: Befehl = { befehl: 'geschoss_aendern', guid: g.guid }; if (n.trim() !== g.name) c.name = n.trim(); if (Math.abs(x - g.hoehe) > 5e-4) c.hoehe = x; if (Math.abs(y / 100 - g.boden) > 5e-4) c.boden = y / 100; if (Math.abs(z - g.okff) > 5e-4) c.okff = z; if (Object.keys(c).length > 2) void p.befehl([c], `${n.trim()} geändert`).then((r) => { if (r && c.name) p.setAktiv(String(c.name)) }) }
  return <form className="bp-ebenen-form" onSubmit={(e) => { e.preventDefault(); los() }}>
    <label className="ifc-feld">Name<input value={n} maxLength={60} onChange={(e) => setN(e.target.value)} /></label>
    <div className="ifc-paar"><label className="ifc-feld">Lichte Höhe (m)<input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)} /></label><label className="ifc-feld">Boden dick (cm)<input inputMode="decimal" value={b} onChange={(e) => setB(e.target.value)} disabled={!g.auto} /></label></div>
    <label className="ifc-feld">Fußboden liegt auf (m)<input value={o} onChange={(e) => setO(e.target.value)} /></label>{!g.auto && <p className="ifc-klein">Eingelesenes Geschoss: Boden und Decken sind eigene Bauteile und bleiben, wie sie sind.</p>}
    {f && <p className="ifc-fehl">{f}</p>}<div className="ifc-knoepfe"><button type="submit" disabled={p.arbeitet}>Übernehmen</button>{Math.abs(g.okff) > 0.0005 && <button type="button" className="leise" disabled={p.arbeitet} title="Dieses Geschoss auf Höhe 0 legen, alle anderen wandern mit" onClick={() => void p.befehl([{ befehl: 'nullhoehe', guid: g.guid }], `${g.name} ist jetzt die Nullhöhe`)}>Nullhöhe hier</button>}</div>
    {nachbarn.length > 0 && <><label className="ifc-feld">Aus einem anderen Geschoss übernehmen<select value="" disabled={p.arbeitet} onChange={(e) => { const [von, was] = e.target.value.split('|'); if (von) void p.befehl([{ befehl: 'geschoss_kopieren', von, nach: g.guid, was }], 'Übernommen') }}><option value="">wählen …</option>{nachbarn.flatMap((x) => [<option key={`${x.guid}a`} value={`${x.guid}|aussenwand`}>Außenwände aus {x.name}</option>, <option key={`${x.guid}b`} value={`${x.guid}|alles`}>Alle Wände und Räume aus {x.name}</option>])}</select></label></>}
    <div className="ifc-knoepfe"><button type="button" className="leise" disabled={p.arbeitet} onClick={() => void p.befehl([{ befehl: 'raeume_erkennen', geschoss: g.guid }], 'Räume erkannt')}>Räume erkennen</button><button type="button" className="rot" disabled={p.arbeitet || sicht.geschosse.length < 2} onClick={() => { const z = sicht.koerper.filter((k) => k.geschoss === g.name).length; if (window.confirm(`„${g.name}“${z ? ` mit ${z} Bauteilen` : ''} löschen?`)) void p.befehl([{ befehl: 'geschoss_loeschen', guid: g.guid, inhalt: true }], `${g.name} gelöscht`).then((r) => { if (r) p.setAktiv(sicht.geschosse[i ? i - 1 : 1].name) }) }}>Geschoss löschen</button></div>
  </form>
}
