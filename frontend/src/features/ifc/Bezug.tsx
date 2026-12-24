// STROM184_BEZUG: Abstand auf der Wand so eintragen, wie er gemessen wurde: ab Ecke, ab Tuer oder Fenster, Hoehe ab Boden oder Decke.
import { useEffect, useState } from 'react'
import { m2, zahl, type Sicht, type Wand } from './api'

type Bezugspunkt = { k: string; name: string; u: number; r: 1 | -1 }
export function bezugspunkte(w: Pick<Wand, 'laenge' | 'oeffnungen'>, sicht: Pick<Sicht, 'oeffnungen'>): Bezugspunkt[] {
  return [{ k: 'l', name: 'linke Ecke', u: 0, r: 1 }, { k: 'r', name: 'rechte Ecke', u: w.laenge, r: -1 }, ...[...w.oeffnungen].sort((a, b) => a.u0 - b.u0).flatMap((o): Bezugspunkt[] => { const n = sicht.oeffnungen.find((x) => x.guid === o.guid)?.name ?? 'Öffnung'; return [{ k: `${o.guid}<`, name: `${n}, nach links`, u: o.u0, r: -1 }, { k: `${o.guid}>`, name: `${n}, nach rechts`, u: o.u1, r: 1 }] })]
}
const z = (t: string) => zahl(t.replace('−', '-'))
/** Zwei Felder; nach aussen immer "von links" und "Hoehe ueber Boden" als Text. Leer oder ungueltig wird unveraendert weitergegeben. */
export default function Wandmass({ sicht, wand, raumhoehe, links, hoehe, setLinks, setHoehe, fokus }: { sicht: Sicht; wand: Wand; raumhoehe: number; links: string; hoehe: string; setLinks: (t: string) => void; setHoehe: (t: string) => void; fokus?: boolean }) {
  const l = bezugspunkte(wand, sicht); const [k, setK] = useState('l'); const b = l.find((x) => x.k === k) ?? l[0]; const [oben, setOben] = useState(false)
  const alsU = (t: string, q = b) => { const v = z(t); return v === null ? t : m2(q.u + q.r * v) }; const ausU = (t: string, q = b) => { const v = z(t); return v === null ? t : m2(q.r * (v - q.u)) }; const kippen = (t: string) => { const v = z(t); return v === null ? t : m2(raumhoehe - v) }
  const [tl, setTl] = useState(ausU(links)); const [th, setTh] = useState(hoehe)
  useEffect(() => { if (z(alsU(tl)) !== z(links) || (links === '' && tl !== '')) setTl(ausU(links)) }, [links, b.k, wand.code])       // von aussen geaendert
  useEffect(() => { const soll = oben ? kippen(hoehe) : hoehe; if (z(soll) !== z(th)) setTh(soll) }, [hoehe, oben])
  return <><div className="ifc-paar"><label className="ifc-feld">Abstand bis Mitte (m)<input inputMode="decimal" value={tl} placeholder="1,20" autoFocus={fokus} onChange={(e) => { setTl(e.target.value); setLinks(e.target.value.trim() ? alsU(e.target.value) : '') }} /></label><label className="ifc-feld">gemessen ab<select value={b.k} onChange={(e) => { const n = l.find((x) => x.k === e.target.value)!; setK(n.k); setTl(ausU(links, n)) }}>{l.map((x) => <option key={x.k} value={x.k}>{x.name}</option>)}</select></label></div>
    <div className="ifc-paar"><label className="ifc-feld">Höhe bis Mitte (m)<input inputMode="decimal" value={th} onChange={(e) => { setTh(e.target.value); setHoehe(oben ? kippen(e.target.value) : e.target.value) }} /></label><label className="ifc-feld">gemessen ab<select value={oben ? 'o' : 'u'} onChange={(e) => setOben(e.target.value === 'o')}><option value="u">Fußboden</option><option value="o">Decke</option></select></label></div>
    {b.k !== 'l' && z(links) !== null && <p className="ifc-klein">Das sind {links} m von der linken Ecke.</p>}</>
}
