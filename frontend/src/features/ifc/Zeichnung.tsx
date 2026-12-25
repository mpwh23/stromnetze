// STROM184_ZEICHNUNG: Der Grundriss als Vektorzeichnung direkt aus dem Modell. Eine Ebene Geometrie (Modellkoordinaten), eine Ebene Schrift (Bildkoordinaten).
import { hatZeichen, zeichen } from './Zeichen'
import { memo, useMemo } from 'react'
import { beschriftungsort, kasten, mitte, pfad, zuBild, type Lage } from './geo'
import { GEWERK, m2, TYPNAME, type Einbau, type Oeffnung, type Punkt2, type Sicht } from './api'

export type Schichten = { masse: boolean; einbauten: boolean; leitungen: boolean; objekte: boolean; moebelnamen: boolean; punkte: boolean }
export const NS = { vectorEffect: 'non-scaling-stroke' } as const
export const lochVon = (o: Oeffnung) => { const [a, b] = o.loch ?? [o.min, o.max]; return { x0: a[0], y0: a[1], x1: b[0], y1: b[1], z0: a[2], z1: b[2], quer: b[0] - a[0] >= b[1] - a[1] } }

/** Symbol eines Einbaus: Ursprung an der Wandoberflaeche, +y zeigt in den Raum, Einheit Meter */
export function symbol(typ: string, f: string): React.ReactNode {
  const s = { fill: '#fff', stroke: f, strokeWidth: 1.6, ...NS }; const k = <path d="M0 0V.06" {...s} />; const bogen = (n: number) => <>{k}<path d="M-.1 .06A.1 .1 0 0 0 .1 .06Z" {...s} transform="translate(0 .1) scale(1 -1) translate(0 -.06)" />{n > 1 && <text x=".13" y="-.06" fontSize=".12" transform="scale(1 -1)" fill={f}>{n}</text>}</>
  if (typ === 'steckdose') return bogen(1); if (typ === 'doppelsteckdose') return bogen(2); if (typ === 'dreifachsteckdose') return bogen(3); if (typ === 'herdanschluss') return <>{bogen(1)}<path d="M-.05 .2h.1" {...s} /></>
  if (['schalter', 'wechselschalter', 'dimmer', 'taster', 'rollladenschalter'].includes(typ)) return <>{k}<circle cx="0" cy=".1" r=".045" {...s} fill={typ === 'taster' ? f : '#fff'} /><path d={typ === 'wechselschalter' ? 'M.03 .135L.12 .24M-.03 .065L-.12 -.03' : 'M.03 .135L.12 .24L.16 .2'} {...s} fill="none" /></>
  if (typ === 'leuchte' || typ === 'wandleuchte') return <><circle cx="0" cy={typ === 'leuchte' ? 0 : .1} r=".1" {...s} /><path d={typ === 'leuchte' ? 'M-.07 -.07L.07 .07M-.07 .07L.07 -.07' : 'M-.07 .03L.07 .17M-.07 .17L.07 .03'} {...s} /></>
  if (['datendose', 'antennendose', 'telefondose', 'sprechstelle'].includes(typ)) return <>{k}<path d="M-.07 .06h.14v.12h-.14z" {...s} /><path d={typ === 'antennendose' ? 'M0 .06v.12M-.07 .18L0 .12L.07 .18' : 'M-.07 .12h.14'} {...s} fill="none" /></>
  if (typ === 'verteiler') return <><path d="M-.2 0h.4v.12h-.4z" {...s} /><path d="M-.2 0L.2 .12V0z" fill={f} /></>
  if (['kaltwasser', 'warmwasser', 'abfluss', 'heizungsanschluss', 'absperrhahn', 'wasserzaehler'].includes(typ)) return <>{k}<circle cx="0" cy=".11" r=".055" {...s} fill={f} fillOpacity={typ === 'abfluss' ? .15 : .55} /></>
  if (typ === 'zuluft' || typ === 'abluft') return <><path d={typ === 'zuluft' ? 'M-.08 0h.16L0 .14z' : 'M-.08 .14h.16L0 0z'} {...s} /></>
  if (typ === 'rauchmelder' || typ === 'bewegungsmelder' || typ === 'thermostat') return <><circle cx="0" cy=".06" r=".06" {...s} /><circle cx="0" cy=".06" r=".018" fill={f} /></>
  if (typ === 'heizkoerper') return <path d="M-.5 .02h1v.09h-1z" {...s} />; if (typ === 'waschbecken') return <path d="M-.27 0h.54v.25a.2 .2 0 0 1 -.2 .2h-.14a.2 .2 0 0 1 -.2 -.2z" {...s} />; if (typ === 'speicher') return <circle cx="0" cy=".3" r=".3" {...s} />
  if (typ === 'wallbox') return <path d="M-.15 0h.3v.15h-.3zM-.02 .12l.05 -.05h-.06l.05 -.05" {...s} />
  if (typ === 'durchfuehrung') return <><circle cx="0" cy=".0" r=".07" {...s} strokeDasharray="3 2" /></>
  if (hatZeichen(typ)) return <><path d="M-.13 -.01h.26v.26h-.26z" fill="#fff" fillOpacity=".85" stroke="none" /><g transform="translate(-.128 .25) scale(.008 -.008)">{zeichen(typ, f)}</g></>      // STROM185
  return <>{k}<path d="M-.05 .05h.1v.1h-.1z" {...s} /></>
}
export function einbauLage(sicht: Sicht, e: Einbau): { x: number; y: number; dreh: number } {
  const w = sicht.raeume.find((r) => r.code === e.eigenschaften.Raum)?.waende.find((q) => q.code === e.eigenschaften.Ort)
  return { x: e.lage[0], y: e.lage[1], dreh: w ? Math.atan2(-w.normale[1], -w.normale[0]) - Math.PI / 2 : 0 }
}

