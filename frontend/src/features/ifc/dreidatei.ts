// STROM186_DREIDATEI: 3D-Dateien (GLB, glTF, OBJ, STL) lesen und zu einer leichten Form fuer das Hausmodell machen. Wird erst geladen, wenn jemand eine Datei waehlt.
import * as THREE from 'three'
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js'
import { MTLLoader } from 'three/examples/jsm/loaders/MTLLoader.js'
import { OBJLoader } from 'three/examples/jsm/loaders/OBJLoader.js'
import { STLLoader } from 'three/examples/jsm/loaders/STLLoader.js'
import { MeshoptDecoder } from 'three/examples/jsm/libs/meshopt_decoder.module.js'
import { MeshoptSimplifier } from 'three/examples/jsm/libs/meshopt_simplifier.module.js'
import type { Netzform } from './api'

export type Einheit = 'm' | 'cm' | 'mm' | 'zoll'
export const EINHEIT: Record<Einheit, number> = { m: 1, cm: 0.01, mm: 0.001, zoll: 0.0254 }
/** Dreiecke in Dateieinheiten, z nach oben; je Dreieck eine Farbe (Nummer in farben) */
export type Rohform = { name: string; p: Float32Array; farbe: Uint8Array; farben: { rgb: [number, number, number]; durch: number }[]; einheit: Einheit; dreiecke: number }
const ZIEL = { fein: 15000, mittel: 6000, grob: 2000 } as const
export type Stufe = keyof typeof ZIEL
export const MAX_FARBEN = 12

export async function lesen(dateien: File[]): Promise<Rohform> {
  const endung = (f: File) => f.name.toLowerCase().split('.').pop() ?? ''; const haupt = dateien.find((f) => ['glb', 'gltf', 'obj', 'stl'].includes(endung(f)))
  if (!haupt) throw new Error(dateien.length ? `„${dateien[0].name}“ kann die App nicht lesen. Möglich sind GLB, glTF, OBJ und STL.` : 'Keine Datei gewählt.')
  if (haupt.size > 150e6) throw new Error('Die Datei ist größer als 150 MB. Bitte vorher verkleinern.')
  const adressen = new Map<string, string>(); const beide = new Map(dateien.map((f) => [f.name.toLowerCase(), f])); let fehlt = ''
  const amt = new THREE.LoadingManager(); amt.setURLModifier((u) => { if (/^(blob|data):/.test(u)) return u; const n = decodeURIComponent(u.split(/[\\/]/).pop() ?? '').toLowerCase(); const f = beide.get(n); if (!f) { fehlt = fehlt || n; return 'data:application/octet-stream;base64,' } if (!adressen.has(n)) adressen.set(n, URL.createObjectURL(f)); return adressen.get(n)! })
  const fertig = new Promise<void>((ok) => { amt.onLoad = () => ok(); window.setTimeout(ok, 12000) })
  try {
    let wurzel: THREE.Object3D; let hoch: 'y' | 'z' = 'y'; const art = endung(haupt)
    if (art === 'stl') { const g = new STLLoader().parse(await haupt.arrayBuffer()); const mitFarbe = Boolean(g.getAttribute('color')); wurzel = new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: mitFarbe ? '#ffffff' : '#c3c8ce', vertexColors: mitFarbe })); hoch = 'z' }
    else if (art === 'obj') {
      const l = new OBJLoader(amt); const m = dateien.find((f) => endung(f) === 'mtl')
      if (m) { const mt = new MTLLoader(amt).parse(await m.text(), ''); mt.preload(); l.setMaterials(mt) }
      wurzel = l.parse(await haupt.text()); if (m && dateien.length > 2) await fertig
    } else {
      const l = new GLTFLoader(amt); l.setMeshoptDecoder(MeshoptDecoder)
      try { wurzel = (await l.parseAsync(art === 'glb' ? await haupt.arrayBuffer() : await haupt.text(), '')).scene } catch (e) {
        const t = String((e as Error)?.message ?? e); if (/DRACO/i.test(t)) throw new Error('Diese Datei ist mit Draco gepackt, das liest die App nicht. Bitte ohne Draco-Kompression speichern, zum Beispiel in Blender beim Export „Compression“ ausschalten.'); if (/KTX2|basis/i.test(t)) throw new Error('Die Texturen dieser Datei sind als KTX2 gepackt, das liest die App nicht. Bitte mit PNG oder JPG speichern.')
        throw new Error(fehlt ? `Zu dieser Datei gehört noch „${fehlt}“. Bitte beide zusammen auswählen oder das Modell als GLB speichern.` : 'Die Datei ist beschädigt oder kein gültiges glTF.')
      }
      if (fehlt && !/\.(png|jpe?g|webp|ktx2|avif)$/.test(fehlt)) throw new Error(`Zu dieser Datei gehört noch „${fehlt}“. Bitte beide zusammen auswählen oder das Modell als GLB speichern.`)
    }
    return sammeln(wurzel, haupt.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').trim().slice(0, 60) || 'Objekt', hoch, art === 'glb' || art === 'gltf')
  } finally { for (const u of adressen.values()) URL.revokeObjectURL(u) }
}

