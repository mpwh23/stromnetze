#!/usr/bin/env python3
"""Update 181: exakte Stufenform (Trittflaechen-Polygone) fuer Treppen."""
import hashlib, os, pathlib, shutil
root = pathlib.Path(os.environ['STROM181_ROOT']); res = pathlib.Path(os.environ['STROM181_RESOURCES'])
src = root / 'frontend/src'
files = {'App.tsx': '7dae2941aebf87f2b617cd996f31f8bf8274711f3704cb771353bcbd6e205d2a', 'styles.css': '2fc3206ca6172176a5582ff6d2e6454595b1093708d6a0b15d9296beaaa81082', 'building/stair3d.ts': 'dc51d6c45167e18dcc598c2b7809fc6911a5c77091ae35ff4e4490984e391f92', 'building/stairVisibility143.ts': '9cba95732382d5bab5a51b0a4eef638f390b69e4358de87c05abf9be4b67030b'}
for name, want in files.items():
    have = hashlib.sha256((src / name).read_bytes()).hexdigest()
    if have != want:
        raise RuntimeError(f'181: {name} entspricht nicht Stand 180 ({have})')
def once(text, old, new, what):
    if text.count(old) != 1:
        raise RuntimeError(f'181: Stelle nicht eindeutig ({what}): {text.count(old)}')
    return text.replace(old, new)

# --- 3D -------------------------------------------------------------------------------------
p = src / 'building/stair3d.ts'; t = p.read_text(encoding='utf-8')
t = once(t, "import type { KeyValueReader } from './blueprintLevels'\n",
 "import type { KeyValueReader } from './blueprintLevels'\nimport { readStairTreads181, treadSurfaces181 } from './stairTreads181' // STROM181_STAIR_TREADS\n", 's3d import')
t = once(t, "  for (const room of rooms) {\n    const elements = loadStairElements(room.id, storage)\n",
 "  for (const room of rooms) {\n    // STROM181_STAIR_TREADS: exakte Trittflaechen gehen den Rechteck-Elementen vor.\n"
 "    const treads181 = readStairTreads181(room.id, storage)\n"
 "    if (treads181) { surfaces.push(...treadSurfaces181(room.id, treads181, safeHeight)); continue }\n"
 "    const elements = loadStairElements(room.id, storage)\n", 's3d loop')
p.write_text(t, encoding='utf-8')
p = src / 'building/stairVisibility143.ts'; t = p.read_text(encoding='utf-8')
t = once(t, "import { stairRise149, cleanSlab149 } from './levelGeometry149'\n",
 "import { stairRise149, cleanSlab149 } from './levelGeometry149'\nimport { readStairTreads181 } from './stairTreads181' // STROM181_STAIR_TREADS\n", 'vis import')
t = once(t, "    if (!Array.isArray(layout) || !layout.some(",
 "    if (!readStairTreads181(room.id, storage) && (!Array.isArray(layout) || !layout.some(", 'vis cond')
t = once(t, "(item as Record<string, unknown>).kind as string))) continue\n",
 "(item as Record<string, unknown>).kind as string)))) continue\n", 'vis cond end')
p.write_text(t, encoding='utf-8')

# --- App ------------------------------------------------------------------------------------
p = src / 'App.tsx'; app = p.read_text(encoding='utf-8')
app = once(app, "import { baseStairName171, readStairFlights171,",
 "import { readStairTreads181, stairTreadsKey181, treadVisible181, visibleWalkline181, type StairTreads181 } from './building/stairTreads181' // STROM181_STAIR_TREADS\nimport { baseStairName171, readStairFlights171,", 'app import')
# RoomShape: Prop + Overlay
app = once(app, "  ghost = false,\n  floorHeightM = 2.7,\n}: {\n",
 "  ghost = false,\n  floorHeightM = 2.7,\n  stairViewUpper181 = false,\n}: {\n", 'roomshape prop')
app = once(app, "  ghost?: boolean\n  floorHeightM?: number\n}) {\n",
 "  ghost?: boolean\n  floorHeightM?: number\n  stairViewUpper181?: boolean\n}) {\n", 'roomshape type')
app = once(app, "  const stairLayoutElements = stairRoom ? readStairLayoutElements(room.id) : []\n",
 "  const stairLayoutElements = stairRoom ? readStairLayoutElements(room.id) : []\n"
 "  const stairTreads181 = stairRoom ? readStairTreads181(stairLayoutOwner171(room.id), window.localStorage) : null\n", 'roomshape treads')
app = once(app, "      {stairRoom && bounds && stairLayoutElements.length > 0 && <StairBlueprintHeightOverlay135 room={room} elements={stairLayoutElements} roomHeightM={floorHeightM} />}\n",
 "      {stairRoom && bounds && stairTreads181 && <StairTreadsOverlay181 data={stairTreads181} viewerUpper={stairViewUpper181} />}\n"
 "      {stairRoom && bounds && !stairTreads181 && stairLayoutElements.length > 0 && <StairBlueprintHeightOverlay135 room={room} elements={stairLayoutElements} roomHeightM={floorHeightM} />}\n", 'roomshape overlay')
