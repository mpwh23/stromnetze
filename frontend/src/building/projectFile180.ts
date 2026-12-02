/** STROM180_PROJECT_FILE: Objekt (Projekt) als Datei exportieren und als neues Objekt importieren.
 *
 * Formatbeschreibung: docs/STROM_PROJEKTDATEI.md. Kurz: eine UTF-8-JSON-Datei mit
 * format "strom-projekt", version 1, den Server-Daten (Etage, Raeume, Oeffnungen, Wandobjekte)
 * und den Browser-Daten (localStorage-Eintraege, deren Schluessel eine ID des Objekts enthaelt:
 * Ebenen, Raum-Ebenen-Zuordnung, Treppen, Dachschraegen, Nullhoehe, Ansicht ...).
 * Beim Import entstehen neue IDs; jede alte ID wird in Schluesseln und Werten der Browser-Daten
 * durch die neue ersetzt. Bestehende Objekte werden nie veraendert.
 */
import type { CreateOpeningRequest, CreateRoomRequest, CreateWallObjectRequest, Floor, Opening, PointM, Room, UserObject, WallObject } from '../types'

export const PROJECT_FORMAT180 = 'strom-projekt'
export const PROJECT_VERSION180 = 1
export const PROJECT_MAX_BYTES180 = 25 * 1024 * 1024

export type ProjectRoom180 = { id: string; name: string; shapeType: 'rectangle' | 'polygon'; roomType: 'room' | 'stair'; wallThicknessM: number; vertices: PointM[] }
export type ProjectOpening180 = { id: string; roomId: string; name: string; openingType: 'door' | 'window'; x: number; y: number; widthM: number; angleDeg: number }
export type ProjectWallObject180 = { id: string; roomId: string; edgeIndex: number; objectType: 'door' | 'window' | 'socket'; x: number; y: number; w: number; h: number; groupId: string }
export type ProjectBrowserEntry180 = { key: string; json?: unknown; text?: string }
export type ProjectFile180 = {
  format: typeof PROJECT_FORMAT180
  version: number
  exportedAt: string
  app: { name: 'strom'; update: number }
  object: { id: string; name: string }
  floor: { id: string; name: string; levelIndex: number; elevationM: number; heightM: number }
  rooms: ProjectRoom180[]
  openings: ProjectOpening180[]
  wallObjects: ProjectWallObject180[]
  browserData: ProjectBrowserEntry180[]
}

type StorageList180 = Pick<Storage, 'getItem' | 'key' | 'length'>
type StorageWrite180 = Pick<Storage, 'setItem'>

const num = (value: number) => Number(value)

/** Alle localStorage-Eintraege der App, deren Schluessel eine der IDs enthaelt (sortiert). */
export function collectBrowserData180(storage: StorageList180, ids: string[]): ProjectBrowserEntry180[] {
  const wanted = ids.filter(Boolean)
  const keys: string[] = []
  for (let i = 0; i < storage.length; i++) {
    const key = storage.key(i)
    if (key && isAppKey180(key) && wanted.some((id) => key.includes(id))) keys.push(key)
  }
  return keys.sort().map((key) => {
    const raw = storage.getItem(key) ?? ''
    try { return { key, json: JSON.parse(raw) as unknown } } catch { return { key, text: raw } }
  })
}

export function isAppKey180(key: string) { return key.startsWith('strom.') || key.startsWith('strom-') }

export function buildProjectFile180(object: Pick<UserObject, 'id' | 'name'>, floor: Floor, rooms: Room[], openings: Opening[],
  wallObjects: WallObject[], storage: StorageList180, now = new Date()): ProjectFile180 {
  const ids = [floor.id, ...rooms.map((r) => r.id), ...openings.map((o) => o.id), ...wallObjects.map((w) => w.id)]
  return {
    format: PROJECT_FORMAT180,
    version: PROJECT_VERSION180,
    exportedAt: now.toISOString(),
    app: { name: 'strom', update: 180 },
    object: { id: object.id, name: object.name },
    floor: { id: floor.id, name: floor.name, levelIndex: floor.levelIndex, elevationM: num(floor.elevationM), heightM: num(floor.heightM) },
    rooms: rooms.map((r) => ({ id: r.id, name: r.name, shapeType: r.shapeType, roomType: r.roomType === 'stair' ? 'stair' : 'room',
      wallThicknessM: num(r.wallThicknessM), vertices: r.vertices.map((p) => ({ x: num(p.x), y: num(p.y) })) })),
    openings: openings.map((o) => ({ id: o.id, roomId: o.roomId || '', name: o.name || '', openingType: o.openingType,
      x: num(o.x), y: num(o.y), widthM: num(o.widthM), angleDeg: num(o.angleDeg) })),
    wallObjects: wallObjects.map((w) => ({ id: w.id, roomId: w.roomId, edgeIndex: w.edgeIndex, objectType: w.objectType,
      x: num(w.x), y: num(w.y), w: num(w.w), h: num(w.h), groupId: w.groupId || '' })),
    browserData: collectBrowserData180(storage, ids),
  }
}

