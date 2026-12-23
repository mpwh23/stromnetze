// STROM182_IFC_PLAN: Grundriss und Wandansicht aus dem Modell, mit Auswaehlen, Messen, Setzen und Verschieben.
import { useEffect, useMemo, useRef, useState } from 'react'
import StromIcon from '../../components/StromIcon'
import { KURZ, m2, planSvg, SEITE, stelleFinden, type Befehl, type Sicht, type Stelle, type Wand, type WandTeil } from './api'
import { raumseiten, type NeueWand } from './Bauen'

type Lage = { u0: number; w1: number; l: number; o: number; k: number }
type Fach = { x: number; y: number; b: number; h: number }
type Werk = 'auswahl' | 'setzen' | 'messen' | 'leitung' | 'wand' | 'oeffnung'
type Props = {
  art: 'grundriss' | 'wand'; sicht: Sicht; auswahl: string[]; setAuswahl: (g: string[]) => void; befehl: (l: Befehl[], was: string) => Promise<string[] | null>
  onStelle: (s: Stelle) => void; onOeffnung: (s: Stelle) => void; onWand: (w: NeueWand) => void; geschoss: string; setGeschoss: (g: string) => void; wand: string; setWand: (c: string) => void; zurWand: (c: string) => void; arbeitet: boolean; rechts: React.ReactNode
}
const XNS = 'http://www.w3.org/2000/svg'

