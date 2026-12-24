// STROM184_ALTBESTAND: Bisherige Zeichnung (Datenbank und Browser) einsammeln, damit der Dienst daraus ein IFC macht.
import { getDefaultFloor, getOpenings, getRooms, getWallObjects } from '../../api'
import { buildProjectFile180 } from '../../building/projectFile180'
import { buildStair3DSurfaces } from '../../building/stair3d'
import { stairRise149 } from '../../building/levelGeometry149'
import type { UserObject } from '../../types'

/** Anzahl der bisher gezeichneten Raeume; 0 = nichts zu uebernehmen */
export async function altRaeume(objekt: UserObject): Promise<number> { try { const f = await getDefaultFloor(objekt.id); return (await getRooms(f.id)).length } catch { return 0 } }
export async function altesProjekt(objekt: UserObject): Promise<unknown> {
  const f = await getDefaultFloor(objekt.id); const [rooms, openings, wall] = await Promise.all([getRooms(f.id), getOpenings(f.id), getWallObjects(f.id)]); const projekt = buildProjectFile180(objekt, f, rooms, openings, wall, window.localStorage)
  const lies = (k: string): unknown => { try { return JSON.parse(window.localStorage.getItem(`strom.floorplan.layers.${f.id}.${k}`) ?? 'null') } catch { return null } }
  const ebenen = (Array.isArray(lies('list')) ? lies('list') : []) as { id: string; heightM?: number; slabThicknessM?: number }[]; const zu = (lies('roomAssignments') ?? {}) as Record<string, string>; const mitHoehe = ebenen.map((e) => ({ ...e, heightM: e.heightM ?? f.heightM })); const treppen: { roomId: string; hoehe: number; stufen: { z: number; points: { x: number; y: number }[] }[] }[] = []
  for (const r of rooms.filter((x) => x.roomType === 'stair')) {
    const ebene = mitHoehe.find((e) => e.id === zu[r.id]) ?? mitHoehe[0]; const hoehe = (ebene ? stairRise149(mitHoehe, ebene.id) : 0) || f.heightM
    try { const s = buildStair3DSurfaces([r], hoehe, window.localStorage).filter((q) => q.elevationM > 0.01 && q.points.length > 2); if (s.length) treppen.push({ roomId: r.id, hoehe, stufen: s.map((q) => ({ z: q.elevationM, points: q.points.map((p) => ({ x: p.x, y: p.y })) })) }) } catch { /* Treppe ohne brauchbare Stufen */ }
  }
  return { ...projekt, treppen }
}