export function projectFileName180(name: string, now = new Date()) {
  const base = (name || 'objekt').normalize('NFC').replace(/[^\p{L}\p{N}_-]+/gu, '_').replace(/^_+|_+$/g, '').slice(0, 60) || 'objekt'
  const p = (n: number) => String(n).padStart(2, '0')
  return `${base}_${now.getFullYear()}${p(now.getMonth() + 1)}${p(now.getDate())}-${p(now.getHours())}${p(now.getMinutes())}.strom.json`
}

// ----- Einlesen und Pruefen ----------------------------------------------------------------
class FileError180 extends Error {}
const fail = (message: string): never => { throw new FileError180('Projektdatei ungueltig: ' + message) }
const isObj = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v)
const finite = (v: unknown, what: string): number => (typeof v === 'number' && Number.isFinite(v) ? v : fail(`${what} ist keine Zahl`))
const text = (v: unknown, what: string, fallback?: string): string => {
  if (typeof v === 'string') return v
  if (v === undefined && fallback !== undefined) return fallback
  return fail(`${what} ist kein Text`)
}
const list = (v: unknown, what: string): unknown[] => (v === undefined ? [] : Array.isArray(v) ? v : fail(`${what} ist keine Liste`))

export function parseProjectFile180(source: string): ProjectFile180 {
  if (source.length > PROJECT_MAX_BYTES180) fail('Datei ist groesser als 25 MB')
  let data: unknown
  try { data = JSON.parse(source.replace(/^﻿/, '')) } catch { return fail('kein gueltiges JSON') }
  if (!isObj(data)) return fail('oberste Ebene ist kein JSON-Objekt')
  if (data.format !== PROJECT_FORMAT180) fail(`"format" muss "${PROJECT_FORMAT180}" sein`)
  const version = finite(data.version, 'version')
  if (!Number.isInteger(version) || version < 1) fail('version muss eine ganze Zahl ab 1 sein')
  if (version > PROJECT_VERSION180) fail(`Version ${version} ist neuer als diese App (kann Version ${PROJECT_VERSION180})`)
  const object = isObj(data.object) ? data.object : fail('"object" fehlt')
  const floor = isObj(data.floor) ? data.floor : fail('"floor" fehlt')
  const floorId = text(floor.id, 'floor.id')
  if (!floorId) fail('floor.id ist leer')
  const seen = new Set<string>([floorId])
  const uniqueId = (v: unknown, what: string) => {
    const id = text(v, what)
    if (!id) fail(`${what} ist leer`)
    if (seen.has(id)) fail(`ID ${id} kommt mehrfach vor`)
    seen.add(id)
    return id
  }
  const rooms = list(data.rooms, 'rooms').map((raw, i): ProjectRoom180 => {
    const r = isObj(raw) ? raw : fail(`rooms[${i}] ist kein Objekt`)
    const shapeType = r.shapeType === undefined ? 'polygon' : r.shapeType
    if (shapeType !== 'rectangle' && shapeType !== 'polygon') fail(`rooms[${i}].shapeType muss rectangle oder polygon sein`)
    const roomType = r.roomType === undefined ? 'room' : r.roomType
    if (roomType !== 'room' && roomType !== 'stair') fail(`rooms[${i}].roomType muss room oder stair sein`)
    const vertices = list(r.vertices, `rooms[${i}].vertices`).map((p, j) => {
      const point = isObj(p) ? p : fail(`rooms[${i}].vertices[${j}] ist kein Punkt`)
      return { x: finite(point.x, `rooms[${i}].vertices[${j}].x`), y: finite(point.y, `rooms[${i}].vertices[${j}].y`) }
    })
    if (vertices.length < 3) fail(`rooms[${i}] hat weniger als 3 Eckpunkte`)
    const wallThicknessM = r.wallThicknessM === undefined ? 0.115 : finite(r.wallThicknessM, `rooms[${i}].wallThicknessM`)
    return { id: uniqueId(r.id, `rooms[${i}].id`), name: text(r.name, `rooms[${i}].name`, '').trim() || `Raum ${i + 1}`,
      shapeType: shapeType as ProjectRoom180['shapeType'], roomType: roomType as ProjectRoom180['roomType'], wallThicknessM: wallThicknessM > 0 ? wallThicknessM : 0.115, vertices }
  })
  const roomIds = new Set(rooms.map((r) => r.id))
  const openings = list(data.openings, 'openings').map((raw, i): ProjectOpening180 => {
    const o = isObj(raw) ? raw : fail(`openings[${i}] ist kein Objekt`)
    if (o.openingType !== 'door' && o.openingType !== 'window') fail(`openings[${i}].openingType muss door oder window sein`)
    const roomId = text(o.roomId, `openings[${i}].roomId`, '')
    if (roomId && !roomIds.has(roomId)) fail(`openings[${i}].roomId verweist auf keinen Raum der Datei`)
    return { id: uniqueId(o.id, `openings[${i}].id`), roomId, name: text(o.name, `openings[${i}].name`, ''), openingType: o.openingType as 'door' | 'window',
      x: finite(o.x, `openings[${i}].x`), y: finite(o.y, `openings[${i}].y`), widthM: finite(o.widthM, `openings[${i}].widthM`),
      angleDeg: o.angleDeg === undefined ? 0 : finite(o.angleDeg, `openings[${i}].angleDeg`) }
  })
  const wallObjects = list(data.wallObjects, 'wallObjects').map((raw, i): ProjectWallObject180 => {
    const w = isObj(raw) ? raw : fail(`wallObjects[${i}] ist kein Objekt`)
    if (w.objectType !== 'door' && w.objectType !== 'window' && w.objectType !== 'socket') fail(`wallObjects[${i}].objectType muss door, window oder socket sein`)
    const roomId = text(w.roomId, `wallObjects[${i}].roomId`)
    if (!roomIds.has(roomId)) fail(`wallObjects[${i}].roomId verweist auf keinen Raum der Datei`)
    const edgeIndex = finite(w.edgeIndex, `wallObjects[${i}].edgeIndex`)
    if (!Number.isInteger(edgeIndex) || edgeIndex < 0) fail(`wallObjects[${i}].edgeIndex muss eine ganze Zahl ab 0 sein`)
    return { id: uniqueId(w.id, `wallObjects[${i}].id`), roomId, edgeIndex, objectType: w.objectType as ProjectWallObject180['objectType'],
      x: finite(w.x, `wallObjects[${i}].x`), y: finite(w.y, `wallObjects[${i}].y`), w: finite(w.w, `wallObjects[${i}].w`), h: finite(w.h, `wallObjects[${i}].h`),
      groupId: text(w.groupId, `wallObjects[${i}].groupId`, '') }
  })
  const keys = new Set<string>()
  const browserData = list(data.browserData, 'browserData').map((raw, i): ProjectBrowserEntry180 => {
    const e = isObj(raw) ? raw : fail(`browserData[${i}] ist kein Objekt`)
    const key = text(e.key, `browserData[${i}].key`)
    if (keys.has(key)) fail(`browserData-Schluessel ${key} kommt mehrfach vor`)
    keys.add(key)
    const hasJson = 'json' in e, hasText = 'text' in e
    if (hasJson === hasText) fail(`browserData[${i}] braucht genau eines von "json" oder "text"`)
    return hasJson ? { key, json: e.json } : { key, text: text(e.text, `browserData[${i}].text`) }
  })
  return {
    format: PROJECT_FORMAT180, version, exportedAt: text(data.exportedAt, 'exportedAt', ''),
    app: { name: 'strom', update: isObj(data.app) && typeof data.app.update === 'number' ? data.app.update : 0 },
    object: { id: text(object.id, 'object.id', ''), name: text(object.name, 'object.name', '').trim() || 'Importiertes Objekt' },
    floor: { id: floorId, name: text(floor.name, 'floor.name', 'EG'), levelIndex: typeof floor.levelIndex === 'number' ? floor.levelIndex : 0,
      elevationM: typeof floor.elevationM === 'number' ? floor.elevationM : 0, heightM: typeof floor.heightM === 'number' ? floor.heightM : 2.5 },
    rooms, openings, wallObjects, browserData,
  }
}

