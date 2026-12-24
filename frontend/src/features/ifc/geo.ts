// STROM184_GEO: Geometrie fuer Blueprint und Wanddetail. Modellkoordinaten in Metern, x nach rechts, y nach oben (vor der Plandrehung).
import type { Punkt2, Sicht } from './api'

export type Lage = { cx: number; cy: number; s: number; w: number; h: number; dreh: number }
export const abst = (a: Punkt2, b: Punkt2) => Math.hypot(b[0] - a[0], b[1] - a[1])
export const rund = (v: number, fein = false) => { const q = fein ? 1000 : 100; return Math.round(v * q) / q + 0 }
export const flaeche = (p: Punkt2[]) => Math.abs(p.reduce((s, a, i) => { const b = p[(i + 1) % p.length]; return s + a[0] * b[1] - b[0] * a[1] }, 0)) / 2
export const mitte = (p: Punkt2[]): Punkt2 => { let a = 0; let x = 0; let y = 0; p.forEach((q, i) => { const r = p[(i + 1) % p.length]; const k = q[0] * r[1] - r[0] * q[1]; a += k; x += (q[0] + r[0]) * k; y += (q[1] + r[1]) * k }); return Math.abs(a) < 1e-9 ? p[0] ?? [0, 0] : [x / (3 * a), y / (3 * a)] }
export const innen = (p: Punkt2, v: Punkt2[]) => { let k = false; for (let i = 0, j = v.length - 1; i < v.length; j = i++) if ((v[i][1] > p[1]) !== (v[j][1] > p[1]) && p[0] < (v[j][0] - v[i][0]) * (p[1] - v[i][1]) / (v[j][1] - v[i][1]) + v[i][0]) k = !k; return k }
export const kasten = (p: Punkt2[]): [number, number, number, number] => p.reduce<[number, number, number, number]>((b, q) => [Math.min(b[0], q[0]), Math.min(b[1], q[1]), Math.max(b[2], q[0]), Math.max(b[3], q[1])], [Infinity, Infinity, -Infinity, -Infinity])
/** Guter Platz fuer eine Beschriftung: Schwerpunkt oder der innerste Punkt eines Rasters */
export function beschriftungsort(p: Punkt2[]): Punkt2 {
  const m = mitte(p); const rand = (q: Punkt2) => Math.min(...p.map((a, i) => aufStrecke(q, a, p[(i + 1) % p.length]).d)); if (innen(m, p) && rand(m) > 0.35) return m
  const [a, b, c, d] = kasten(p); let best = m; let b0 = innen(m, p) ? rand(m) : -1
  for (let i = 1; i < 14; i++) for (let j = 1; j < 14; j++) { const q: Punkt2 = [a + (c - a) * i / 14, b + (d - b) * j / 14]; if (!innen(q, p)) continue; const r = rand(q); if (r > b0 + 0.02) { b0 = r; best = q } }
  return best
}
export function aufStrecke(p: Punkt2, a: Punkt2, b: Punkt2) { const dx = b[0] - a[0]; const dy = b[1] - a[1]; const l = dx * dx + dy * dy; const t = l < 1e-12 ? 0 : Math.min(1, Math.max(0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l)); const q: Punkt2 = [a[0] + t * dx, a[1] + t * dy]; return { q, t, d: abst(p, q) } }
/** Modell -> Bildschirm (relativ zur Zeichenflaeche) und zurueck */
export const zuBild = (l: Lage, p: ArrayLike<number>): Punkt2 => { const c = Math.cos(l.dreh); const s = Math.sin(l.dreh); const x = p[0] - l.cx; const y = p[1] - l.cy; return [l.w / 2 + (x * c - y * s) * l.s, l.h / 2 - (x * s + y * c) * l.s] }
export const zuModell = (l: Lage, x: number, y: number): Punkt2 => { const c = Math.cos(l.dreh); const s = Math.sin(l.dreh); const a = (x - l.w / 2) / l.s; const b = -(y - l.h / 2) / l.s; return [l.cx + a * c + b * s, l.cy - a * s + b * c] }
export const matrix = (l: Lage) => { const c = Math.cos(l.dreh) * l.s; const s = Math.sin(l.dreh) * l.s; const [x, y] = zuBild(l, [0, 0]); return `matrix(${c} ${-s} ${-s} ${-c} ${x} ${y})` }
export const pfad = (p: Punkt2[], zu = true) => (p.length ? `M${p.map((q) => `${q[0]} ${q[1]}`).join('L')}${zu ? 'Z' : ''}` : '')

