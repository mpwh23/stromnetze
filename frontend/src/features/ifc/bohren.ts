// STROM186_BOHREN: Was sitzt an dieser Stelle in der Wand? Rechnet nur mit dem, was im Modell steht, und mit den ueblichen Installationszonen (DIN 18015-3).
import { innen } from './geo'
import { m2, TYPNAME, type Punkt2, type Raum, type Sicht, type Typen, type Wand } from './api'

export type Gefahr = { guid: string; name: string; art: 'leitung' | 'teil'; gegenseite: boolean; vermutet: boolean; tief: number; strecke?: [Punkt2, Punkt2]; kasten?: [number, number, number, number] }
export type Zone = { u0: number; u1: number; h0: number; h1: number; name: string }
export type Wandlage = { r: Raum; w: Wand; hoch: number; gefahren: Gefahr[]; zonen: Zone[]; fertig: boolean; dicke: (u: number) => number | null; decke: (u: number) => number; dahinter: (u: number, dicke: number) => { raum: Raum | null; wand: Wand | null; links: number } }
export type Stufe = 'rot' | 'gelb' | 'frei'
export type Urteil = { stufe: Stufe; gruende: { stufe: Stufe; text: string; guid?: string }[]; dicke: number | null; durch: boolean }
const cm = (v: number) => `${m2(Math.max(v, 0) * 100, v < 0.1 ? 1 : 0).replace(/,0$/, '')} cm`
const klemm = (v: number, a: number, b: number) => Math.min(Math.max(v, a), b)

