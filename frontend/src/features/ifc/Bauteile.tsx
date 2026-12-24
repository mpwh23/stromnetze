// STROM184_BAUTEIL: Bauteile eines eingelesenen Modells nachbessern (Name, Mass, Lage, loeschen) und Annahmen bestaetigen.
import { useState } from 'react'
import StromIcon from '../../components/StromIcon'
import { kasten, treppenstufen, type Treppenform, type Treppenmass } from './geo'
import { klasseName, m2, zahl, type Annahme, type Bauteil, type Befehl, type Punkt2, type Sicht, type Treppe } from './api'

type Tun = (l: Befehl[], was: string) => Promise<string[] | null>
const z = (t: string) => zahl(t.replace('−', '-'))

/** Eine angenommene Angabe: stimmt, oder Ergebnis eintragen */
export function AnnahmeForm({ a, befehl, arbeitet }: { a: Pick<Annahme, 'guid' | 'name' | 'text'>; befehl: Tun; arbeitet: boolean }) {
  const [t, setT] = useState(''); const los = (e: string) => void befehl([{ befehl: 'annahme_klaeren', guid: a.guid, ergebnis: e }], `Annahme geklärt: ${a.name}`)
  return <form className="ann" onSubmit={(e) => { e.preventDefault(); if (t.trim()) los(t.trim()) }}><p><b>Angenommen:</b> {a.text}</p><div className="ann-zeile"><input value={t} maxLength={400} placeholder="Gemessen: …" aria-label="Ergebnis" onChange={(e) => setT(e.target.value)} />{t.trim() ? <button type="submit" disabled={arbeitet}>Speichern</button> : <button type="button" className="leise" disabled={arbeitet} onClick={() => los('stimmt')}>Stimmt so</button>}</div></form>
}