app = once(app, "                    floorHeightM={floor.heightM}\n                  />\n",
 "                    floorHeightM={floor.heightM}\n                    stairViewUpper181={stairDirections147[room.id] === 'down'}\n                  />\n", 'roomshape usage')
# Treppendurchgang: Stufen der Nachbarebene von oben bzw. unten
app = once(app, "                  Treppenöffnung ↕ · {room.name}\n                </text>\n              </g>\n            ))}\n",
 "                  Treppenöffnung ↕ · {room.name}\n                </text>\n              </g>\n            ))}\n"
 "            {/* STROM181_STAIR_TREADS: exakte Stufen des Treppendurchgangs (wie im Grundriss sichtbar) */}\n"
 "            {stairPortals148.map(({ room }) => {\n"
 "              const treads181 = readStairTreads181(stairLayoutOwner171(room.id), window.localStorage)\n"
 "              return treads181 ? <StairTreadsOverlay181 key={`stair-treads181-${room.id}`} data={treads181} viewerUpper={stairDirections147[room.id] !== 'down'} showHidden={false} /> : null\n"
 "            })}\n", 'portal')
# Overlay-Komponente + Editor-Hinweis
app = once(app, "function StairBlueprintHeightOverlay135({",
 """// STROM181_STAIR_TREADS: exakte Trittflaechen; sichtbar bis 1 m ueber/unter dem eigenen Fussboden
// (wie im Grundriss), der Rest im eigenen Treppenraum gestrichelt angedeutet (im Durchgang ausgeblendet). Lauflinie mit Antritt und Pfeil in Laufrichtung.
function StairTreadsOverlay181({ data, viewerUpper, showHidden = true }: { data: StairTreads181; viewerUpper: boolean; showHidden?: boolean }) {
  const pts = (points: PointM[]) => points.map((p) => `${mToX(p.x)},${mToY(p.y)}`).join(' ')
  const walk = visibleWalkline181(data, viewerUpper)
  let arrow = ''
  if (walk.length >= 2) {
    const a = walk[walk.length - 2], b = walk[walk.length - 1]
    const dx = mToX(b.x) - mToX(a.x), dy = mToY(b.y) - mToY(a.y), len = Math.hypot(dx, dy) || 1
    const ux = dx / len, uy = dy / len, size = 9, bx = mToX(b.x), by = mToY(b.y)
    arrow = `M ${bx - ux * size - uy * size * 0.5} ${by - uy * size + ux * size * 0.5} L ${bx} ${by} L ${bx - ux * size + uy * size * 0.5} ${by - uy * size - ux * size * 0.5}`
  }
  const start = !viewerUpper && data.walkline.length ? data.walkline[0] : null
  return (
    <g className="stair-treads181" aria-label="Treppenstufen">
      {data.treads.map((t) => {
        const visible = treadVisible181(data, t.step, viewerUpper)
        if (!visible && !showHidden) return null
        return <polygon key={t.step} points={pts(t.points)} data-step181={t.step} className={`stair-tread181 ${visible ? 'visible' : 'hidden'}`} />
      })}
      {walk.length >= 2 && <polyline className="stair-walkline181" points={pts(walk)} />}
      {arrow && <path className="stair-walkline181 arrow" d={arrow} />}
      {start && <circle className="stair-walkline181 start" cx={mToX(start.x)} cy={mToY(start.y)} r={4} />}
    </g>
  )
}

// STROM181_STAIR_TREADS: im Treppeneditor sichtbar machen, dass exakte Stufen gelten.
function StairTreadsNotice181({ roomId }: { roomId: string }) {
  const owner = stairLayoutOwner171(roomId)
  const [data, setData] = useState(() => readStairTreads181(owner, window.localStorage))
  const [confirming, setConfirming] = useState(false)
  if (!data) return null
  return (
    <div className="stair-treads-notice181" onMouseDown={(event) => event.stopPropagation()}>
      <span>Exakte Stufen aus dem Grundriss: {data.treads.length} Trittstufen, {data.risers} Steigungen à {String(Math.round(data.riseM * 10000) / 10).replace('.', ',')} mm. Sie gelten statt der Elemente unten.</span>
      <button type="button" className={confirming ? 'danger' : ''} onClick={() => {
        if (!confirming) { setConfirming(true); return }
        try { window.localStorage.removeItem(stairTreadsKey181(owner)) } catch { /* Speicher nicht verfuegbar */ }
        window.dispatchEvent(new Event('strom:blueprint-levels-changed'))
        setData(null)
      }}>{confirming ? 'Wirklich entfernen?' : 'Exakte Stufen entfernen'}</button>
    </div>
  )
}

function StairBlueprintHeightOverlay135({""", 'overlay component')
app = once(app, "        <button type=\"button\" className=\"stair-editor-ok\" onMouseDown={(event) => event.stopPropagation()} onClick={onConfirm}>OK</button>\n      </header>\n",
 "        <button type=\"button\" className=\"stair-editor-ok\" onMouseDown={(event) => event.stopPropagation()} onClick={onConfirm}>OK</button>\n      </header>\n      <StairTreadsNotice181 roomId={room.id} />\n", 'editor notice')