// ---- Einrasten
export type Fang = { p: Punkt2; art: 'ecke' | 'kante' | 'achse' | 'raster'; hilfen: [Punkt2, Punkt2][] }
export type Fangnetz = { ecken: Punkt2[]; kanten: [Punkt2, Punkt2][]; xs: number[]; ys: number[] }
export function fangnetz(sicht: Sicht, geschosse: string[], ohne: Set<string> = new Set()): Fangnetz {
  const ecken: Punkt2[] = []; const kanten: [Punkt2, Punkt2][] = []; const dazu = (u: Punkt2[]) => u.forEach((p, i) => { ecken.push(p); kanten.push([p, u[(i + 1) % u.length]]) })
  for (const g of geschosse) {
    for (const r of sicht.raeume) if (r.geschoss === g && !ohne.has(r.guid)) dazu(r.umriss)
    for (const w of sicht.waende) if (w.geschoss === g && !ohne.has(w.guid)) dazu(w.umriss)
    for (const b of sicht.bauteile) if (b.geschoss === g && !ohne.has(b.guid) && ['IfcChimney', 'IfcColumn'].includes(b.klasse)) b.grund.forEach(dazu)
  }
  const ein = (l: number[]) => [...new Set(l.map((v) => Math.round(v * 1000) / 1000))].sort((a, b) => a - b); return { ecken, kanten, xs: ein(ecken.map((p) => p[0])), ys: ein(ecken.map((p) => p[1])) }
}
const naechste = (l: number[], v: number, w: number) => { let b: number | null = null; let d = w; for (const x of l) { const q = Math.abs(x - v); if (q < d) { d = q; b = x } } return b }
export function einrasten(n: Fangnetz | null, p: Punkt2, weite: number, fein: boolean): Fang {
  if (n) {
    let e: Punkt2 | null = null; let de = weite * 1.2; for (const q of n.ecken) { const a = abst(p, q); if (a < de) { de = a; e = q } }
    let k: Punkt2 | null = null; let dk = weite * 0.7; let ka: [Punkt2, Punkt2] | null = null; for (const l of n.kanten) { const q = aufStrecke(p, l[0], l[1]); if (q.d < dk) { dk = q.d; k = q.q; ka = l } }
    if (e && (!k || de < weite * 0.4 || de <= dk * 2.5 + weite * 0.15)) return { p: e, art: 'ecke', hilfen: [] }                // Ecke gewinnt, ausser die Kante liegt deutlich naeher
    if (k && ka) { const [a, b] = ka; if (Math.abs(a[0] - b[0]) < 1e-6) { const y = naechste(n.ys, k[1], weite * 0.6); return { p: [a[0], y ?? rund(k[1], fein)], art: 'kante', hilfen: y === null ? [] : [[[k[0] - 60, y], [k[0] + 60, y]]] } } if (Math.abs(a[1] - b[1]) < 1e-6) { const x = naechste(n.xs, k[0], weite * 0.6); return { p: [x ?? rund(k[0], fein), a[1]], art: 'kante', hilfen: x === null ? [] : [[[x, k[1] - 60], [x, k[1] + 60]]] } } return { p: k, art: 'kante', hilfen: [] } }
    const x = naechste(n.xs, p[0], weite * 0.8); const y = naechste(n.ys, p[1], weite * 0.8)
    if (x !== null || y !== null) { const q: Punkt2 = [x ?? rund(p[0], fein), y ?? rund(p[1], fein)]; const h: [Punkt2, Punkt2][] = []; if (x !== null) h.push([[x, p[1] - 60], [x, p[1] + 60]]); if (y !== null) h.push([[p[0] - 60, y], [p[0] + 60, y]]); return { p: q, art: 'achse', hilfen: h } }
  }
  return { p: [rund(p[0], fein), rund(p[1], fein)], art: 'raster', hilfen: [] }
}
/** Bewegung einer Form so korrigieren, dass ihre Kanten an vorhandenen Linien sitzen */
export function andocken(n: Fangnetz | null, form: Punkt2[], dx: number, dy: number, weite: number, fein: boolean): { dx: number; dy: number; hilfen: [Punkt2, Punkt2][] } {
  let ax = rund(dx, fein); let ay = rund(dy, fein); const h: [Punkt2, Punkt2][] = []; if (!n) return { dx: ax, dy: ay, hilfen: h }
  let bx = weite; let by = weite; const xs = [...new Set(form.map((p) => p[0]))]; const ys = [...new Set(form.map((p) => p[1]))]; let hx: number | null = null; let hy: number | null = null
  for (const v of xs) { const t = naechste(n.xs, v + dx, bx); if (t !== null) { bx = Math.abs(t - v - dx); ax = t - v; hx = t } } for (const v of ys) { const t = naechste(n.ys, v + dy, by); if (t !== null) { by = Math.abs(t - v - dy); ay = t - v; hy = t } }
  if (hx !== null) h.push([[hx, -500], [hx, 500]]); if (hy !== null) h.push([[-500, hy], [500, hy]]); return { dx: ax, dy: ay, hilfen: h }
}
/** Auf 0/45/90 Grad zum vorigen Punkt festhalten */
export function winkelfest(a: Punkt2, p: Punkt2, fein: boolean, schritt = Math.PI / 4): Punkt2 { const w = Math.round(Math.atan2(p[1] - a[1], p[0] - a[0]) / schritt) * schritt; const l = (p[0] - a[0]) * Math.cos(w) + (p[1] - a[1]) * Math.sin(w); return [rund(a[0] + Math.cos(w) * l, fein), rund(a[1] + Math.sin(w) * l, fein)] }