type Bild = { d: Uint8ClampedArray; b: number; h: number } | null
function pixel(t: THREE.Texture | null | undefined, merk: Map<unknown, Bild>): Bild {
  const i = t?.image as (CanvasImageSource & { width: number; height: number }) | undefined; if (!t || !i || !i.width) return null; const da = merk.get(i); if (da !== undefined) return da
  let r: Bild = null; try { const c = document.createElement('canvas'); c.width = Math.min(i.width, 256); c.height = Math.min(i.height, 256); const x = c.getContext('2d', { willReadFrequently: true })!; x.drawImage(i, 0, 0, c.width, c.height); r = { d: x.getImageData(0, 0, c.width, c.height).data, b: c.width, h: c.height } } catch { /* Bild nicht lesbar: nur die Grundfarbe */ } merk.set(i, r); return r
}
function sammeln(wurzel: THREE.Object3D, name: string, hoch: 'y' | 'z', gltf: boolean): Rohform {
  wurzel.updateMatrixWorld(true); const P: number[] = []; const C: number[] = []; const merk = new Map<unknown, Bild>(); const v = [new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3()]; const inst = new THREE.Matrix4(); const W = new THREE.Matrix4(); const col = new THREE.Color(); const uv = new THREE.Vector2(); let zahl = 0
  wurzel.traverseVisible((o) => {
    const m = o as THREE.Mesh; if (!m.isMesh || !m.geometry?.getAttribute('position')) return; const g = m.geometry; const n = g.index ? g.index.count : g.getAttribute('position').count; const mats = Array.isArray(m.material) ? m.material : [m.material]; const gruppen = Array.isArray(m.material) && g.groups.length ? g.groups : [{ start: 0, count: n, materialIndex: 0 }]; const im = m as unknown as THREE.InstancedMesh; const mal = im.isInstancedMesh ? im.count : 1
    zahl += n / 3 * mal; if (zahl > 3e6) throw new Error('Das Modell hat mehr als drei Millionen Dreiecke. Bitte vorher vereinfachen.')
    const ec = g.getAttribute('color'); const eu = g.getAttribute('uv')
    for (let k = 0; k < mal; k += 1) {
      W.copy(m.matrixWorld); if (im.isInstancedMesh) { im.getMatrixAt(k, inst); W.multiply(inst) } const dreh = W.determinant() < 0
      for (const q of gruppen) {
        const mt = (mats[q.materialIndex ?? 0] ?? mats[0]) as THREE.MeshStandardMaterial; const b = pixel(mt?.map, merk); const durch = mt?.transparent && mt.opacity < 1 ? 1 - mt.opacity : (mt as unknown as { transmission?: number })?.transmission ? 0.7 : 0
        for (let i = q.start; i + 2 < Math.min(q.start + q.count, n); i += 3) {
          const id = [0, 1, 2].map((j) => (g.index ? g.index.getX(i + j) : i + j)); id.forEach((x, j) => m.getVertexPosition(x, v[j]).applyMatrix4(W)); if (dreh) [v[1], v[2]] = [v[2], v[1]]
          for (const x of v) if (hoch === 'y') P.push(x.x, -x.z, x.y); else P.push(x.x, x.y, x.z)
          col.copy(mt?.color ?? new THREE.Color('#c3c8ce')); let a = durch
          if (ec && mt?.vertexColors) { let [r, gr, bl] = [0, 0, 0]; for (const x of id) { r += ec.getX(x) / 3; gr += ec.getY(x) / 3; bl += ec.getZ(x) / 3 } col.r *= r; col.g *= gr; col.b *= bl }
          if (b && eu) { uv.set(0, 0); for (const x of id) { uv.x += eu.getX(x) / 3; uv.y += eu.getY(x) / 3 } mt.map!.updateMatrix(); uv.applyMatrix3(mt.map!.matrix); const f = (w: number) => w - Math.floor(w); const y = mt.map!.flipY ? 1 - f(uv.y) : f(uv.y); const z = (Math.min(Math.floor(y * b.h), b.h - 1) * b.b + Math.min(Math.floor(f(uv.x) * b.b), b.b - 1)) * 4; const t = new THREE.Color().setRGB(b.d[z] / 255, b.d[z + 1] / 255, b.d[z + 2] / 255, THREE.SRGBColorSpace); col.multiply(t); if (mt.transparent || mt.alphaTest) a = Math.max(a, 1 - b.d[z + 3] / 255) }
          if (a > 0.97) { P.length -= 9; continue }      // unsichtbar
          const s = col.getRGB({ r: 0, g: 0, b: 0 }, THREE.SRGBColorSpace); const w = (x: number) => Math.min(Math.max(Math.round(x * 255), 0), 255); C.push(w(s.r), w(s.g), w(s.b), Math.round(a * 4) * 25)
        }
      }
    }
  })
  if (!P.length) throw new Error('In der Datei sind keine Flächen. Linien und Punktwolken lassen sich nicht übernehmen.')
  const p = new Float32Array(P); const { farbe, farben } = palette(C); let [a, b] = [Infinity, -Infinity]; const gr = [0, 1, 2].map((k) => { a = Infinity; b = -Infinity; for (let i = k; i < p.length; i += 3) { a = Math.min(a, p[i]); b = Math.max(b, p[i]) } return b - a }); const D = Math.max(...gr)
  return { name, p, farbe, farben, dreiecke: p.length / 9, einheit: D < (gltf ? 30 : 8) ? 'm' : D < 400 ? 'cm' : 'mm' }
}
/** Hoechstens zwoelf Farben: haeufige behalten, aehnliche zusammenlegen */
export function palette(C: number[]): { farbe: Uint8Array; farben: Rohform['farben'] } {
  const n = C.length / 4; const z = new Map<number, [number, number, number, number, number]>(); const key = (i: number) => (C[i * 4] >> 3) << 15 | (C[i * 4 + 1] >> 3) << 10 | (C[i * 4 + 2] >> 3) << 5 | C[i * 4 + 3] / 25
  for (let i = 0; i < n; i += 1) { const k = key(i); const q = z.get(k) ?? [0, 0, 0, 0, C[i * 4 + 3]]; q[0] += C[i * 4]; q[1] += C[i * 4 + 1]; q[2] += C[i * 4 + 2]; q[3] += 1; z.set(k, q) }
  const l = [...z].map(([k, q]) => ({ k, c: [q[0] / q[3], q[1] / q[3], q[2] / q[3]], n: q[3], t: q[4] })).sort((a, b) => b.n - a.n); const wahl: typeof l = []; const ab = (a: (typeof l)[number], b: (typeof l)[number]) => Math.hypot(a.c[0] - b.c[0], a.c[1] - b.c[1], a.c[2] - b.c[2]) + Math.abs(a.t - b.t) * 3
  for (let grenze = 24; ; grenze *= 1.35) { wahl.length = 0; for (const q of l) { if (!wahl.some((w) => ab(w, q) < grenze)) wahl.push(q); if (wahl.length > MAX_FARBEN) break } if (wahl.length <= MAX_FARBEN) break }
  const nr = new Map(l.map((q) => [q.k, wahl.reduce((b, w, i) => (ab(w, q) < ab(wahl[b], q) ? i : b), 0)])); const farbe = new Uint8Array(n); for (let i = 0; i < n; i += 1) farbe[i] = nr.get(key(i))!
  return { farbe, farben: wahl.map((w) => ({ rgb: w.c.map(Math.round) as [number, number, number], durch: w.t / 100 })) }
}
/** Vierteldrehungen: kippen um x, drehen um z */
export function gedreht(r: Rohform, was: 'kippen' | 'drehen'): Rohform { const p = new Float32Array(r.p.length); for (let i = 0; i < p.length; i += 3) { const [x, y, z] = [r.p[i], r.p[i + 1], r.p[i + 2]]; if (was === 'kippen') { p[i] = x; p[i + 1] = -z; p[i + 2] = y } else { p[i] = -y; p[i + 1] = x; p[i + 2] = z } } return { ...r, p } }