export function Tuer({ o }: { o: Oeffnung }) {
  const l = lochVon(o); const b = l.quer ? l.x1 - l.x0 : l.y1 - l.y0; const grund = <path d={`M${l.x0} ${l.y0}H${l.x1}V${l.y1}H${l.x0}Z`} fill="#fff" className="oeff" />
  const seiten = l.quer ? `M${l.x0} ${l.y0}V${l.y1}M${l.x1} ${l.y0}V${l.y1}` : `M${l.x0} ${l.y0}H${l.x1}M${l.x0} ${l.y1}H${l.x1}`
  if (o.art === 'fenster') { const c = l.quer ? (l.y0 + l.y1) / 2 : (l.x0 + l.x1) / 2; const d = Math.min(0.05, (l.quer ? l.y1 - l.y0 : l.x1 - l.x0) / 4); return <>{grund}<path d={l.quer ? `M${l.x0} ${l.y0}H${l.x1}M${l.x0} ${l.y1}H${l.x1}M${l.x0} ${c - d}H${l.x1}V${c + d}H${l.x0}Z` : `M${l.x0} ${l.y0}V${l.y1}M${l.x1} ${l.y0}V${l.y1}M${c - d} ${l.y0}V${l.y1}H${c + d}V${l.y0}Z`} fill="#dbeafe" stroke="#1e3a5f" strokeWidth={1} {...NS} /><path d={seiten} stroke="#1f2937" strokeWidth={1.4} {...NS} /></> }
  if (o.art === 'durchgang') return <>{grund}<path d={l.quer ? `M${l.x0} ${l.y0}H${l.x1}M${l.x0} ${l.y1}H${l.x1}` : `M${l.x0} ${l.y0}V${l.y1}M${l.x1} ${l.y0}V${l.y1}`} stroke="#94a3b8" strokeWidth={1} strokeDasharray="5 4" fill="none" {...NS} /><path d={seiten} stroke="#1f2937" strokeWidth={1.4} {...NS} /></>
  const A = o.anschlag; const O = o.offen; let blatt = null
  if (A && O) { const r = Math.hypot(O[0] - A[0], O[1] - A[1]) || b; const Z: Punkt2 = l.quer ? [Math.abs(A[0] - l.x0) < Math.abs(A[0] - l.x1) ? A[0] + r : A[0] - r, A[1]] : [A[0], Math.abs(A[1] - l.y0) < Math.abs(A[1] - l.y1) ? A[1] + r : A[1] - r]; const k = (O[0] - A[0]) * (Z[1] - A[1]) - (O[1] - A[1]) * (Z[0] - A[0]) > 0 ? 1 : 0; blatt = <><path d={`M${O[0]} ${O[1]}A${r} ${r} 0 0 ${k} ${Z[0]} ${Z[1]}`} fill="none" stroke="#64748b" strokeWidth={0.9} {...NS} /><path d={`M${A[0]} ${A[1]}L${O[0]} ${O[1]}`} stroke="#7c4a1e" strokeWidth={2.6} {...NS} /></> }
  return <>{grund}<path d={seiten} stroke="#1f2937" strokeWidth={1.4} {...NS} />{blatt}</>
}