export default function Plan2D(p: Props) {
  const { art, sicht, auswahl } = p
  const halter = useRef<HTMLDivElement>(null); const fach = useRef<Fach | null>(null); const lage = useRef<Lage | null>(null); const voll = useRef<Fach | null>(null); const schluessel = useRef('')
  const zeiger = useRef(new Map<number, { x: number; y: number }>()); const zug = useRef<{ x: number; y: number; bewegt: boolean; eb: { el: SVGGElement; guid: string; t: string } | null; ziel: { ort: string; links: number; hoehe: number } | null; griff: number; bau: { el: Element[]; guid: string; ax: 0 | 1; wand: boolean; d: number; q: { x: number; y: number } } | null } | null>(null)
  const [svg, setSvg] = useState(''); const [fehler, setFehler] = useState(''); const [werk, setWerk] = useState<Werk>('auswahl'); const [masse, setMasse] = useState(true); const [ein, setEin] = useState(true); const [hoehe, setHoehe] = useState(1)
  const [punkte, setPunkte] = useState<{ u: number; w: number }[]>([]); const [info, setInfo] = useState(''); const werkRef = useRef(werk); werkRef.current = werk; const punkteRef = useRef(punkte); punkteRef.current = punkte
  const waende = useMemo(() => new Map(sicht.raeume.flatMap((r) => r.waende.map((w) => [w.code, { raum: r, wand: w }] as const))), [sicht]); const w = waende.get(p.wand)
  const eb = useMemo(() => new Map(sicht.einbauten.map((e) => [e.guid, e])), [sicht])

  useEffect(() => {
    let da = true; setFehler('')
    const q: Record<string, string> = art === 'grundriss' ? { geschoss: p.geschoss, hoehe: String(hoehe), masse: masse ? '1' : '0', einbauten: ein ? '1' : '0', massstab: '50' } : { code: p.wand, massstab: '20' }
    if (art === 'wand' && !p.wand) return
    planSvg(sicht.objekt, art, { ...q, version: String(sicht.version) }).then((t) => { if (da) setSvg(t) }, (e: Error) => { if (da) { setSvg(''); setFehler(e.message) } })
    return () => { da = false }
  }, [art, p.geschoss, p.wand, hoehe, masse, ein, sicht])

  useEffect(() => {
    const h = halter.current; if (!h) return
    h.innerHTML = svg; const s = h.querySelector('svg'); if (!s) return
    const d = s.dataset; lage.current = { u0: Number(d.u0), w1: Number(d.w1), l: Number(d.l), o: Number(d.o), k: Number(d.k) }; const v = s.viewBox.baseVal; voll.current = { x: 0, y: 0, b: v.width, h: v.height }; const hs = d.haus?.split(' ').map(Number); const erst = hs?.length === 4 ? { x: hs[0], y: hs[1], b: hs[2], h: hs[3] } : { ...voll.current }
    s.setAttribute('width', '100%'); s.setAttribute('height', '100%'); s.setAttribute('preserveAspectRatio', 'xMidYMid meet'); s.appendChild(document.createElementNS(XNS, 'g')).setAttribute('class', 'ueber')
    const n = `${art}/${art === 'grundriss' ? p.geschoss : p.wand}/${masse}`; if (n !== schluessel.current || !fach.current) { schluessel.current = n; fach.current = erst } setzeFach(fach.current); faerben(); ueber()
  }, [svg])
  useEffect(() => { faerben() }, [auswahl]); useEffect(() => { ueber() }, [punkte]); useEffect(() => { setPunkte([]); setInfo('') }, [werk, p.wand, p.geschoss])

  const S = () => halter.current?.querySelector('svg') ?? null
  const setzeFach = (f: Fach) => { fach.current = f; S()?.setAttribute('viewBox', `${f.x} ${f.y} ${f.b} ${f.h}`) }
  const faerben = () => { S()?.querySelectorAll('[data-guid]').forEach((e) => e.classList.toggle('gewaehlt', auswahl.includes(e.getAttribute('data-guid') ?? ''))) }
  const papier = (e: { clientX: number; clientY: number }) => { const s = S(); const m = s?.getScreenCTM(); if (!s || !m) return null; const q = new DOMPoint(e.clientX, e.clientY).matrixTransform(m.inverse()); return { x: q.x, y: q.y } }
  const meter = (q: { x: number; y: number }) => { const l = lage.current!; return { u: l.u0 + (q.x - l.l) / l.k, w: l.w1 - (q.y - l.o) / l.k } }
  const zurueck = (u: number, w0: number) => { const l = lage.current!; return { x: l.l + (u - l.u0) * l.k, y: l.o + (l.w1 - w0) * l.k } }
  const zoom = (f: number, m?: { x: number; y: number }) => { const a = fach.current; const v = voll.current; if (!a || !v) return; const c = m ?? { x: a.x + a.b / 2, y: a.y + a.h / 2 }; const b = Math.min(Math.max(a.b * f, v.b / 40), v.b * 2); const q = b / a.b; setzeFach({ x: c.x - (c.x - a.x) * q, y: c.y - (c.y - a.y) * q, b, h: a.h * q }); ueber() }
  /** Fangpunkte: Ecken aller gezeichneten Schnittflaechen und Oeffnungen */
  const fangen = (q: { x: number; y: number }, e: { clientX: number; clientY: number }) => {
    const s = S(); const m = s?.getScreenCTM(); if (!s || !m) return q; let best = q; let d0 = 11 / m.a
    s.querySelectorAll<SVGPathElement>('path.s,path.oeff,path.v2,path.v').forEach((x) => { for (const t of (x.getAttribute('d') ?? '').matchAll(/(-?[\d.]+) (-?[\d.]+)/g)) { const a = { x: Number(t[1]), y: Number(t[2]) }; const d = Math.hypot(a.x - q.x, a.y - q.y); if (d < d0) { d0 = d; best = a } } }); void e
    return best
  }
  const ueber = (lauf?: { u: number; w: number }) => {
    const g = S()?.querySelector('.ueber'); const m = S()?.getScreenCTM(); if (!g || !m) return; const px = 1 / m.a; const l = [...punkteRef.current, ...(lauf ? [lauf] : [])]
    if (!l.length) { g.innerHTML = ''; return }
    const P = l.map((q) => zurueck(q.u, q.w)); const f = werkRef.current === 'leitung' ? '#c81e1e' : '#dc2626'
    let t = ''; if (werkRef.current === 'wand' && P.length > 1) t = `<line x1="${P[0].x}" y1="${P[0].y}" x2="${P[1].x}" y2="${P[1].y}" stroke="#ea580c" stroke-opacity=".45" stroke-width="${0.1 * lage.current!.k}"/>`; if (werkRef.current === 'messen' && l.length > 1) { const [a, b] = [l[0], l[1]]; t = `<text x="${(P[0].x + P[1].x) / 2}" y="${(P[0].y + P[1].y) / 2 - 6 * px}" text-anchor="middle" font-size="${15 * px}" font-weight="700" fill="${f}" stroke="#fff" stroke-width="${4 * px}" paint-order="stroke">${m2(Math.hypot(b.u - a.u, b.w - a.w))} m</text>` }
    g.innerHTML = `<polyline points="${P.map((q) => `${q.x},${q.y}`).join(' ')}" fill="none" stroke="${f}" stroke-width="${2 * px}"/>${P.map((q) => `<circle cx="${q.x}" cy="${q.y}" r="${4 * px}" fill="${f}"/>`).join('')}${t}`
  }
  const stelle = (q: { u: number; w: number }): Stelle | null => {
    if (art === 'wand') return w && q.u >= -0.05 && q.u <= w.wand.laenge + 0.05 && q.w >= -0.05 && q.w < 3.5 ? { raum: w.raum, wand: w.wand, links: Math.min(Math.max(q.u, 0), w.wand.laenge), hoehe: Math.max(q.w, 0) } : null
    return stelleFinden(sicht.raeume, q.u, q.w, null, sicht.geschosse.find((g) => KURZ[g.name] === p.geschoss || g.name === p.geschoss)?.name ?? null, null, 0.45)
  }
  const geschossName = sicht.geschosse.find((g) => KURZ[g.name] === p.geschoss || g.name === p.geschoss)?.name ?? ''
  const wandteile = useMemo(() => new Map<string, WandTeil>(sicht.waende.map((x) => [x.guid, x])), [sicht]); const oeffnungen = useMemo(() => new Map(sicht.oeffnungen.filter((x) => x.inwand).map((x) => [x.guid, x])), [sicht])
  /** Zweiter Wandpunkt: rechtwinklig zum ersten, Laenge rastet auf Ecken ein */
  const rechtwinklig = (a: { u: number; w: number }, q: { x: number; y: number }, e: { clientX: number; clientY: number }, fein: boolean) => { const r = meter(q); const f = meter(fangen(q, e)); const x = Math.abs(r.u - a.u) >= Math.abs(r.w - a.w); return x ? { u: f.u !== r.u ? f.u : rund(r.u, fein), w: a.w } : { u: a.u, w: f.w !== r.w ? f.w : rund(r.w, fein) } }
  const rund = (v: number, fein: boolean) => (fein ? Math.round(v * 1000) / 1000 : Math.round(v * 100) / 100)

  const richtung = (ax: 0 | 1, d: number) => art === 'wand' ? (d < 0 ? 'links' : 'rechts') : ax === 0 ? (d < 0 ? 'Ost' : 'West') : (d < 0 ? 'Nord' : 'Süd')
  const runter = (e: React.PointerEvent) => {
    zeiger.current.set(e.pointerId, { x: e.clientX, y: e.clientY }); e.currentTarget.setPointerCapture(e.pointerId)
    const g = werk === 'auswahl' && e.button === 0 ? (e.target as Element).closest<SVGGElement>('.eb') : null; const id = g?.dataset.guid ?? ''; const q = papier(e); const t = g ? /translate\((\S+) (\S+)\)/.exec(g.getAttribute('transform') ?? '') : null
    zug.current = { x: e.clientX, y: e.clientY, bewegt: false, eb: g && eb.get(id)?.seite && !p.arbeitet ? { el: g, guid: id, t: g.getAttribute('transform') ?? '' } : null, ziel: null, griff: q && t ? Number(t[1]) - q.x : 0, bau: null }
    // Ausgewaehlte Wand oder Oeffnung ziehen
    const h = !g && werk === 'auswahl' && e.button === 0 && auswahl.length === 1 && !p.arbeitet ? document.elementsFromPoint(e.clientX, e.clientY).map((x) => x.closest('[data-guid]')).find((x) => x?.getAttribute('data-guid') === auswahl[0]) : null
    if (h && q) { const id2 = auswahl[0]; const wt = wandteile.get(id2); const o = oeffnungen.get(id2); const el = [...(S()?.querySelectorAll(`[data-guid="${id2}"]`) ?? [])]
      if (art === 'grundriss' && wt && !wt.fest) zug.current.bau = { el: [...el, ...wt.oeffnungen.flatMap((x) => [...(S()?.querySelectorAll(`[data-guid="${x}"]`) ?? [])])], guid: id2, ax: wt.laengs === 'x' ? 1 : 0, wand: true, d: 0, q }
      else if (o) { const [a, b] = o.loch ?? [o.min, o.max]; zug.current.bau = { el, guid: id2, ax: art === 'wand' ? 0 : b[0] - a[0] >= b[1] - a[1] ? 0 : 1, wand: false, d: 0, q } } }
  }
  const bewegt = (e: React.PointerEvent) => {
    const z = zeiger.current; const d = zug.current; const f = fach.current; const m = S()?.getScreenCTM(); if (!m || !f) return
    if (!z.has(e.pointerId)) { if (werk !== 'auswahl') { const q = papier(e); if (!q) return; const r = meter(werk === 'messen' ? fangen(q, e) : q); if (werk === 'messen' && punkte.length === 1) ueber(r); if (werk === 'leitung' && punkte.length) ueber(r); if (werk === 'wand' && punkte.length === 1) { const z = rechtwinklig(punkte[0], q, e, e.altKey); ueber(z); setInfo(`${m2(Math.hypot(z.u - punkte[0].u, z.w - punkte[0].w))} m`); return } if (werk === 'wand') return; const s = stelle(meter(q)); setInfo(werk === 'messen' ? '' : s ? `${s.wand.code} · ${m2(rund(s.links, e.altKey))} von links${art === 'wand' ? ` · Höhe ${m2(rund(s.hoehe, e.altKey))}` : ''}` : '') } return }
    const a = z.get(e.pointerId)!; const alt = [...z.values()].map((q) => ({ ...q })); a.x = e.clientX; a.y = e.clientY
    if (z.size === 2 && alt.length === 2) { const n = [...z.values()]; const la = Math.hypot(alt[0].x - alt[1].x, alt[0].y - alt[1].y); const lb = Math.hypot(n[0].x - n[1].x, n[0].y - n[1].y); if (d) { d.bewegt = true; d.eb = null } const c = papier({ clientX: (n[0].x + n[1].x) / 2, clientY: (n[0].y + n[1].y) / 2 }); const dx = ((alt[0].x + alt[1].x) - (n[0].x + n[1].x)) / 2 / m.a; const dy = ((alt[0].y + alt[1].y) - (n[0].y + n[1].y)) / 2 / m.a; setzeFach({ ...f, x: f.x + dx, y: f.y + dy }); if (lb > 5 && c) zoom(la / lb, c); return }
    if (!d) return; if (!d.bewegt && Math.hypot(e.clientX - d.x, e.clientY - d.y) < 5) return; d.bewegt = true
    if (d.eb) {                                                      // Einbau an der Wand entlang schieben
      const q = papier(e)!; const r = meter({ x: q.x, y: q.y }); const s = stelle(r); const alt0 = eb.get(d.eb.guid)!; const h0 = Number(alt0.eigenschaften.Hoehe)
      if (s) { const links = rund(s.links, e.altKey); const h = art === 'wand' ? (e.shiftKey ? h0 : rund(s.hoehe, e.altKey)) : h0; d.ziel = { ort: s.wand.code, links, hoehe: h }; const n = art === 'wand' ? zurueck(links, h) : zurueck(s.wand.links[0] + (s.wand.rechts[0] - s.wand.links[0]) * links / s.wand.laenge, s.wand.links[1] + (s.wand.rechts[1] - s.wand.links[1]) * links / s.wand.laenge); d.eb.el.setAttribute('transform', d.eb.t.replace(/translate\([^)]*\)/, `translate(${n.x} ${n.y})`)); setInfo(`${s.wand.code} · ${m2(links)} von links · Höhe ${m2(h)}`) }
      return
    }
    if (d.bau) {
      const q = papier(e)!; const l = lage.current!; const roh = d.bau.ax === 0 ? (q.x - d.bau.q.x) / l.k : -(q.y - d.bau.q.y) / l.k; d.bau.d = rund(roh, e.altKey); const px = d.bau.d * l.k
      d.bau.el.forEach((x) => x.setAttribute('transform', d.bau!.ax === 0 ? `translate(${px} 0)` : `translate(0 ${-px})`)); const w0 = Math.abs(d.bau.d); setInfo(`${w0 < 0.0005 ? '0' : m2(w0 * 100, e.altKey ? 1 : 0)} cm nach ${richtung(d.bau.ax, d.bau.d)}`); return
    }
    setzeFach({ ...f, x: f.x - (e.clientX - alt[0].x) / m.a, y: f.y - (e.clientY - alt[0].y) / m.a })
  }
  const hoch = (e: React.PointerEvent) => {
    zeiger.current.delete(e.pointerId); const d = zug.current; if (zeiger.current.size) return; zug.current = null; if (!d) return
    if (d.eb && d.bewegt) { const z = d.ziel; const el = d.eb; setInfo(''); if (!z || e.type === 'pointercancel') { el.el.setAttribute('transform', el.t); return } p.setAuswahl([el.guid]); void p.befehl([{ befehl: 'einbau_verschieben', guid: el.guid, ...z }], 'Einbau verschoben').then((r) => { if (!r) el.el.setAttribute('transform', el.t) }); return }
    if (d.bau && d.bewegt) {
      const b = d.bau; const zu = () => b.el.forEach((x) => x.removeAttribute('transform')); setInfo(''); if (Math.abs(b.d) < 0.0005 || e.type === 'pointercancel') { zu(); return }
      const um = Math.abs(b.d); const s0 = !b.wand && art === 'wand' ? raumseiten(sicht, oeffnungen.get(b.guid)!).find((x) => x.wand.code === p.wand) : null
      const c: Befehl = art === 'wand' ? { befehl: 'oeffnung_aendern', guid: b.guid, ort: p.wand, links: Math.max((s0?.links ?? 0) + b.d, 0) } : { befehl: b.wand ? 'wand_verschieben' : 'oeffnung_verschieben', guid: b.guid, um, richtung: b.ax === 0 ? (b.d < 0 ? 'O' : 'W') : (b.d < 0 ? 'N' : 'S') }
      void p.befehl([c], `${b.wand ? 'Wand' : 'Öffnung'} um ${m2(um * 100, 1).replace(/,0$/, '')} cm nach ${richtung(b.ax, b.d)} verschoben`).then((r) => { if (!r) zu() }); return
    }
    if (d.bewegt || e.button !== 0 || e.type === 'pointercancel') return
    const q = papier(e); if (!q) return
    if (werk === 'messen') { const r = meter(fangen(q, e)); setPunkte((l) => (l.length >= 2 ? [r] : [...l, r])); return }
    if (werk === 'wand') { if (!punkte.length) { const r = meter(fangen(q, e)); setPunkte([{ u: rund(r.u, true), w: rund(r.w, true) }]) } else { const r = rechtwinklig(punkte[0], q, e, e.altKey); if (Math.hypot(r.u - punkte[0].u, r.w - punkte[0].w) > 0.05) { p.onWand({ geschoss: geschossName, von: [punkte[0].u, punkte[0].w], nach: [r.u, r.w] }); setPunkte([punkte[0], r]) } } return }
    if (werk === 'setzen' || werk === 'oeffnung') { const s = stelle(meter(q)); if (s) (werk === 'setzen' ? p.onStelle : p.onOeffnung)({ ...s, links: rund(s.links, e.altKey), hoehe: rund(s.hoehe, e.altKey) }); else setInfo('Bitte näher an eine Wand klicken.'); return }
    if (werk === 'leitung') { const s = stelle(meter(q)); if (s) setPunkte((l) => { let u = rund(s.links, e.altKey); let h = rund(s.hoehe, e.altKey); const a = l[l.length - 1]; if (a && !e.altKey) { if (Math.abs(a.u - u) < Math.abs(a.w - h)) u = a.u; else h = a.w } return [...l, { u, w: h }] }); return }
    const g = document.elementsFromPoint(e.clientX, e.clientY).map((x) => x.closest('[data-guid]')?.getAttribute('data-guid')).find(Boolean) ?? null
    p.setAuswahl(!g ? [] : e.ctrlKey || e.metaKey || e.shiftKey ? (auswahl.includes(g) ? auswahl.filter((x) => x !== g) : [...auswahl, g]) : [g])
  }
  useEffect(() => { const h = halter.current; if (!h) return; const r = (e: WheelEvent) => { e.preventDefault(); zoom(Math.exp(Math.min(Math.max(e.deltaY, -120), 120) * 0.0022), papier(e) ?? undefined) }; h.addEventListener('wheel', r, { passive: false }); return () => h.removeEventListener('wheel', r) }, [])
  useEffect(() => { const t = (e: KeyboardEvent) => { if ((e.target as HTMLElement)?.closest?.('input,textarea,select,[role=dialog]')) return; if (e.key === 'Escape') { if (punkteRef.current.length) setPunkte([]); else if (werkRef.current !== 'auswahl') setWerk('auswahl'); else p.setAuswahl([]) } else if (e.key === 'Enter' && werkRef.current === 'leitung') void leitung() }; window.addEventListener('keydown', t); return () => window.removeEventListener('keydown', t) })
  const leitung = async () => { if (punkte.length < 2 || !w) return; const r = await p.befehl([{ befehl: 'leitung_anlegen', art: 'kabel', name: `Leitung ${w.wand.code}`, punkte: punkte.map((q) => ({ ort: w.wand.code, links: q.u, hoehe: q.w })), herkunft: 'gemessen', eigenschaften: { Raum: w.raum.code } }], 'Leitung gezeichnet'); if (r) { setPunkte([]); setWerk('auswahl'); p.setAuswahl(r) } }

  const wk = (id: Werk, icon: string, t: string, titel: string) => <button type="button" className={werk === id ? 'an' : ''} aria-pressed={werk === id} title={titel} onClick={() => setWerk(werk === id ? 'auswahl' : id)}><StromIcon name={icon} size={18} /><span>{t}</span></button>
  const nachbar = (s: number) => { if (!w) return; const l = w.raum.waende; const i = l.indexOf(w.wand); p.setWand(l[(i + s + l.length) % l.length].code) }
  const wandtext = (x: Wand) => `${x.code} · ${SEITE[x.seite]} · ${m2(x.laenge)} m`
  return (
    <div className="ifc-2d">
      <div className="ifc-leiste" role="toolbar" aria-label={art === 'wand' ? 'Wandansicht' : 'Grundriss'}>
        {art === 'grundriss' ? <div className="ifc-wahl">{sicht.geschosse.map((g) => { const k = KURZ[g.name] ?? g.name; return <button type="button" key={g.guid} title={g.name} className={p.geschoss === k ? 'an' : ''} onClick={() => p.setGeschoss(k)}>{k}</button> })}</div>
          : <><button type="button" title="Wand links davon" aria-label="Vorige Wand" onClick={() => nachbar(-1)}><StromIcon name="chevron-left" size={18} /></button><select aria-label="Raum" value={w?.raum.code ?? ''} onChange={(e) => { const r = sicht.raeume.find((x) => x.code === e.target.value); if (r) p.setWand([...r.waende].sort((a, b) => b.laenge - a.laenge)[0]?.code ?? '') }}>{sicht.geschosse.map((g) => <optgroup key={g.guid} label={g.name}>{sicht.raeume.filter((r) => r.geschoss === g.name).map((r) => <option key={r.code} value={r.code}>{r.code} {r.name}</option>)}</optgroup>)}</select><select aria-label="Wand" value={p.wand} onChange={(e) => p.setWand(e.target.value)}>{w?.raum.waende.map((x) => <option key={x.code} value={x.code}>{wandtext(x)}</option>)}</select><button type="button" title="Wand rechts davon" aria-label="Nächste Wand" onClick={() => nachbar(1)}><StromIcon name="chevron-right" size={18} /></button></>}
        <i />
        {wk('setzen', 'electrical-socket', 'Einbau', 'Stelle an der Wand anklicken')}{wk('messen', 'measure', 'Messen', 'Zwei Punkte anklicken, rastet auf Ecken ein')}{art === 'wand' && wk('leitung', 'edge-two', 'Leitung', 'Punkte auf der Wand anklicken, Enter speichert')}
        <i />
        {art === 'grundriss' && wk('wand', 'outer-wall', 'Neue Wand', 'Anfang und Ende der Wand anklicken')}{wk('oeffnung', 'door', 'Tür/Fenster', 'Stelle an der Wand anklicken')}
        <i />
        <button type="button" title="Vergrößern" aria-label="Vergrößern" onClick={() => zoom(0.75)}><StromIcon name="zoom-in" size={18} /></button><button type="button" title="Verkleinern" aria-label="Verkleinern" onClick={() => zoom(1.33)}><StromIcon name="zoom-out" size={18} /></button><button type="button" title="Ganzer Plan" aria-label="Ganzer Plan" onClick={() => { if (voll.current) { setzeFach({ ...voll.current }); ueber() } }}><StromIcon name="fit" size={18} /></button>
        {art === 'grundriss' && <><i /><label className="ifc-haken"><input type="checkbox" checked={masse} onChange={(e) => setMasse(e.target.checked)} />Maße</label><label className="ifc-haken"><input type="checkbox" checked={ein} onChange={(e) => setEin(e.target.checked)} />Einbauten</label><label className="ifc-haken" title="Höhe der Schnittebene über dem Fußboden">Schnitt<select value={hoehe} onChange={(e) => setHoehe(Number(e.target.value))}>{[0.3, 0.6, 1, 1.4, 1.8, 2.1].map((x) => <option key={x} value={x}>{m2(x)} m</option>)}</select></label></>}
      </div>
      <div className={`ifc-plan werk-${werk}`}><div ref={halter} className="ifc-blatt" onPointerDown={runter} onPointerMove={bewegt} onPointerUp={hoch} onPointerCancel={hoch} onDoubleClick={(e) => { const g = (e.target as Element).closest('[data-guid]')?.getAttribute('data-guid'); const q = g ? eb.get(g) : undefined; if (art === 'grundriss' && q?.seite) p.zurWand(String(q.eigenschaften.Ort)) }} />
        {fehler && <div className="ifc-ausfall">{fehler}</div>}
        {(info || werk !== 'auswahl') && <div className="ifc-hinweis" role="status">{info || (werk === 'setzen' || werk === 'oeffnung' ? 'Stelle an der Wand anklicken. Raster 1 cm, mit Alt 1 mm.' : werk === 'wand' ? (punkte.length ? 'Ende der Wand anklicken.' : 'Anfang der Wand anklicken, rastet auf Ecken ein.') : werk === 'messen' ? 'Zwei Punkte anklicken.' : 'Verlauf anklicken, Alt = schräg. Enter speichert, Esc verwirft.')}{werk === 'leitung' && punkte.length > 1 && <button type="button" disabled={p.arbeitet} onClick={() => void leitung()}>Leitung speichern</button>}</div>}
      </div>
      {p.rechts}
    </div>
  )
}