# Wanddetail
app = once(app, "    .forEach((modelRoom) => {\n      const elements = readStairLayoutElements(modelRoom.room.id)\n      stairOrderedElementsForWallDetail(",
 "    .forEach((modelRoom) => {\n"
 "      // STROM181_STAIR_TREADS: exakte Trittflaechen statt Rechteck-Elemente\n"
 "      const treads181 = readStairTreads181(modelRoom.room.id, window.localStorage)\n"
 "      if (treads181) {\n"
 "        treads181.treads.forEach((tread) => {\n"
 "          const z = Math.min(model.heightM, tread.step * treads181.riseM)\n"
 "          const points = tread.points.map((point) => projectVec3ToSvg({ x: point.x, y: point.y, z }, basis))\n"
 "          const avgDepth = round3(points.reduce((sum, point) => sum + point.depth, 0) / Math.max(1, points.length))\n"
 "          projected.push({ roomId: modelRoom.room.id, key: `${modelRoom.room.id}-tread181-${tread.step}`, role: 'tread', points, avgDepth })\n"
 "        })\n"
 "        return\n"
 "      }\n"
 "      const elements = readStairLayoutElements(modelRoom.room.id)\n      stairOrderedElementsForWallDetail(", 'wall detail')
p.write_text(app, encoding='utf-8')

p = src / 'styles.css'; css = p.read_text(encoding='utf-8')
p.write_text(css.rstrip('\n') + '\n' + """
/* STROM181_STAIR_TREADS: exakte Stufen im Blueprint */
.stair-treads181 { pointer-events: none; }
.stair-treads181 .stair-tread181.visible { fill: rgba(255, 255, 255, 0.72); stroke: #1e293b; stroke-width: 0.9px; stroke-dasharray: none; vector-effect: non-scaling-stroke; }
.stair-treads181 .stair-tread181.hidden { fill: none; stroke: #94a3b8; stroke-width: 0.75px; stroke-dasharray: 4 3; opacity: 0.6; vector-effect: non-scaling-stroke; }
.stair-treads181 .stair-walkline181 { fill: none; stroke: #0f172a; stroke-width: 1.5px; vector-effect: non-scaling-stroke; }
.stair-treads181 .stair-walkline181.start { fill: #ffffff; }
.stair-treads-notice181 { display: flex; gap: 0.6rem; align-items: center; justify-content: space-between; margin: 0.35rem 0.75rem; padding: 0.45rem 0.6rem;
  border: 1px solid #f59e0b; border-radius: 8px; background: #fffbeb; color: #78350f; font-size: 0.8rem; }
.stair-treads-notice181 { flex-wrap: wrap; }
.stair-treads-notice181 span { flex: 1 1 16rem; }
.stair-treads-notice181 button { flex: none; width: auto; min-width: 0; height: auto; margin: 0; padding: 0.3rem 0.65rem; border: 1px solid #d97706; border-radius: 6px;
  background: #ffffff; color: #92400e; font: 600 0.78rem/1.2 system-ui, sans-serif; white-space: nowrap; box-shadow: none; }
.stair-treads-notice181 button.danger { border-color: #dc2626; background: #fee2e2; color: #991b1b; }
""", encoding='utf-8')

shutil.copyfile(res / 'stairTreads181.ts', src / 'building/stairTreads181.ts')
doc = root / 'docs/STROM_PROJEKTDATEI.md'
if doc.exists():
    d = doc.read_text(encoding='utf-8')
    d = once(d, "| `strom-stair-edge-assignments:<Raum>` | Kantenzuordnung eines Treppenraums |\n",
     "| `strom-stair-edge-assignments:<Raum>` | Kantenzuordnung eines Treppenraums |\n"
     "| `strom-stair-treads181:<Raum>` | exakte Stufen (ab 181): `{ risers, riseM, treads: [{ step, points }], walkline: [{ x, y, s }] }`; Trittfläche `step` liegt auf `step × riseM`, `s` = Höhe der Lauflinie in Steigungen. Geht den Rechteck-Elementen vor |\n", 'doc')
    doc.write_text(d, encoding='utf-8')
print('181: Quelltext gepatcht')