// ---- Treppen: Formen aus Laeufen und Viertelwendungen
export type Treppenform = 'gerade' | 'viertel' | 'halb' | 'podest' | 'halbpodest'
export type Treppenmass = { form: Treppenform; breite: number; tiefe: number; lauf: number; steigungen: number; wendel: number; spiegeln: boolean; dreh: number; umkehren?: boolean }
export type Stufe = { nr: number; punkte: Punkt2[] }
const schneide = (p: Punkt2[], a: number, b: number, c: number): Punkt2[] => { const aus: Punkt2[] = []; p.forEach((q, i) => { const r = p[(i + 1) % p.length]; const d = a * q[0] + b * q[1] - c; const e = a * r[0] + b * r[1] - c; if (d <= 1e-9) aus.push(q); if ((d < 0 && e > 0) || (d > 0 && e < 0)) { const t = d / (d - e); aus.push([q[0] + (r[0] - q[0]) * t, q[1] + (r[1] - q[1]) * t]) } }); return aus }
/** Stufen in einem Rechteck breite x tiefe, Antritt unten links, Laufrichtung nach oben. Danach spiegeln und drehen um die Mitte. */
export function treppenstufen(m: Treppenmass, mitteX: number, mitteY: number): Stufe[] {
  const B = m.breite; const T = m.tiefe; const n = Math.max(m.steigungen - 1, 1); const l: Punkt2[][] = []; const r4 = (x0: number, y0: number, x1: number, y1: number): Punkt2[] => [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
  if (m.form === 'gerade') for (let i = 0; i < n; i++) l.push(r4(0, T * i / n, B, T * (i + 1) / n))
  else {
    const w = Math.min(m.lauf, T * 0.8, (m.form === 'viertel' || m.form === 'podest' ? B : B / 2)); const halb = m.form.startsWith('halb'); const wd = m.form.endsWith('podest') ? 1 : Math.max(1, Math.min(m.wendel, Math.floor((n - 2) / (halb ? 2 : 1))))
    const ecke = (x: number, y: number, a0: number) => { const q = r4(x - w, y, x, y + w); for (let i = 0; i < wd; i++) { const s = (k: number) => Math.PI - (Math.PI / 2) * k / wd + a0; const a = s(i); const b = s(i + 1); let p = q.map((c) => [c[0] - x, c[1] - y] as Punkt2); if (i > 0) p = schneide(p, -Math.sin(a), Math.cos(a), 0); if (i < wd - 1) p = schneide(p, Math.sin(b), -Math.cos(b), 0); l.push(p.map((c) => [c[0] + x, c[1] + y])) } }
    const gerade = n - wd * (halb ? 2 : 1); const g1 = T - w; const g2 = halb ? B - 2 * w : B - w; const g3 = halb ? T - w : 0; const L = g1 + g2 + g3; const k2 = g2 > 0.05 ? Math.max(Math.round(gerade * g2 / L), halb ? 0 : 1) : 0; const k1 = halb ? Math.ceil((gerade - k2) / 2) : Math.max(gerade - k2, 0); const k3 = Math.max(gerade - k1 - k2, 0)
    for (let i = 0; i < k1; i++) l.push(r4(0, g1 * i / k1, w, g1 * (i + 1) / k1))
    ecke(w, T - w, 0)
    /* schmales Treppenauge: die beiden Eckstufen reichen bis zur Mitte */
    if (halb && !k2 && g2 > 1e-6) { const e = l[l.length - 1]; const i = e.findIndex((p, j) => { const q = e[(j + 1) % e.length]; return Math.abs(p[0] - w) < 1e-6 && Math.abs(q[0] - w) < 1e-6 && Math.abs(p[1] - q[1]) > 0.01 }); if (i >= 0) { const m1 = w + g2 / 2; e.splice(i + 1, 0, [m1, e[i][1]], [m1, e[(i + 1) % e.length][1]]) } }
    for (let i = 0; i < k2; i++) l.push(r4(w + g2 * i / k2, T - w, w + g2 * (i + 1) / k2, T))
    if (halb) { const q: Punkt2[][] = []; const vor = l.length; ecke(w, T - w, 0); if (!k2 && g2 > 1e-6) { l.pop(); l.push(l[vor - 1].map((c) => [...c] as Punkt2)) } while (l.length > vor) q.unshift(l.pop()!); q.reverse().forEach((p) => l.push(p.map((c) => [B - c[0], c[1]] as Punkt2))); for (let i = 0; i < k3; i++) l.push(r4(B - w, T - w - g3 * (i + 1) / k3, B, T - w - g3 * i / k3)) }
  }
  const c = Math.round(Math.cos(m.dreh * Math.PI / 180)); const s = Math.round(Math.sin(m.dreh * Math.PI / 180))
  if (m.umkehren) l.reverse()
  return l.filter((p) => p.length > 2 && flaeche(p) > 0.002).map((p, i) => ({ nr: i + 1, punkte: p.map(([x, y]) => { const u = (m.spiegeln ? B - x : x) - B / 2; const v = y - T / 2; return [Math.round((mitteX + u * c - v * s) * 1e4) / 1e4, Math.round((mitteY + u * s + v * c) * 1e4) / 1e4] as Punkt2 }) }))
}

// ---- Entzerrung: vier Bildecken auf ein Rechteck (Homographie als CSS-matrix3d)
export function homographie(von: Punkt2[], nach: Punkt2[]): number[] | null {
  const A: number[][] = []; for (let i = 0; i < 4; i++) { const [x, y] = von[i]; const [u, v] = nach[i]; A.push([x, y, 1, 0, 0, 0, -u * x, -u * y, u], [0, 0, 0, x, y, 1, -v * x, -v * y, v]) }
  for (let i = 0; i < 8; i++) { let p = i; for (let j = i + 1; j < 8; j++) if (Math.abs(A[j][i]) > Math.abs(A[p][i])) p = j; if (Math.abs(A[p][i]) < 1e-12) return null; [A[i], A[p]] = [A[p], A[i]]; for (let j = 0; j < 8; j++) { if (j === i) continue; const f = A[j][i] / A[i][i]; for (let k = i; k < 9; k++) A[j][k] -= f * A[i][k] } }
  return [...A.map((z, i) => z[8] / z[i]), 1]
}
export const cssMatrix = (h: number[]) => `matrix3d(${[h[0], h[3], 0, h[6], h[1], h[4], 0, h[7], 0, 0, 1, 0, h[2], h[5], 0, h[8]].join(',')})`

export type Abstaende = { links: number | null; rechts: number | null; hinten: number | null; vorne: number | null }
/** Lichter Abstand eines Objekts zu den Raumwaenden, in seinen eigenen Richtungen (hinten = Seite zur Wand). Je Seite zaehlt die engste Stelle. */
export function wandabstaende(umriss: Punkt2[], o: { x: number; y: number; breite: number; tiefe: number; drehung: number }): Abstaende {
  const w = o.drehung * Math.PI / 180; const r: Punkt2 = [Math.cos(w), Math.sin(w)]; const h: Punkt2 = [-Math.sin(w), Math.cos(w)]
  const strahl = (p: Punkt2, d: Punkt2): number | null => { let best: number | null = null; for (let i = 0; i < umriss.length; i++) { const a = umriss[i]; const b = umriss[(i + 1) % umriss.length]; const e: Punkt2 = [b[0] - a[0], b[1] - a[1]]; const n = d[0] * e[1] - d[1] * e[0]; if (Math.abs(n) < 1e-9) continue; const q: Punkt2 = [a[0] - p[0], a[1] - p[1]]; const t = (q[0] * e[1] - q[1] * e[0]) / n; const u = (q[0] * d[1] - q[1] * d[0]) / n; if (t > -0.3 && u >= -1e-6 && u <= 1 + 1e-6 && (best === null || t < best)) best = t } return best }
  const seite = (d: Punkt2, quer: Punkt2, halb: number, breit: number) => { const l = [-0.98, 0, 0.98].map((k) => strahl([o.x + d[0] * halb + quer[0] * breit * k, o.y + d[1] * halb + quer[1] * breit * k], d)).filter((v): v is number => v !== null); return l.length ? Math.min(...l) : null }
  const [b, t] = [o.breite / 2, o.tiefe / 2]; return { rechts: seite(r, h, b, t), links: seite([-r[0], -r[1]], h, b, t), hinten: seite(h, r, t, b), vorne: seite([-h[0], -h[1]], r, t, b) }
}
/** Objekt so schieben, dass der Abstand auf einer Seite stimmt */
export function abstandSetzen(o: { x: number; y: number; drehung: number }, seite: keyof Abstaende, alt: number, neu: number): Punkt2 { const w = o.drehung * Math.PI / 180; const r: Punkt2 = [Math.cos(w), Math.sin(w)]; const h: Punkt2 = [-Math.sin(w), Math.cos(w)]; const d = seite === 'rechts' ? r : seite === 'links' ? [-r[0], -r[1]] : seite === 'hinten' ? h : [-h[0], -h[1]]; const k = alt - neu; return [o.x + d[0] * k, o.y + d[1] * k] }
