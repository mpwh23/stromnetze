// STROM183_IFC_BAUEN: Waende, Tueren, Fenster und Durchgaenge anlegen und aendern.
import { useEffect, useMemo, useState } from 'react'
import { m2, SEITE, zahl, type Befehl, type Oeffnung, type Punkt2, type Seite, type Sicht, type Stelle, type Wand } from './api'

type Tun = (l: Befehl[], was: string) => Promise<string[] | null>

const komma = (v: number) => m2(v).replace('−', '-')
const cm = (v: number) => String(Math.round(v * 1000) / 10).replace('.', ',')

function Anschlag(p: { band: string; auf: string; setBand: (v: string) => void; setAuf: (v: string) => void; raum: string }) { return <div className="ifc-paar"><label className="ifc-feld">Bänder (Blick aus {p.raum})<select value={p.band} onChange={(e) => p.setBand(e.target.value)}><option value="links">links</option><option value="rechts">rechts</option></select></label><label className="ifc-feld">Geht auf<select value={p.auf} onChange={(e) => p.setAuf(e.target.value)}><option value="raum">nach {p.raum}</option><option value="hinaus">zur anderen Seite</option></select></label></div> }

export function WandForm({ sicht, guid, befehl, arbeitet, setAuswahl }: { sicht: Sicht; guid: string; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void }) {
  const w = sicht.waende.find((x) => x.guid === guid)!; const nordX = Math.abs(sicht.nord[0]) > 0.5; const [ns, ow]: Seite[][] = [['N', 'S'], ['O', 'W']]; const quer = (w.laengs === 'x') !== nordX ? ns : ow; const laengs = quer === ns ? ow : ns; const frei = quer.filter((s) => !w.aussen.includes(s))
  const [um, setUm] = useState('5'); const [d, setD] = useState(cm(w.dicke)); const [seite, setSeite] = useState<string>(frei.length === 2 ? 'mitte' : frei[0] ?? 'mitte'); const [en, setEn] = useState('10'); const [h, setH] = useState(m2(w.hoehe)); const [f, setF] = useState('')
  const zahlCm = (t: string) => { const v = zahl(t); if (!v || v <= 0) { setF('Bitte ein Maß in cm eintragen.'); return null } setF(''); return Math.round(v * 10) / 1000 }
  const tueren = w.oeffnungen.length
  return <div className="ifc-form"><p className="ifc-klein">{m2(w.laenge)} m lang · {cm(w.dicke)} cm dick · {m2(w.hoehe)} m hoch{tueren ? ` · ${tueren} Öffnung${tueren > 1 ? 'en' : ''}` : ''}</p>
    {w.fest ? <p className="ifc-klein">Außenwand: Verschieben und Löschen sind gesperrt, weil Decken und Dach daran hängen. Türen und Fenster lassen sich einsetzen.</p> : <><label className="ifc-feld">Verschieben um (cm)<input inputMode="decimal" value={um} onChange={(e) => setUm(e.target.value)} /></label><div className="ifc-knoepfe">{quer.map((s) => <button type="button" key={s} className="leise" disabled={arbeitet} onClick={() => { const v = zahlCm(um); if (v) void befehl([{ befehl: 'wand_verschieben', guid, um: v, richtung: s }], `Wand um ${um} cm nach ${SEITE[s]} verschoben`) }}>nach {SEITE[s]}</button>)}</div></>}
    {frei.length > 0 && <div className="ifc-paar"><label className="ifc-feld">Dicke (cm)<input inputMode="decimal" value={d} onChange={(e) => setD(e.target.value)} /></label><label className="ifc-feld">Es bewegt sich<select value={seite} onChange={(e) => setSeite(e.target.value)}>{frei.length === 2 && <option value="mitte">beide Seiten</option>}{frei.map((s) => <option key={s} value={s}>Seite {SEITE[s]}</option>)}</select></label></div>}
    {d !== cm(w.dicke) && <div className="ifc-knoepfe"><button type="button" disabled={arbeitet} onClick={() => { const v = zahlCm(d); if (v) void befehl([{ befehl: 'wand_dicke', guid, dicke: v, seite }], `Wanddicke auf ${d} cm geändert`) }}>Dicke übernehmen</button></div>}
    {!w.fest && <details><summary>Länge und Höhe</summary><label className="ifc-feld">Freies Ende um (cm)<input inputMode="decimal" value={en} onChange={(e) => setEn(e.target.value)} /></label><div className="ifc-knoepfe">{laengs.flatMap((s) => [1, -1].map((v) => <button type="button" key={s + v} className="leise" disabled={arbeitet} onClick={() => { const x = zahlCm(en); if (x) void befehl([{ befehl: 'wand_ende', guid, seite: s, um: x * v }], `Wandende ${SEITE[s]} ${v > 0 ? 'verlängert' : 'gekürzt'}`) }}>{SEITE[s]} {v > 0 ? '+' : '−'}</button>))}</div>
      <label className="ifc-feld">Höhe (m)<input inputMode="decimal" value={h} onChange={(e) => setH(e.target.value)} /></label>{h !== m2(w.hoehe) && <div className="ifc-knoepfe"><button type="button" disabled={arbeitet} onClick={() => { const v = zahl(h); if (v) void befehl([{ befehl: 'wand_hoehe', guid, hoehe: v }], 'Wandhöhe geändert') }}>Höhe übernehmen</button></div>}</details>}
    {f && <p className="ifc-fehl">{f}</p>}
    {!w.fest && <div className="ifc-knoepfe"><button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${w.name}“ löschen?${tueren ? ` ${tueren} Öffnung${tueren > 1 ? 'en gehen' : ' geht'} mit.` : ''} Trennt sie zwei Räume, werden diese zusammengelegt. Ob die Wand trägt, prüft die App nicht.`)) void befehl([{ befehl: 'wand_loeschen', guid }], `${w.name} gelöscht`).then((r) => { if (r) setAuswahl([]) }) }}>Wand löschen</button></div>}
  </div>
}

/** Raumwaende, in denen eine Oeffnung liegt, mit Abstand von links */
export function raumseiten(sicht: Sicht, o: Oeffnung): { wand: Wand; raum: string; links: number }[] { return sicht.raeume.flatMap((r) => r.waende.flatMap((w) => w.oeffnungen.filter((x) => x.guid === o.guid).map((x) => ({ wand: w, raum: r.name, links: x.u0 })))) }

export function OeffnungForm({ sicht, guid, befehl, arbeitet, setAuswahl, zurWand }: { sicht: Sicht; guid: string; befehl: Tun; arbeitet: boolean; setAuswahl: (g: string[]) => void; zurWand: (c: string) => void }) {
  const o = sicht.oeffnungen.find((x) => x.guid === guid)!; const seiten = useMemo(() => raumseiten(sicht, o), [sicht, o]); const [i, setI] = useState(0); const s = seiten[i]; const [a, e] = o.loch ?? [o.min, o.max]; const quer = e[0] - a[0] >= e[1] - a[1]; const okff = sicht.geschosse.find((g) => g.name === o.geschoss)?.okff ?? 0
  const alt = { b: m2(quer ? e[0] - a[0] : e[1] - a[1]), h: m2(e[2] - a[2]), u: komma(Math.round((a[2] - okff) * 1000) / 1000), l: s ? komma(s.links) : '' }
  const [b, setB] = useState(alt.b); const [h, setH] = useState(alt.h); const [u, setU] = useState(alt.u); const [l, setL] = useState(alt.l); const [name, setName] = useState(o.name); const [band, setBand] = useState('links'); const [auf, setAuf] = useState('raum'); const [dreh, setDreh] = useState(false); const [f, setF] = useState('')
  useEffect(() => { setL(alt.l) }, [i])
  const anders = b !== alt.b || h !== alt.h || u !== alt.u || l !== alt.l || dreh || (o.art !== 'durchgang' && name.trim() !== o.name)
  const los = () => { const [x, y, z] = [b, h, u].map(zahl); const v = zahl(l); if (x === null || y === null || z === null || (s && v === null)) { setF('Bitte die Maße als Zahl in Metern eintragen.'); return } setF(''); const q: Befehl = { befehl: 'oeffnung_aendern', guid }; if (b !== alt.b) q.breite = x; if (h !== alt.h) q.hoehe = y; if (u !== alt.u) q.bruestung = z; if (s && (l !== alt.l || dreh)) { q.ort = s.wand.code; if (l !== alt.l) q.links = v } if (dreh) { q.band = band; q.oeffnet = auf } if (o.art !== 'durchgang' && name.trim() && name.trim() !== o.name) q.name = name.trim(); void befehl([q], `${o.name} geändert`) }
  const nach: Seite[] = quer !== Math.abs(sicht.nord[0]) > 0.5 ? ['O', 'W'] : ['N', 'S']; const [um, setUm] = useState('1')
  return <form className="ifc-form" onSubmit={(x) => { x.preventDefault(); los() }}>
    {o.art !== 'durchgang' && <label className="ifc-feld">Name<input value={name} maxLength={40} onChange={(x) => setName(x.target.value)} /></label>}
    <div className="ifc-paar"><label className="ifc-feld">Öffnung breit (m)<input inputMode="decimal" value={b} onChange={(x) => setB(x.target.value)} /></label><label className="ifc-feld">Hoch (m)<input inputMode="decimal" value={h} onChange={(x) => setH(x.target.value)} /></label></div>
    <div className="ifc-paar"><label className="ifc-feld">{o.art === 'fenster' ? 'Brüstung (m)' : 'Schwelle (m)'}<input inputMode="decimal" value={u} onChange={(x) => setU(x.target.value)} /></label>{s && <label className="ifc-feld">Von links (m)<input inputMode="decimal" value={l} onChange={(x) => setL(x.target.value)} /></label>}</div>
    {seiten.length > 0 && <label className="ifc-feld">Gesehen aus<select value={i} onChange={(x) => setI(Number(x.target.value))}>{seiten.map((q, k) => <option key={q.wand.code} value={k}>{q.raum} ({q.wand.code})</option>)}</select></label>}
    {o.art === 'tuer' && s && (dreh ? <Anschlag band={band} auf={auf} setBand={setBand} setAuf={setAuf} raum={s.raum} /> : <button type="button" className="ifc-alles" onClick={() => setDreh(true)}>Anschlag ändern</button>)}
    {f && <p className="ifc-fehl">{f}</p>}
    {anders && <div className="ifc-knoepfe"><button type="submit" disabled={arbeitet}>Übernehmen</button></div>}
    <div className="ifc-paar"><label className="ifc-feld">Verschieben um (cm)<input inputMode="decimal" value={um} onChange={(x) => setUm(x.target.value)} /></label><div className="ifc-knoepfe unten">{nach.map((r) => <button type="button" key={r} className="leise" disabled={arbeitet} onClick={() => { const v = zahl(um); if (!v || v <= 0) { setF('Bitte ein Maß in cm eintragen.'); return } setF(''); void befehl([{ befehl: 'oeffnung_verschieben', guid, um: Math.round(v * 10) / 1000, richtung: r }], `${o.name} um ${um} cm nach ${SEITE[r]} verschoben`) }}>{SEITE[r]}</button>)}</div></div>
    <div className="ifc-knoepfe">{s && <button type="button" className="leise" onClick={() => zurWand(s.wand.code)}>Wandansicht</button>}<button type="button" className="rot" disabled={arbeitet} onClick={() => { if (window.confirm(`„${o.name}“ löschen und die Wand schließen?`)) void befehl([{ befehl: 'oeffnung_loeschen', guid }], `${o.name} gelöscht`).then((r) => { if (r) setAuswahl([]) }) }}>Löschen</button></div>
  </form>
}