/** Alles, was in oder auf dieser Wand sitzt, in Wandkoordinaten: u = von links, h = ueber Boden */
export function wandlage(s: Sicht, r: Raum, w: Wand, typen?: Typen): Wandlage {
  const n = w.normale; const t: Punkt2 = [n[1], -n[0]]; const hoch = Math.max(...w.profil.map((q) => q[1])); const U = (x: number, y: number) => (x - w.links[0]) * t[0] + (y - w.links[1]) * t[1]; const T = (x: number, y: number) => (x - w.links[0]) * n[0] + (y - w.links[1]) * n[1]
  const waende = s.waende.filter((q) => q.geschoss === r.geschoss); const inWand = (p: Punkt2) => waende.some((q) => innen(p, q.umriss)); const merk = new Map<number, number | null>()
  const dicke = (u0: number) => { const k = Math.round(klemm(u0, 0.01, w.laenge - 0.01) * 50); if (merk.has(k)) return merk.get(k)!; const u = klemm(k / 50, 0.01, w.laenge - 0.01); const a: Punkt2 = [w.links[0] + t[0] * u, w.links[1] + t[1] * u]; let d = 0; let start = 0.006; while (start < 0.05 && !inWand([a[0] + n[0] * start, a[1] + n[1] * start])) start += 0.008; if (start < 0.05) for (d = start; d < 1.2 && inWand([a[0] + n[0] * d, a[1] + n[1] * d]); d += 0.005); const e = d ? Math.round(d * 200) / 200 : null; merk.set(k, e); return e }
  const decke = (u: number) => { const l = w.profil; let best = 0; for (let i = 0; i < l.length; i += 1) { const [a, b] = [l[i], l[(i + 1) % l.length]]; const [x0, x1] = [Math.min(a[0], b[0]), Math.max(a[0], b[0])]; if (u < x0 - 1e-6 || u > x1 + 1e-6 || x1 - x0 < 1e-6) continue; best = Math.max(best, a[1] + (b[1] - a[1]) * (u - a[0]) / (b[0] - a[0])) } return best || hoch }
  const mass = new Map((typen?.typen ?? []).map((q) => [q.typ, q])); const gefahren: Gefahr[] = []; const mitte = dicke(w.laenge / 2) ?? 0.12
  for (const e of s.einbauten) {
    const vermutet = String(e.eigenschaften.Herkunft ?? '') === 'vermutet'
    if (e.punkte) {
      for (let i = 0; i + 1 < e.punkte.length; i += 1) {
        const [a, b] = [e.punkte[i], e.punkte[i + 1]]; const A = [U(a[0], a[1]), a[2] - r.z0, T(a[0], a[1])]; const B = [U(b[0], b[1]), b[2] - r.z0, T(b[0], b[1])]; let [k0, k1] = [0, 1]
        const schneide = (i0: number, lo: number, hi: number) => { const d = B[i0] - A[i0]; if (Math.abs(d) < 1e-9) { if (A[i0] < lo || A[i0] > hi) k1 = -1; return } const [x, y] = [(lo - A[i0]) / d, (hi - A[i0]) / d]; k0 = Math.max(k0, Math.min(x, y)); k1 = Math.min(k1, Math.max(x, y)) }
        const dd = dicke((A[0] + B[0]) / 2) ?? mitte; schneide(2, -0.08, dd + 0.08); schneide(0, -0.3, w.laenge + 0.3); schneide(1, -0.35, hoch + 0.35); if (k1 < k0) continue
        const P = (k: number) => [0, 1, 2].map((j) => A[j] + (B[j] - A[j]) * k); const [p, q] = [P(k0), P(k1)]; const tief = Math.min(p[2], q[2]); gefahren.push({ guid: e.guid, name: e.name || TYPNAME[String(e.eigenschaften.Typ)] || 'Leitung', art: 'leitung', gegenseite: tief > dd * 0.6, vermutet, tief, strecke: [[p[0], p[1]], [q[0], q[1]]] })
      }
      continue
    }
    if (!e.seite && String(e.eigenschaften.Ort) !== w.code) continue
    const typ = String(e.eigenschaften.Typ); const b = Number(e.eigenschaften.Breite) || mass.get(typ)?.breite || 0.08; const h = Number(e.eigenschaften.Hoch) || mass.get(typ)?.hoehe || 0.08; const hier = e.eigenschaften.Ort === w.code; let u: number; let z: number; let tief = 0
    if (hier) { u = Number(e.eigenschaften.Abstand_links); z = Number(e.eigenschaften.Hoehe) } else { u = U(e.lage[0], e.lage[1]); z = e.lage[2] - r.z0; tief = T(e.lage[0], e.lage[1]); const dd = dicke(u) ?? mitte; const ww = s.raeume.find((x) => x.code === e.eigenschaften.Raum)?.waende.find((x) => x.code === e.eigenschaften.Ort); if (!ww || ww.normale[0] * n[0] + ww.normale[1] * n[1] > -0.9 || tief < 0.03 || tief > dd + 0.1 || u < -0.1 || u > w.laenge + 0.1 || z < -0.2 || z > hoch + 0.2) continue }
    if (Number.isFinite(u) && Number.isFinite(z)) gefahren.push({ guid: e.guid, name: e.name, art: 'teil', gegenseite: !hier, vermutet, tief, kasten: [u - b / 2, z - h / 2, u + b / 2, z + h / 2] })
  }
  const zonen: Zone[] = [{ u0: 0, u1: w.laenge, h0: 0.15, h1: 0.45, name: 'untere Installationszone' }]
  const N = Math.max(1, Math.ceil(w.laenge / 0.25)); for (let i = 0; i < N; i += 1) { const [a, b] = [w.laenge * i / N, w.laenge * (i + 1) / N]; const o = Math.min(decke(a + 1e-4), decke(b - 1e-4)); zonen.push({ u0: a, u1: b, h0: Math.max(o - 0.45, 0), h1: Math.max(o - 0.15, 0), name: 'obere Installationszone' }) }
  if (/küche|kueche|hauswirt|wasch|werk|hobby/i.test(r.name)) zonen.push({ u0: 0, u1: w.laenge, h0: 0.9, h1: 1.3, name: 'mittlere Installationszone' })
  const senk = (a: number, b: number, name: string) => { const u0 = Math.max(a, 0); const u1 = Math.min(b, w.laenge); if (u1 - u0 > 0.01) zonen.push({ u0, u1, h0: 0, h1: decke((u0 + u1) / 2), name }) }
  senk(0.1, 0.3, 'Installationszone neben der Ecke'); senk(w.laenge - 0.3, w.laenge - 0.1, 'Installationszone neben der Ecke'); for (const o of w.oeffnungen) { const na = `Installationszone neben ${s.oeffnungen.find((x) => x.guid === o.guid)?.art === 'fenster' ? 'dem Fenster' : 'der Tür'}`; senk(o.u0 - 0.3, o.u0 - 0.1, na); senk(o.u1 + 0.1, o.u1 + 0.3, na) }
  const dahinter = (u: number, d: number) => { const p: Punkt2 = [w.links[0] + t[0] * u + n[0] * (d + 0.06), w.links[1] + t[1] * u + n[1] * (d + 0.06)]; const raum = s.raeume.find((x) => x.geschoss === r.geschoss && x.code !== r.code && innen(p, x.umriss)) ?? null; let wand: Wand | null = null; let links = 0; for (const x of raum?.waende ?? []) { if (x.normale[0] * n[0] + x.normale[1] * n[1] > -0.9) continue; const q = (p[0] - x.links[0]) * x.normale[1] - (p[1] - x.links[1]) * x.normale[0]; const a = Math.abs((p[0] - x.links[0]) * x.normale[0] + (p[1] - x.links[1]) * x.normale[1]); if (q > 0 && q < x.laenge && a < 0.2) { wand = x; links = q } } return { raum, wand, links } }
  return { r, w, hoch, gefahren, zonen, fertig: r.fertig.includes(w.code), dicke, decke, dahinter }
}

