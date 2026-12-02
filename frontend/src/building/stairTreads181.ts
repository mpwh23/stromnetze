/** STROM181_STAIR_TREADS: exakte Stufenform (Trittflaechen als Polygone), z. B. aus einem Grundriss-Import.
 *
 * Speicher: localStorage `strom-stair-treads181:<Treppenraum-ID des Eigentuemers>` (JSON):
 *   { risers: Anzahl Steigungen, riseM: Steigungshoehe in m,
 *     treads: [{ step: 1..risers-1, points: [{x,y}, ...] }],   Trittflaeche k liegt auf Hoehe k * Steigung
 *     walkline: [{x, y, s}, ...] }                              Lauflinie; s = Hoehe in Steigungen (0 = Antritt)
 * Koordinaten wie im Blueprint (Meter). Sind Stufen vorhanden, gehen sie den Rechteck-Elementen des
 * Treppeneditors vor (Blueprint, Wanddetail, 3D). Sichtbar im Blueprint: bis 1 m ueber bzw. unter dem
 * Fussboden der betrachteten Ebene (wie im Grundriss), der Rest nur angedeutet.
 */
import type { PointM } from '../types'

export type StairTread181 = { step: number; points: PointM[] }
export type StairWalkPoint181 = PointM & { s: number }
export type StairTreads181 = { risers: number; riseM: number; treads: StairTread181[]; walkline: StairWalkPoint181[] }
type Reader181 = Pick<Storage, 'getItem'>

export const stairTreadsKey181 = (roomId: string) => `strom-stair-treads181:${roomId}`
export const STAIR_VISIBLE_M181 = 1.0
const finite = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v)
const point = (v: unknown): PointM | null => {
  if (!v || typeof v !== 'object') return null
  const p = v as Record<string, unknown>
  return finite(p.x) && finite(p.y) ? { x: p.x, y: p.y } : null
}

export function parseStairTreads181(raw: unknown): StairTreads181 | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null
  const r = raw as Record<string, unknown>
  if (!finite(r.risers) || r.risers < 2 || r.risers > 64 || !finite(r.riseM) || r.riseM <= 0.05 || r.riseM > 0.4) return null
  if (!Array.isArray(r.treads) || !r.treads.length) return null
  const treads: StairTread181[] = []
  for (const t of r.treads) {
    if (!t || typeof t !== 'object') return null
    const e = t as Record<string, unknown>
    if (!finite(e.step) || e.step < 1 || e.step >= (r.risers as number) || !Array.isArray(e.points)) return null
    const points = e.points.map(point)
    if (points.length < 3 || points.some((p) => !p)) return null
    treads.push({ step: Math.round(e.step), points: points as PointM[] })
  }
  const walkline: StairWalkPoint181[] = []
  if (Array.isArray(r.walkline)) {
    for (const w of r.walkline) {
      const p = point(w), s = (w as Record<string, unknown> | null)?.s
      if (p && finite(s)) walkline.push({ ...p, s })
    }
  }
  return { risers: Math.round(r.risers as number), riseM: r.riseM as number, treads: treads.sort((a, b) => a.step - b.step), walkline }
}

export function readStairTreads181(roomId: string, storage: Reader181): StairTreads181 | null {
  try {
    const raw = storage.getItem(stairTreadsKey181(roomId))
    return raw ? parseStairTreads181(JSON.parse(raw)) : null
  } catch { return null }
}

/** Hoehe ueber (unterer Betrachter) bzw. unter (oberer Betrachter) dem eigenen Fussboden. */
export function relativeHeight181(data: StairTreads181, s: number, viewerUpper: boolean) {
  const z = s * data.riseM
  return viewerUpper ? data.risers * data.riseM - z : z
}
export function treadVisible181(data: StairTreads181, step: number, viewerUpper: boolean) {
  return relativeHeight181(data, step, viewerUpper) <= STAIR_VISIBLE_M181 + 1e-6
}

/** Sichtbarer Teil der Lauflinie; der Pfeil zeigt immer in Laufrichtung (aufwaerts) an ihrem Ende. */
export function visibleWalkline181(data: StairTreads181, viewerUpper: boolean): PointM[] {
  const line = data.walkline
  if (line.length < 2) return []
  const limit = viewerUpper ? data.risers - STAIR_VISIBLE_M181 / data.riseM : STAIR_VISIBLE_M181 / data.riseM
  const keep = (s: number) => viewerUpper ? s >= limit : s <= limit
  const out: PointM[] = []
  for (let i = 0; i < line.length; i++) {
    const a = line[i]
    if (keep(a.s)) out.push({ x: a.x, y: a.y })
    const b = line[i + 1]
    if (b && keep(a.s) !== keep(b.s)) {
      const t = (limit - a.s) / (b.s - a.s)
      out.push({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t })
    }
  }
  return out
}

/** 3D: Stufenkoerper je Trittflaeche; Hoehe aus der Ebenen-Steigung (flightHeightM / risers). */
export function treadSurfaces181(roomId: string, data: StairTreads181, flightHeightM: number) {
  const rise = flightHeightM > 0 ? flightHeightM / data.risers : data.riseM
  return data.treads.map((t) => ({
    key: `${roomId}:tread181:${t.step}`, roomId, kind: 'step' as const,
    elevationM: Math.round(t.step * rise * 1000) / 1000, points: t.points.map((p) => ({ ...p })),
  }))
}