// ----- Import ------------------------------------------------------------------------------
export function uniqueImportName180(name: string, existing: string[]) {
  const taken = new Set(existing.map((n) => n.trim().toLowerCase()))
  if (!taken.has(name.trim().toLowerCase())) return name
  for (let n = 1; ; n++) {
    const candidate = n === 1 ? `${name} (Import)` : `${name} (Import ${n})`
    if (!taken.has(candidate.toLowerCase())) return candidate
  }
}

/** Ersetzt jede alte ID durch die neue (laengste zuerst, damit keine Teilersetzung entsteht). */
export function remapIds180(value: string, map: Map<string, string>) {
  let out = value
  for (const [from, to] of [...map.entries()].sort((a, b) => b[0].length - a[0].length)) if (from && from !== to) out = out.split(from).join(to)
  return out
}

export type ProjectApi180 = {
  createObject: (userId: string, name: string) => Promise<UserObject>
  getDefaultFloor: (objectId: string) => Promise<Floor>
  createRoom: (payload: CreateRoomRequest) => Promise<Room>
  createOpening: (payload: CreateOpeningRequest) => Promise<Opening>
  createWallObject: (payload: CreateWallObjectRequest) => Promise<WallObject>
  deleteObject: (objectId: string, userId: string) => Promise<unknown>
}
export type ImportResult180 = { objectId: string; name: string; rooms: number; openings: number; wallObjects: number; browserEntries: number; skipped: string[] }