const zurStrecke = (u: number, h: number, [a, b]: [Punkt2, Punkt2]) => { const d = [b[0] - a[0], b[1] - a[1]]; const l = d[0] * d[0] + d[1] * d[1]; const k = l ? klemm(((u - a[0]) * d[0] + (h - a[1]) * d[1]) / l, 0, 1) : 0; return Math.hypot(u - a[0] - d[0] * k, h - a[1] - d[1] * k) }
const zumKasten = (u: number, h: number, k: [number, number, number, number]) => Math.hypot(Math.max(k[0] - u, 0, u - k[2]), Math.max(k[1] - h, 0, h - k[3]))
/** Bohrung an (u, h), Tiefe und Durchmesser in Metern */
export function pruefeBohrung(l: Wandlage, u: number, h: number, tiefe: number, durchmesser: number): Urteil {
  const d = l.dicke(u); const durch = d !== null && tiefe >= d - 0.002; const g: Urteil['gruende'] = []; const R = durchmesser / 2; const auf = l.w.oeffnungen.find((o) => u > o.u0 && u < o.u1 && h > o.h0 && h < o.h1)
  if (auf) return { stufe: 'rot', gruende: [{ stufe: 'rot', text: 'Hier ist eine Tür oder ein Fenster.', guid: auf.guid }], dicke: d, durch }
  if (u < 0 || u > l.w.laenge || h < 0 || h > l.decke(u)) return { stufe: 'rot', gruende: [{ stufe: 'rot', text: 'Diese Stelle liegt außerhalb der Wand.' }], dicke: d, durch }
  const nah = new Map<string, { a: number; q: Gefahr }>(); for (const q of l.gefahren) { const a = (q.strecke ? zurStrecke(u, h, q.strecke) : zumKasten(u, h, q.kasten!)) - R; const v = nah.get(q.guid); if (!v || a < v.a) nah.set(q.guid, { a, q }) }
  for (const { a, q } of [...nah.values()].sort((x, y) => x.a - y.a)) {
    const erreicht = !q.gegenseite || tiefe > q.tief - 0.07; const rot = q.vermutet ? 0.15 : 0.05; const wo = a <= 0.001 ? 'genau hier' : `${cm(a)} entfernt`; const seite = q.gegenseite ? ', auf der anderen Seite der Wand' : ''; const zusatz = q.vermutet ? ' Die Lage ist nur vermutet.' : ''
    if (a < rot) g.push({ stufe: erreicht ? 'rot' : 'gelb', text: `${q.name}: ${wo}${seite}.${zusatz}${erreicht ? '' : ` Bei ${cm(tiefe)} Tiefe reicht der Bohrer nicht bis dorthin.`}`, guid: q.guid }); else if (a < 0.15 && erreicht) g.push({ stufe: 'gelb', text: `${q.name}: ${wo}${seite}.${zusatz}`, guid: q.guid })
  }
  for (const q of l.gefahren) if (q.kasten && (!q.gegenseite || tiefe > q.tief - 0.07) && u > q.kasten[0] - 0.05 - R && u < q.kasten[2] + 0.05 + R && !g.some((x) => x.guid === q.guid)) g.push({ stufe: 'gelb', text: `${h > q.kasten[3] ? 'Senkrecht über' : 'Senkrecht unter'} „${q.name}“. Die Zuleitung läuft oft gerade nach oben oder unten.`, guid: q.guid })
  for (const na of new Set(l.zonen.filter((z) => u + R > z.u0 && u - R < z.u1 && h + R > z.h0 && h - R < z.h1).map((z) => z.name))) g.push({ stufe: 'gelb', text: `Liegt in der ${na.replace(/^(untere|obere|mittlere) /, '$1n ')}. Hier verlaufen Leitungen üblicherweise.` })
  if (durch) { const b = l.dahinter(u, d!); g.push({ stufe: b.raum ? 'frei' : 'gelb', text: b.raum ? `Der Bohrer kommt durch: ${b.raum.name}${b.wand ? `, Wand ${b.wand.code}, ${m2(b.links)} m von links, ${m2(h + l.r.z0 - b.raum.z0)} m hoch` : ''}.` : 'Der Bohrer kommt durch die Wand nach außen oder zum Nachbarn.' }) }
  const stufe: Stufe = g.some((x) => x.stufe === 'rot') ? 'rot' : g.some((x) => x.stufe === 'gelb') ? 'gelb' : 'frei'; const o = { rot: 0, gelb: 1, frei: 2 }; return { stufe, gruende: g.sort((x, y) => o[x.stufe] - o[y.stufe]), dicke: d, durch }
}
/** Naechste Stelle ohne Bedenken, bevorzugt auf gleicher Hoehe; sonst die naechste, die wenigstens nicht rot ist */
export function ausweichen(l: Wandlage, u: number, h: number, tiefe: number, durchmesser: number): { u: number; h: number; stufe: Stufe } | null {
  let best: { u: number; h: number; stufe: Stufe; k: number } | null = null; const eigen = pruefeBohrung(l, u, h, tiefe, durchmesser).stufe; if (eigen === 'frei') return null
  for (let i = -30; i <= 30; i += 1) for (let j = -30; j <= 30; j += 1) { const [x, y] = [Math.round((u + i * 0.02) * 100) / 100, Math.round((h + j * 0.02) * 100) / 100]; if (x < 0.03 || x > l.w.laenge - 0.03 || y < 0.03 || y > l.decke(x) - 0.03) continue; const k0 = Math.hypot(i, j * 1.6) * 0.02; if (best?.stufe === 'frei' && k0 >= best.k) continue; const s = pruefeBohrung(l, x, y, tiefe, durchmesser + 0.04).stufe; if (s === 'rot' || (eigen === 'gelb' && s === 'gelb')) continue; const k = k0 + (s === 'gelb' ? 10 : 0); if (!best || k < best.k) best = { u: x, h: y, stufe: s, k } }
  return best && { u: best.u, h: best.h, stufe: best.stufe }
}