/** Himmelsrichtung einer Modellachse */
const nach = (nord: Punkt2, dx: number, dy: number) => { const a = dx * nord[0] + dy * nord[1]; const b = dx * nord[1] - dy * nord[0]; return Math.abs(a) >= Math.abs(b) ? (a >= 0 ? 'Nord' : 'Süd') : b >= 0 ? 'Ost' : 'West' }
export function BauteilForm({ b, befehl, arbeitet, setAuswahl, leitungen, nord }: { nord: Punkt2; b: Bauteil; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void; leitungen: number }) {
  const [xp, xm, yp, ym] = [nach(nord, 1, 0), nach(nord, -1, 0), nach(nord, 0, 1), nach(nord, 0, -1)]; const SEITEN: Record<'x' | 'y' | 'z', [string, string, string]> = { x: [`${xm}–${xp}`, `${xm}seite`, `${xp}seite`], y: [`${ym}–${yp}`, `${ym}seite`, `${yp}seite`], z: ['Höhe', 'Unterkante', 'Oberkante'] }
  const [n, setN] = useState(b.name ?? ''); const alt = { x: b.masse?.X ?? 0, y: b.masse?.Y ?? 0, z: b.masse?.Hoehe ?? 0 }; const [m, setM] = useState({ x: m2(alt.x), y: m2(alt.y), z: m2(alt.z) }); const [fest, setFest] = useState<Record<string, string>>({ x: 'min', y: 'min', z: b.klasse === 'IfcSlab' ? 'max' : 'min' }); const [d, setD] = useState({ dx: '', dy: '', dz: '' }); const [f, setF] = useState(''); const treppe = b.klasse.startsWith('IfcStair')
  const los = () => {
    const c: Befehl[] = []; if (n.trim() && n.trim() !== b.name) c.push({ befehl: 'bauteil_aendern', guid: b.guid, name: n.trim() })
    if (!treppe) for (const k of ['x', 'y', 'z'] as const) { const v = z(m[k]); if (v === null || v <= 0) { setF('Maße bitte als Zahl in Metern.'); return } if (Math.abs(v - alt[k]) > 6e-4) c.push({ befehl: 'bauteil_mass', guid: b.guid, achse: k, mass: v, fest: fest[k] }) }
    const q: Record<string, number> = {}; for (const k of ['dx', 'dy', 'dz'] as const) if (d[k].trim()) { const v = z(d[k]); if (v === null) { setF('Verschiebung bitte als Zahl in cm.'); return } if (v) q[k] = v / 100 } if (Object.keys(q).length) c.push({ befehl: 'bauteil_schieben', guid: b.guid, ...q }); setF('')
    if (c.length) void befehl(c, `${n.trim() || b.name} geändert`)
  }
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); los() }}>
    <label className="ifc-feld">Name<input value={n} maxLength={120} onChange={(e) => setN(e.target.value)} /></label>
    <details><summary>Maße und Lage ändern</summary><div className="bt-form">{!treppe && (['x', 'y', 'z'] as const).map((k) => <div key={k} className="ifc-paar"><label className="ifc-feld">{SEITEN[k][0]} (m)<input inputMode="decimal" value={m[k]} onChange={(e) => setM({ ...m, [k]: e.target.value })} /></label><label className="ifc-feld">stehen bleibt<select value={fest[k]} onChange={(e) => setFest({ ...fest, [k]: e.target.value })}><option value="min">{SEITEN[k][1]}</option><option value="max">{SEITEN[k][2]}</option><option value="mitte">Mitte</option></select></label></div>)}{treppe && <p className="ifc-klein">Stufen lassen sich nicht strecken. Für eine andere Treppe diese löschen und im Blueprint neu zeichnen.</p>}
      <div className="bt-drei">{([['dx', `nach ${xp} (cm)`], ['dy', `nach ${yp} (cm)`], ['dz', 'nach oben (cm)']] as const).map(([k, t]) => <label key={k} className="ifc-feld">{t}<input inputMode="decimal" value={d[k]} placeholder="0" onChange={(e) => setD({ ...d, [k]: e.target.value })} /></label>)}</div></div></details>
    {f && <p className="ifc-fehl">{f}</p>}<div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Übernehmen</button><button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${b.name}“ löschen?${leitungen ? ` ${leitungen} Verbindungen gehen mit.` : ''}`)) void befehl([{ befehl: 'bauteil_loeschen', guid: b.guid, leitungen: true }], `${b.name} gelöscht`).then((r) => { if (r) setAuswahl([]) }) }}>Löschen</button></div></form>
}

/** Alle offenen Annahmen des Modells */
export function Annahmen({ sicht, zeig, befehl, arbeitet }: { sicht: Sicht; zeig: (g: string) => void; befehl: Tun; arbeitet: boolean }) {
  const [offen, setOffen] = useState<string | null>(null); if (!sicht.annahmen.length) return <p className="ifc-klein">Alle Angaben im Modell sind bestätigt.</p>
  return <><p className="ifc-klein">Diese Angaben wurden beim Zeichnen angenommen. Nachsehen, dann bestätigen oder das Ergebnis eintragen.</p><ul className="pk-liste">{sicht.annahmen.map((a) => <li key={a.guid}><span /><div><button type="button" onClick={() => setOffen(offen === a.guid ? null : a.guid)}><b>{a.name || klasseName(a.klasse)}</b><small>{a.text}{a.geschoss ? ` · ${a.geschoss}` : ''}</small></button>{offen === a.guid && <AnnahmeForm key={a.guid + a.text} a={a} befehl={befehl} arbeitet={arbeitet} />}</div><button type="button" className="ifc-mini" title="In 3D zeigen" aria-label="In 3D zeigen" onClick={() => zeig(a.guid)}><StromIcon name="target" size={16} /></button></li>)}</ul></>
}

export const TREPPENFORM: Record<Treppenform, [string, string]> = { gerade: ['Gerade', 'STRAIGHT_RUN_STAIR'], viertel: ['Viertelgewendelt', 'QUARTER_WINDING_STAIR'], halb: ['Halbgewendelt', 'HALF_WINDING_STAIR'], podest: ['Mit Eckpodest', 'QUARTER_TURN_STAIR'], halbpodest: ['Mit zwei Podesten', 'HALF_TURN_STAIR'] }
/** Gemerktes Mass, solange es zur Zeichnung passt */
const nahe = (a: number | undefined, b: number) => (a !== undefined && Math.abs(a - b) < 0.02 ? a : Math.round(b * 1000) / 1000)
/** Treppe nach Angaben neu aufbauen: Form, Masse, Drehung, Laufrichtung */
export function TreppeForm({ t, sicht, befehl, arbeitet, setAuswahl }: { t: Treppe; sicht: Sicht; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void }) {
  const [x0, y0, x1, y1] = kasten(t.stufen.flatMap((s) => s.umriss)); const quer0 = Math.round((t.mass?.dreh ?? 0) / 90) % 2 !== 0
  const start: Treppenmass & { offen: boolean } = { form: 'gerade', lauf: 0.9, wendel: 3, spiegeln: false, dreh: 0, umkehren: false, offen: false, steigungen: t.stufen.length + 1, ...(t.mass ?? {}), breite: nahe(t.mass?.breite, quer0 ? y1 - y0 : x1 - x0), tiefe: nahe(t.mass?.tiefe, quer0 ? x1 - x0 : y1 - y0) }
  const [m, setM] = useState(start); const [n, setN] = useState(t.name); const [z2, setZ] = useState({ breite: m2(start.breite), tiefe: m2(start.tiefe), lauf: m2(start.lauf) }); const [f, setF] = useState('')
  const g = sicht.geschosse.findIndex((q) => q.name === t.geschoss); const hoch = g >= 0 && sicht.geschosse[g + 1] ? sicht.geschosse[g + 1].okff - sicht.geschosse[g].okff : Math.max(...t.stufen.map((s) => s.z)) - (sicht.geschosse[g]?.okff ?? 0); const r = hoch / m.steigungen
  const bauen = (q: typeof m, was: string) => { const st = treppenstufen(q, (x0 + x1) / 2, (y0 + y1) / 2); return befehl([{ befehl: 'treppe_aendern', guid: t.guid, name: n.trim() || t.name, stufen: st, steigungen: st.length + 1, form: TREPPENFORM[q.form][1], offen: q.offen, mass: q }], was) }
  const los = () => { const [b, d, l] = [z(z2.breite), z(z2.tiefe), z(z2.lauf)]; if (!b || !d || !l || b < 0.4 || d < 0.4 || l < 0.4) { setF('Maße bitte in Metern, mindestens 0,40.'); return } setF(''); if (!t.mass && !window.confirm('Die Stufen aus dem eingelesenen Modell werden ersetzt. Fortfahren?')) return; void bauen({ ...m, breite: b, tiefe: d, lauf: l }, `${t.name} neu aufgebaut`) }
  return <form className="ifc-form" onSubmit={(e) => { e.preventDefault(); if (n.trim() && n.trim() !== t.name && JSON.stringify(m) === JSON.stringify(start) && z2.breite === m2(start.breite) && z2.tiefe === m2(start.tiefe) && z2.lauf === m2(start.lauf)) void befehl([{ befehl: 'treppe_aendern', guid: t.guid, name: n.trim() }], 'Name geändert'); else los() }}>
    {!t.mass && <p className="ifc-klein">Diese Treppe kommt aus dem eingelesenen Modell. „Neu aufbauen“ ersetzt ihre Stufen durch die Angaben hier, die Grundfläche bleibt.</p>}
    <label className="ifc-feld">Name<input value={n} maxLength={120} onChange={(e) => setN(e.target.value)} /></label>
    <label className="ifc-feld">Form<select value={m.form} onChange={(e) => setM({ ...m, form: e.target.value as Treppenform })}>{Object.entries(TREPPENFORM).map(([k, v]) => <option key={k} value={k}>{v[0]}</option>)}</select></label>
    <div className="ifc-paar"><label className="ifc-feld">Breite quer zum Antritt (m)<input inputMode="decimal" value={z2.breite} onChange={(e) => setZ({ ...z2, breite: e.target.value })} /></label><label className="ifc-feld">Länge in Laufrichtung (m)<input inputMode="decimal" value={z2.tiefe} onChange={(e) => setZ({ ...z2, tiefe: e.target.value })} /></label></div>
    <div className="ifc-paar"><label className="ifc-feld">Steigungen<input type="number" min={2} max={40} value={m.steigungen} onChange={(e) => setM({ ...m, steigungen: Math.max(2, Math.min(40, Number(e.target.value) || 2)) })} /></label>{m.form !== 'gerade' ? <label className="ifc-feld">Laufbreite (m)<input inputMode="decimal" value={z2.lauf} onChange={(e) => setZ({ ...z2, lauf: e.target.value })} /></label> : <span />}</div>
    {(m.form === 'viertel' || m.form === 'halb') && <label className="ifc-feld">Stufen je Ecke<input type="number" min={2} max={6} value={m.wendel} onChange={(e) => setM({ ...m, wendel: Math.max(2, Math.min(6, Number(e.target.value) || 3)) })} /></label>}
    <p className={r < 0.14 || r > 0.21 ? 'ifc-fehl' : 'ifc-klein'}>{m.steigungen} Steigungen je {m2(r * 100, 1)} cm</p><label className="ifc-haken"><input type="checkbox" checked={m.offen} onChange={(e) => setM({ ...m, offen: e.target.checked })} />offene Stufen</label>
    {t.mass && <div className="ifc-knoepfe"><button type="button" className="leise" disabled={arbeitet} onClick={() => void bauen({ ...start, dreh: (start.dreh + 90) % 360 }, 'Treppe gedreht')}>Drehen</button><button type="button" className="leise" disabled={arbeitet} onClick={() => void bauen({ ...start, spiegeln: !start.spiegeln }, 'Treppe gespiegelt')}>Spiegeln</button><button type="button" className="leise" disabled={arbeitet} onClick={() => void bauen({ ...start, umkehren: !start.umkehren }, 'Laufrichtung umgekehrt')}>Richtung umkehren</button></div>}
    {f && <p className="ifc-fehl">{f}</p>}<div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>{t.mass ? 'Übernehmen' : 'Neu aufbauen'}</button><button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${t.name}“ löschen?`)) void befehl([{ befehl: 'bauteil_loeschen', guid: t.guid, leitungen: true }], `${t.name} gelöscht`).then((x) => { if (x) setAuswahl([]) }) }}>Löschen</button></div></form>
}