export type Form = { netze: Netzform[]; mass: [number, number, number]; dreiecke: number }
/** Zentrieren, auf Millimeter runden und auf die gewuenschte Feinheit vereinfachen */
export async function machen(r: Rohform, einheit: Einheit, stufe: Stufe): Promise<Form> {
  const f = EINHEIT[einheit]; const lo = [1e30, 1e30, 1e30]; const hi = [-1e30, -1e30, -1e30]; for (let i = 0; i < r.p.length; i += 1) { const k = i % 3; const v = r.p[i] * f; if (v < lo[k]) lo[k] = v; if (v > hi[k]) hi[k] = v }
  const mass = [0, 1, 2].map((k) => Math.max(hi[k] - lo[k], 0.001)) as [number, number, number]; if (Math.max(...mass) > 60) throw new Error('Das Objekt wäre größer als 60 m. Bitte eine andere Einheit wählen.')
  const o = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]; const gross = Math.max(...mass)
  const pos: number[] = []; const fa: number[] = []; const idx: number[] = []; const da = new Map<string, number>()
  const punkt = (x: number, y: number, z: number, c: number) => { const k = `${x},${y},${z},${c}`; let i = da.get(k); if (i === undefined) { i = fa.length; da.set(k, i); pos.push(x, y, z); fa.push(c) } return i }
  for (let t = 0; t < r.farbe.length; t += 1) { const e: number[] = []; for (let j = 0; j < 3; j += 1) { const i = t * 9 + j * 3; e.push(punkt(Math.round((r.p[i] * f - o[0]) * 1000), Math.round((r.p[i + 1] * f - o[1]) * 1000), Math.round((r.p[i + 2] * f - o[2]) * 1000), r.farbe[t])) } if (e[0] !== e[1] && e[1] !== e[2] && e[0] !== e[2]) idx.push(...e) }
  if (!idx.length) throw new Error('Das Objekt ist in dieser Einheit kleiner als ein Millimeter.')
  let I: ArrayLike<number> = idx; let P: ArrayLike<number> = pos; let F: ArrayLike<number> = fa; const ziel = ZIEL[stufe]
  if (idx.length / 3 > ziel) {
    try { await MeshoptSimplifier.ready; const at = new Float32Array(fa.length * 3); fa.forEach((c, i) => r.farben[c].rgb.forEach((x, k) => { at[i * 3 + k] = x / 255 })); [I] = MeshoptSimplifier.simplifyWithAttributes(new Uint32Array(idx), new Float32Array(pos), 3, at, 3, [0.3, 0.3, 0.3], null, ziel * 3, 0.2, ['Prune']) } catch { /* ohne WebAssembly: gleich ueber das Raster */ }
    if (I.length / 3 > ziel * 1.3) ({ I, P, F } = raster(I, pos, fa, ziel, gross * 1000))
  }
  const netze: Netzform[] = []; let zahl = 0
  for (let c = 0; c < r.farben.length; c += 1) { const neu = new Map<number, number>(); const v: number[] = []; const l: number[] = []; for (let t = 0; t < I.length; t += 3) { if (F[I[t]] !== c) continue; for (let j = 0; j < 3; j += 1) { const i = I[t + j]; let n = neu.get(i); if (n === undefined) { n = neu.size; neu.set(i, n); v.push(P[i * 3], P[i * 3 + 1], P[i * 3 + 2]) } l.push(n) } } if (l.length) { zahl += l.length / 3; netze.push({ farbe: `#${r.farben[c].rgb.map((x) => x.toString(16).padStart(2, '0')).join('')}`, ...(r.farben[c].durch ? { durchsichtig: r.farben[c].durch } : {}), v, f: l }) } }
  return { netze, mass: mass.map((x) => Math.round(x * 1000) / 1000) as [number, number, number], dreiecke: zahl }
}
/** Punkte je Rasterzelle zusammenlegen, Zellgroesse so, dass das Ziel erreicht wird */
export function raster(idx: ArrayLike<number>, pos: number[], fa: number[], ziel: number, gross: number) {
  let lo = 1; let hi = gross / 4; let best: { I: number[]; P: number[]; F: number[] } | null = null
  for (let n = 0; n < 12; n += 1) {
    const s = Math.sqrt(lo * hi); const z = new Map<string, number>(); const P: number[] = []; const F: number[] = []; const m = new Int32Array(fa.length).fill(-1)
    for (let i = 0; i < idx.length; i += 1) { const q = idx[i]; if (m[q] >= 0) continue; const k = `${Math.floor(pos[q * 3] / s)},${Math.floor(pos[q * 3 + 1] / s)},${Math.floor(pos[q * 3 + 2] / s)},${fa[q]}`; let v = z.get(k); if (v === undefined) { v = F.length; z.set(k, v); P.push(pos[q * 3], pos[q * 3 + 1], pos[q * 3 + 2]); F.push(fa[q]) } m[q] = v }
    const I: number[] = []; const da = new Set<string>(); for (let i = 0; i < idx.length; i += 3) { const [a, b, c] = [m[idx[i]], m[idx[i + 1]], m[idx[i + 2]]]; if (a === b || b === c || a === c) continue; const k = [a, b, c].sort((x, y) => x - y).join(); if (da.has(k)) continue; da.add(k); I.push(a, b, c) }
    if (I.length / 3 <= ziel && I.length) { best = { I, P, F }; hi = s } else lo = s
  }
  return best ?? { I: Array.from(idx).slice(0, ziel * 3), P: pos, F: fa }
}