/** Eine Ebene des Hauses in Modellkoordinaten */
export const Ebene = memo(function Ebene({ sicht, geschoss, schichten, schatten, verstecken, gross = 1, ohneRaeume }: { gross?: number; ohneRaeume?: boolean; sicht: Sicht; geschoss: string; schichten: Schichten; schatten?: 'unten' | 'oben'; verstecken?: Set<string> }) {
  const g = sicht.geschosse.find((x) => x.name === geschoss)
  return useMemo(() => {
    if (!g) return null
    const raeume = sicht.raeume.filter((r) => r.geschoss === geschoss); const waende = sicht.waende.filter((w) => w.geschoss === geschoss); const z = g.okff
    if (schatten) { const f = schatten === 'unten' ? '#0ea5e9' : '#a855f7'; return <g className="bp-schatten" stroke={f} fill={f} pointerEvents="none">{waende.map((w) => <path key={w.guid} d={pfad(w.umriss)} fillOpacity=".1" strokeOpacity=".55" strokeWidth={1} strokeDasharray={schatten === 'oben' ? '6 4' : undefined} {...NS} />)}{raeume.map((r) => <path key={r.guid} d={pfad(r.umriss)} fill="none" strokeOpacity=".35" strokeWidth={1} {...NS} />)}</g> }
    const an = (u: string) => !verstecken?.has(u)
    const teile = sicht.bauteile.filter((b) => (b.geschoss === geschoss || (b.von < z + 1 && b.bis > z + 1)) && ['IfcChimney', 'IfcColumn', 'IfcMember'].includes(b.klasse) && b.von < z + 1 && b.bis > z + 1)
    const gelaender = sicht.bauteile.filter((b) => b.klasse === 'IfcRailing' && b.geschoss === geschoss); const platten = sicht.bauteile.filter((b) => b.klasse === 'IfcSlab' && b.geschoss === geschoss && !raeume.length)
    const platte = sicht.bauteile.filter((b) => b.klasse === 'IfcSlab' && b.geschoss === geschoss && Math.abs(b.bis - z) < 0.3)
    return <g className="bp-ebene">
      {[...platten, ...platte].map((b) => b.grund.map((p, i) => <path key={b.guid + i} data-guid={b.guid} data-art="platte" d={pfad(p)} fill="#f8fafc" stroke="#cbd5e1" strokeWidth={0.8} {...NS} />))}
      {!ohneRaeume && raeume.map((r) => <path key={r.guid} data-guid={r.guid} data-art="raum" className="bp-raum" d={pfad(r.umriss)} fill={r.treppe ? '#fef9ec' : '#fffdf6'} stroke="none" />)}
      {sicht.treppen.map((t) => { const eigen = t.geschoss === geschoss; const da = t.stufen.filter((s) => (eigen ? s.z > z : s.z > z - 1.02 && s.z < z + 0.02 && t.stufen.some((q) => q.z < z - 0.5))); if (!da.length || (!eigen && t.stufen[0].z > z)) return null
        const vorn = (h: number) => (eigen ? h <= z + 1.02 : true); return <g key={t.guid} data-guid={eigen ? t.guid : undefined} data-art="treppe">{da.map((s, i) => <path key={i} d={pfad(s.umriss)} fill={vorn(s.z) ? '#f6ead6' : '#fbf6ec'} fillOpacity={vorn(s.z) ? 0.95 : 0.5} stroke="#8a6d3b" strokeOpacity={vorn(s.z) ? 1 : 0.45} strokeDasharray={vorn(s.z) ? undefined : '4 3'} strokeWidth={vorn(s.z) ? 1.1 : 0.8} {...NS} />)}
          <Lauflinie punkte={da.map((s) => mitte(s.umriss))} /></g> })}
      {waende.map((w) => <path key={w.guid} data-guid={w.guid} data-art="wand" className={`bp-wand${w.fest ? ' fest' : ''}`} d={pfad(w.umriss)} fill={w.aussen.length || w.dicke > 0.2 ? '#8b95a5' : '#aab3c0'} stroke="#1f2937" strokeWidth={1.3} strokeLinejoin="round" {...NS} />)}
      {teile.map((b) => b.grund.map((p, i) => <path key={b.guid + i} data-guid={b.guid} data-art="teil" d={pfad(p)} fill="#b58a7c" stroke="#5b3b30" strokeWidth={1.2} {...NS} />))}
      {gelaender.map((b) => b.grund.map((p, i) => <path key={b.guid + i} data-guid={b.guid} data-art="teil" d={pfad(p)} fill="#e2e8f0" stroke="#475569" strokeWidth={0.9} {...NS} />))}
      {sicht.oeffnungen.filter((o) => o.geschoss === geschoss && o.inwand).map((o) => <g key={o.guid} data-guid={o.guid} data-art="oeffnung"><Tuer o={o} /></g>)}
      {sicht.dach.filter((d) => d.geschoss === geschoss).map((d) => { const w = d.richtung * Math.PI / 180; const t: Punkt2 = [-Math.sin(w) * d.laenge / 2, Math.cos(w) * d.laenge / 2]; const n: Punkt2 = [Math.cos(w) * 0.6, Math.sin(w) * 0.6]; return <g key={d.guid} data-guid={d.guid} data-art="dach"><path d={`M${d.x - t[0]} ${d.y - t[1]}L${d.x + t[0]} ${d.y + t[1]}`} stroke="transparent" strokeWidth={12} {...NS} /><path d={`M${d.x - t[0]} ${d.y - t[1]}L${d.x + t[0]} ${d.y + t[1]}M${d.x} ${d.y}l${n[0]} ${n[1]}m${-n[0] * .25 - n[1] * .18} ${-n[1] * .25 + n[0] * .18}L${d.x + n[0]} ${d.y + n[1]}l${-n[0] * .25 + n[1] * .18} ${-n[1] * .25 - n[0] * .18}`} fill="none" stroke="#b91c1c" strokeWidth={2.2} strokeDasharray="10 4" {...NS} /></g> })}
      {schichten.objekte && sicht.objekte.filter((o) => o.geschoss === geschoss && an(o.guid)).sort((a, b) => a.z + a.hoehe - b.z - b.hoehe).map((o) => <g key={o.guid} data-guid={o.guid} data-art="objekt">{o.grund.map((p, i) => <path key={i} d={pfad(p)} fill="#d8ece9" fillOpacity=".9" stroke="#0f766e" strokeWidth={1.3} {...NS} />)}<Teile o={o} sicht={sicht} />{o.eigen && <path d={`M${o.x} ${o.y}l${Math.sin(o.drehung * Math.PI / 180) * o.tiefe / 2} ${-Math.cos(o.drehung * Math.PI / 180) * o.tiefe / 2}`} stroke="#0f766e" strokeWidth={1} {...NS} />}</g>)}
      {schichten.leitungen && sicht.einbauten.filter((e) => e.punkte && Math.min(...e.punkte.map((q) => q[2])) < z + g.hoehe + 0.05 && Math.max(...e.punkte.map((q) => q[2])) > z - 0.05).map((e) => { const f = GEWERK[e.gewerk ?? ''] ?? '#111827'; const teil: Punkt2[][] = []; let l: Punkt2[] = []; e.punkte!.forEach((q, i) => { const drin = (k: number) => k > z - 0.06 && k < z + g.hoehe + 0.06; const v = e.punkte![i + 1]; if (v && (drin(q[2]) || drin(v[2]))) { if (!l.length) l.push([q[0], q[1]]); l.push([v[0], v[1]]) } else if (l.length) { teil.push(l); l = [] } }); if (l.length) teil.push(l); return <g key={e.guid} data-guid={e.guid} data-art="leitung">{teil.map((p, i) => <g key={i}><path d={pfad(p, false)} fill="none" stroke="transparent" strokeWidth={10} {...NS} /><path className="bp-leitung" d={pfad(p, false)} fill="none" stroke={f} strokeWidth={1.7} strokeDasharray={e.eigenschaften.Herkunft === 'vermutet' ? '7 4' : undefined} strokeLinejoin="round" {...NS} /></g>)}</g> })}
      {schichten.einbauten && sicht.einbauten.filter((e) => !e.punkte && raeume.some((r) => r.code === e.eigenschaften.Raum)).map((e) => { const l = einbauLage(sicht, e); const f = GEWERK[e.gewerk ?? ''] ?? '#111827'; return <g key={e.guid} data-guid={e.guid} data-art="einbau" className="bp-einbau" transform={`translate(${l.x} ${l.y}) rotate(${l.dreh * 180 / Math.PI}) scale(${gross})`}><circle cx="0" cy=".07" r=".17" fill="transparent" />{symbol(String(e.eigenschaften.Typ), f)}</g> })}
    </g>
  }, [sicht, geschoss, schichten, schatten, verstecken, g, gross, ohneRaeume])
})
/** STROM185: Umrisse der Einzelteile, damit Moebel im Plan erkennbar sind */
function Teile({ o, sicht }: { o: Sicht['objekte'][number]; sicht: Sicht }) {
  const d = o.typ ? sicht.objekttypen.find((t) => t.guid === o.typ)?.definition : null; if (!d?.teile || d.teile.length < 2) return null; const w = o.drehung * Math.PI / 180; const [c, s] = [Math.cos(w), Math.sin(w)]; const P = (x: number, y: number): Punkt2 => [o.x + x * c - y * s, o.y + x * s + y * c]
  return <g pointerEvents="none">{[...d.teile].sort((a, b) => a.z + a.hoehe - b.z - b.hoehe).map((t, i) => { const e: Punkt2[] = t.form === 'zylinder' ? Array.from({ length: 24 }, (_, k) => P(t.x + Math.cos(k * Math.PI / 12) * t.breite / 2, t.y + Math.sin(k * Math.PI / 12) * t.tiefe / 2)) : ([[-1, -1], [1, -1], [1, 1], [-1, 1]] as const).map(([a, b]) => P(t.x + a * t.breite / 2, t.y + b * t.tiefe / 2)); return <path key={i} d={pfad(e)} fill={t.farbe ?? d.farbe ?? '#d8ece9'} fillOpacity=".55" stroke="#0f766e" strokeOpacity=".55" strokeWidth={0.7} {...NS} /> })}</g>
}
function Lauflinie({ punkte: p }: { punkte: Punkt2[] }) { if (p.length < 2) return null; const a = p[p.length - 2]; const b = p[p.length - 1]; const l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; const u = [(b[0] - a[0]) / l * 0.13, (b[1] - a[1]) / l * 0.13]; return <path d={`${pfad(p, false)}M${b[0] - u[0] - u[1] * .7} ${b[1] - u[1] + u[0] * .7}L${b[0]} ${b[1]}L${b[0] - u[0] + u[1] * .7} ${b[1] - u[1] - u[0] * .7}`} fill="none" stroke="#8a6d3b" strokeWidth={1.1} pointerEvents="none" {...NS} /> }