export async function importProject180(file: ProjectFile180, userId: string, existingNames: string[], api: ProjectApi180,
  storage: StorageWrite180, onProgress?: (message: string) => void): Promise<ImportResult180> {
  const name = uniqueImportName180(file.object.name, existingNames)
  const created = await api.createObject(userId, name)
  try {
    const floor = await api.getDefaultFloor(created.id)
    const ids = new Map<string, string>([[file.floor.id, floor.id]])
    let done = 0
    for (const room of file.rooms) {
      const saved = await api.createRoom({ floorId: floor.id, name: room.name, shapeType: room.shapeType, roomType: room.roomType,
        wallThicknessM: room.wallThicknessM, vertices: room.vertices })
      ids.set(room.id, saved.id)
      if (++done % 10 === 0) onProgress?.(`${done} von ${file.rooms.length} Raeumen`)
    }
    for (const item of file.openings) {
      const saved = await api.createOpening({ floorId: floor.id, roomId: item.roomId ? ids.get(item.roomId) : undefined, name: item.name,
        openingType: item.openingType, x: item.x, y: item.y, widthM: item.widthM, angleDeg: item.angleDeg })
      ids.set(item.id, saved.id)
    }
    for (const item of file.wallObjects) {
      const saved = await api.createWallObject({ floorId: floor.id, roomId: ids.get(item.roomId) as string, edgeIndex: item.edgeIndex,
        objectType: item.objectType, x: item.x, y: item.y, w: item.w, h: item.h, groupId: item.groupId || undefined })
      ids.set(item.id, saved.id)
    }
    // Browser-Daten erst schreiben, wenn alle Server-Daten angelegt sind.
    const oldIds = [...ids.keys()]
    const skipped: string[] = []
    let written = 0
    for (const entry of file.browserData) {
      if (!isAppKey180(entry.key) || !oldIds.some((id) => entry.key.includes(id))) { skipped.push(entry.key); continue }
      const key = remapIds180(entry.key, ids)
      const raw = entry.text !== undefined ? entry.text : JSON.stringify(entry.json)
      storage.setItem(key, remapIds180(raw, ids))
      written++
    }
    // Wandhoehe erhalten: Ohne eigenen Eintrag gilt die Hoehe der Server-Etage. Weicht die neue Etage ab,
    // wird die Hoehe aus der Datei als Wandhoehe (und fuer Ebenen ohne eigene Hoehe) gesetzt.
    const fileHeight = file.floor.heightM
    if (Number.isFinite(fileHeight) && fileHeight > 0 && Math.abs(fileHeight - Number(floor.heightM)) > 1e-6) {
      const height = Math.round(Math.min(10, Math.max(0.1, fileHeight)) * 100) / 100
      if (!file.browserData.some((e) => e.key === `strom.wall.height.${file.floor.id}`)) storage.setItem(`strom.wall.height.${floor.id}`, JSON.stringify(height))
      const listEntry = file.browserData.find((e) => e.key === `strom.floorplan.layers.${file.floor.id}.list`)
      if (listEntry && Array.isArray(listEntry.json)) {
        const layers = listEntry.json.map((layer) => (layer && typeof layer === 'object' && !Array.isArray(layer) && typeof (layer as { heightM?: unknown }).heightM !== 'number'
          ? { ...(layer as object), heightM: height } : layer))
        storage.setItem(`strom.floorplan.layers.${floor.id}.list`, remapIds180(JSON.stringify(layers), ids))
      }
    }
    return { objectId: created.id, name, rooms: file.rooms.length, openings: file.openings.length, wallObjects: file.wallObjects.length, browserEntries: written, skipped }
  } catch (err) {
    // Halb importiertes Objekt wieder entfernen; vorhandene Objekte bleiben unberuehrt.
    try { await api.deleteObject(created.id, userId) } catch { /* Fehler unten melden */ }
    throw new Error(`Import abgebrochen, nichts uebernommen: ${err instanceof Error ? err.message : String(err)}`)
  }
}

export function downloadProjectFile180(file: ProjectFile180, now = new Date()) {
  const blob = new Blob([JSON.stringify(file, null, 2) + '\n'], { type: 'application/json' })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = projectFileName180(file.object.name, now)
  document.body.appendChild(link)
  link.click()
  link.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 1000)
  return link.download
}