type Kette = { a: Punkt2; b: Punkt2; t: string }
/** Aeussere Masskettten: Gesamtmass und Teilung durch Waende je Hausseite, dazu lichte Raummasse */
export function masse(sicht: Sicht, geschoss: string): Kette[] {
  const w = sicht.waende.filter((x) => x.geschoss === geschoss); if (!w.length) return []
  const [x0, y0, x1, y1] = kasten(w.flatMap((q) => q.umriss)); const aus: Kette[] = []; const kette = (l: number[], f: (v: number, a: number) => Punkt2, ab: number) => { const s = [...new Set(l.map((v) => Math.round(v * 1000) / 1000))].sort((a, b) => a - b).filter((v, i, z) => !i || v - z[i - 1] > 0.02); s.slice(1).forEach((v, i) => aus.push({ a: f(s[i], ab), b: f(v, ab), t: m2(v - s[i]) })) }
  const nah = (o: Oeffnung, seite: 0 | 1 | 2 | 3) => { const l = lochVon(o); return o.geschoss === geschoss && o.inwand && [l.y0 < y0 + 0.9 && l.quer, l.y1 > y1 - 0.9 && l.quer, l.x0 < x0 + 0.6 && !l.quer, l.x1 > x1 - 0.6 && !l.quer][seite] }
  const os = (i: 0 | 1 | 2 | 3) => sicht.oeffnungen.filter((o) => nah(o, i)).flatMap((o) => { const l = lochVon(o); return i < 2 ? [l.x0, l.x1] : [l.y0, l.y1] })
  const quer = (y: number) => sicht.waende.filter((q) => q.geschoss === geschoss).flatMap((q) => { const k = kasten(q.umriss); return k[1] <= y && k[3] >= y ? [k[0], k[2]] : [] }); const laengs = (x: number) => sicht.waende.filter((q) => q.geschoss === geschoss).flatMap((q) => { const k = kasten(q.umriss); return k[0] <= x && k[2] >= x ? [k[1], k[3]] : [] })
  /** je Hausseite von innen nach aussen: nur Ketten mit Teilung, zuletzt das Gesamtmass */
  const seite = (e: [number, number], l: number[][], f: (v: number, a: number) => Punkt2) => { let ab = 0.35; const alt = new Set<string>(); for (const x of l) { const innen = [...new Set(x.filter((v) => v > e[0] + 0.02 && v < e[1] - 0.02).map((v) => Math.round(v * 1000) / 1000))].sort((a, b) => a - b); const s = innen.map((v) => v.toFixed(2)).join(); if (!innen.length || alt.has(s)) continue; alt.add(s); kette([...e, ...innen], f, ab); ab += 0.4 } kette(e, f, ab) }
  seite([x0, x1], [os(1), quer(y1 - 0.8)], (v, a) => [v, y1 + a]); seite([x0, x1], [os(0)], (v, a) => [v, y0 - a]); seite([y0, y1], [os(2), laengs(x0 + 0.9)], (v, a) => [x0 - a, v]); seite([y0, y1], [os(3)], (v, a) => [x1 + a, v])
  return aus
}
/** Namen der Objekte dort, wo sie hineinpassen und sich nicht ueberdecken; kleine Objekte zuerst. Ausgewaehlte immer. */
function objektnamen(sicht: Sicht, geschoss: string, lage: Lage, auswahl: string[]) {
  const belegt: number[][] = []; const aus: { guid: string; x: number; y: number; zeilen: string[] }[] = []
  for (const o of sicht.objekte.filter((q) => q.geschoss === geschoss && !(auswahl.length === 1 && auswahl[0] === q.guid)).sort((a, b) => Number(auswahl.includes(b.guid)) - Number(auswahl.includes(a.guid)) || a.breite * a.tiefe - b.breite * b.tiefe)) {
    const p = o.grund.flat().map((q) => zuBild(lage, q)); if (!p.length) continue; const [x0, y0, x1, y1] = kasten(p); const an = auswahl.includes(o.guid); const name = o.name.replace(/ \(.*\)$/, ''); const zeilen = an ? [name] : umbrechen(name, Math.floor((x1 - x0) / 5.8)); const h = zeilen.length * 11; if (!zeilen.length || (!an && h > y1 - y0)) continue
    const b = Math.max(...zeilen.map((z) => z.length)) * 5.8; const x = (x0 + x1) / 2
    for (const m of [(y0 + y1) / 2, y1 - h / 2 - 2, y0 + h / 2 + 2]) { const k = [x - b / 2, m - h / 2, x + b / 2, m + h / 2]; if (!an && belegt.some((q) => q[0] < k[2] && q[2] > k[0] && q[1] < k[3] && q[3] > k[1])) continue; belegt.push(k); aus.push({ guid: o.guid, x, y: k[1] + 9, zeilen }); break }
  }
  return aus
}
/** Schrift und Masse in Bildkoordinaten */
export function Schrift({ sicht, geschoss, lage, schichten, auswahl }: { sicht: Sicht; geschoss: string; lage: Lage; schichten: Schichten; auswahl: string[] }) {
  const orte = useMemo(() => new Map(sicht.raeume.filter((r) => r.geschoss === geschoss).map((r) => [r.guid, beschriftungsort(r.umriss)])), [sicht, geschoss]); const ketten = useMemo(() => (schichten.masse ? masse(sicht, geschoss) : []), [sicht, geschoss, schichten.masse])
  return <g className="bp-schrift" pointerEvents="none">
    {ketten.map((k, i) => { const a = zuBild(lage, k.a); const b = zuBild(lage, k.b); const l = Math.hypot(b[0] - a[0], b[1] - a[1]); let w = Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI; if (w > 90.01 || w <= -89.99) w += 180; const u = [(b[0] - a[0]) / l * 4, (b[1] - a[1]) / l * 4]; const mx = (a[0] + b[0]) / 2; const my = (a[1] + b[1]) / 2; return <g key={i}><path d={`M${a[0]} ${a[1]}L${b[0]} ${b[1]}${[a, b].map((q) => `M${q[0] - u[0] - u[1]} ${q[1] - u[1] + u[0]}L${q[0] + u[0] + u[1]} ${q[1] + u[1] - u[0]}`).join('')}`} stroke="#64748b" strokeWidth={0.9} fill="none" />{l > k.t.length * 6.2 + 4 && <text x={mx} y={my} dy={-4} transform={`rotate(${w} ${mx} ${my})`} textAnchor="middle" className="bp-mass">{k.t}</text>}</g> })}
    {sicht.raeume.filter((r) => r.geschoss === geschoss).map((r) => { const o = zuBild(lage, orte.get(r.guid)!); const [a, b, c, d] = kasten(r.umriss); const px = Math.min(c - a, d - b) * lage.s; const breit = Math.max(c - a, d - b) * lage.s; if (px < 26 || breit < 40) return null; const lang = Math.abs(Math.cos(lage.dreh)) > 0.5 ? (c - a) * lage.s : (d - b) * lage.s; const zeilen = umbrechen(r.name, Math.floor(lang / 7.2)); const voll = zeilen.length > 0 && px > 40 && (zeilen.length === 1 || Math.min(px, breit) > 56); const n = voll ? zeilen.length : 1; const f = voll && lang > 52; return <g key={r.guid} className={auswahl.includes(r.guid) ? 'an' : ''}>{(voll ? zeilen : [r.code]).map((z, i) => <text key={i} x={o[0]} y={o[1]} dy={(i - (n - 1) / 2) * 14 + (f ? -3 : 4)} textAnchor="middle" className="bp-raumname">{z}</text>)}{f && <text x={o[0]} y={o[1]} dy={(n - 1) / 2 * 14 + 12} textAnchor="middle" className="bp-flaeche">{m2(r.flaeche, 2)} m²{lang > 150 && px > 70 && r.umriss.length === 4 ? ` · ${m2(c - a)} × ${m2(d - b)}` : ''}</text>}</g> })}
    {schichten.objekte && schichten.moebelnamen && objektnamen(sicht, geschoss, lage, auswahl).map((o) => <text key={o.guid} x={o.x} y={o.y} textAnchor="middle" className="bp-objekt">{o.zeilen.map((z, i) => <tspan key={i} x={o.x} dy={i ? 11 : 0}>{z}</tspan>)}</text>)}
    {schichten.punkte && sicht.punkte.filter((p) => p.lage && p.geschoss === geschoss && p.status !== 'erledigt').map((p) => { const q = zuBild(lage, p.lage!); return <g key={p.guid} data-guid={p.guid} data-art="punkt" pointerEvents="auto" className={`bp-punkt${auswahl.includes(p.guid) ? ' an' : ''}`} transform={`translate(${q[0]} ${q[1]})`}><title>{p.titel}</title><path d="M0 0C-3 -7 -9 -10 -9 -17A9 9 0 0 1 9 -17C9 -10 3 -7 0 0Z" /><text y="-13" textAnchor="middle">!</text></g> })}
  </g>
}
export const einbauText = (e: Einbau) => `${TYPNAME[String(e.eigenschaften.Typ)] ?? e.name}`

/** Raumnamen auf hoechstens drei Zeilen umbrechen; leer, wenn ein Wort nicht passt */
function umbrechen(t: string, n: number): string[] { const w = t.replace(/\s*\/\s*/g, ' / ').split(/\s+/).filter((x) => x !== '/'); const l: string[] = []; for (const x of w) { if (x.length > n) return []; const v = l[l.length - 1]; if (v !== undefined && v.length + 1 + x.length <= n) l[l.length - 1] = `${v} ${x}`; else l.push(x) } return l.length > 3 ? [] : l }
