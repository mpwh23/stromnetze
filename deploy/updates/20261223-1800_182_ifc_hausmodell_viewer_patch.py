#!/usr/bin/env python3
"""Update 182: IFC-Modell in der App."""
import hashlib, os, pathlib, shutil
root = pathlib.Path(os.environ['STROM182_ROOT']); res = pathlib.Path(os.environ['STROM182_RESOURCES']); src = root / 'frontend/src'
files = {'App.tsx': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', 'types.ts': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0'}
for name, want in files.items():
    have = hashlib.sha256((src / name).read_bytes()).hexdigest()
    if have != want: raise RuntimeError(f'182: {name} entspricht nicht Stand 181 ({have})')
def once(text, old, new, what):
    if text.count(old) != 1: raise RuntimeError(f'182: Stelle nicht eindeutig ({what}): {text.count(old)}')
    return text.replace(old, new)

p = src / 'types.ts'; t = p.read_text(encoding='utf-8')
p.write_text(once(t, "export type ViewMode = 'floorplan' | 'wall' | 'board' | 'threeD'\n", "export type ViewMode = 'floorplan' | 'wall' | 'board' | 'threeD' | 'model' // STROM182_IFC\n", 'ViewMode'), encoding='utf-8')

p = src / 'App.tsx'; a = p.read_text(encoding='utf-8')
a = once(a, "        {sidebarMode === 'normal' && <section className=\"panel small\">\n          <h2>Etage</h2>", "        {sidebarMode === 'normal' && !ifcAnsicht182 && <section className=\"panel small\">\n          <h2>Etage</h2>", 'Etage')
a = once(a, "import type { AdminSettingsUpdate, AdminUserUpdate, AppSettings,", "import { hatModell, IFC_EREIGNIS, ifcAbmelden, ifcAnmelden, gemerkt as ifcGemerkt, merken as ifcMerken } from './features/ifc/api' // STROM182_IFC\nimport type { IfcAnsicht } from './features/ifc/IfcBereich'\nimport type { AdminSettingsUpdate, AdminUserUpdate, AppSettings,", 'import')
a = once(a, "const viewModes: { id: ViewMode; label: string }[] = [\n", """// STROM182_IFC: Ansichten aus dem IFC-Modell, erst beim ersten Oeffnen geladen
const IfcBereich182 = lazy(() => import('./features/ifc/IfcBereich'))
const IFC_ANSICHT182: Record<ViewMode, IfcAnsicht> = { floorplan: 'grundriss', wall: 'wand', board: 'verteiler', threeD: '3d', model: 'daten' }
const IFC_MODUS182: Record<IfcAnsicht, ViewMode> = { grundriss: 'floorplan', wand: 'wall', verteiler: 'board', '3d': 'threeD', daten: 'model' }

const viewModes: { id: ViewMode; label: string }[] = [
""", 'viewModes')
a = once(a, "  { id: 'threeD', label: '3D Haus' },\n]", "  { id: 'threeD', label: '3D Haus' },\n  { id: 'model', label: 'IFC-Modell' },\n]", 'viewModes Ende')
a = once(a, "    const authenticated = await loginUser(user.id, password)\n    await activateUser(authenticated)\n", "    const authenticated = await loginUser(user.id, password)\n    if (password) void ifcAnmelden(authenticated.id, password).catch(() => undefined) // STROM182_IFC: Modelldienst gleich mit anmelden\n    await activateUser(authenticated)\n", 'beginUser')
a = once(a, "  function switchUser() {\n", "  function switchUser() {\n    void ifcAbmelden() // STROM182_IFC\n", 'switchUser')
a = once(a, "  const hasWallDetailAccess = Boolean(selectedObject && floor && blueprintRoomCount > 0)\n", """  // STROM182_IFC: Hat das Objekt ein IFC, kommen alle Ansichten daraus. Die bisherige Zeichnung bleibt erreichbar.
  const [ifcDa182, setIfcDa182] = useState<{ id: string; da: boolean } | null>(null)
  const [klassisch182, setKlassisch182] = useState(false)
  const ifcAktiv182 = Boolean(selectedObject && ifcDa182?.id === selectedObject.id && ifcDa182.da && !klassisch182)
  const ifcAnsicht182 = Boolean(selectedObject && (ifcAktiv182 || viewMode === 'model'))
  useEffect(() => {
    const id = selectedObject?.id
    if (!id) return
    setKlassisch182(ifcGemerkt(`klassisch-${id}`) === '1')
    let da = true
    const pruefen = () => { void hatModell(id).then((ok) => { if (da) { if (ok !== null) ifcMerken(`da-${id}`, ok ? '1' : '0'); setIfcDa182({ id, da: ok ?? ifcGemerkt(`da-${id}`) === '1' }) } }) }
    pruefen()
    window.addEventListener(IFC_EREIGNIS, pruefen)
    return () => { da = false; window.removeEventListener(IFC_EREIGNIS, pruefen) }
  }, [selectedObject?.id, viewMode === 'model'])
  function setzeKlassisch182(an: boolean) {
    if (!selectedObject) return
    ifcMerken(`klassisch-${selectedObject.id}`, an ? '1' : '0')
    setKlassisch182(an)
    if (viewMode === 'model' || (an && viewMode === 'board')) setViewMode('floorplan')
  }
  const hasWallDetailAccess = Boolean(selectedObject && (ifcAktiv182 || (floor && blueprintRoomCount > 0)))
""", 'Zustand')
a = once(a, "    if (viewMode === 'wall' && selectedObject && floor && blueprintRoomCount === 0) {\n      setViewMode('floorplan')\n    }\n  }, [viewMode, selectedObject, floor, blueprintRoomCount])", "    if (viewMode === 'wall' && selectedObject && floor && blueprintRoomCount === 0 && !ifcAktiv182) {\n      setViewMode('floorplan')\n    }\n  }, [viewMode, selectedObject, floor, blueprintRoomCount, ifcAktiv182])", 'wall-Effekt')
a = once(a, "    if (!canUseViewMode(mode)) return\n    // STROM165_WALL_ZOOM_RESTORE", "    if (!canUseViewMode(mode)) return\n    if (ifcAktiv182 || mode === 'model' || viewMode === 'model') { setEnterPreview150(null); setViewMode(mode); return } // STROM182_IFC: ohne Kameraflug\n    // STROM165_WALL_ZOOM_RESTORE", 'Wechsel')
a = once(a, "          {selectedObject && (viewMode === 'floorplan' || ((enterPreview150", """          {/* STROM182_IFC */}
          {selectedObject && !ifcAnsicht182 && ifcDa182?.id === selectedObject.id && ifcDa182.da && (
            <div className="hint-box ifc-hinweis-klassisch182">Du siehst die bisherige Zeichnung. Sie wird nicht mit dem Hausmodell abgeglichen. <button type="button" onClick={() => setzeKlassisch182(false)}>Zum Hausmodell</button></div>
          )}
          {selectedObject && ifcAnsicht182 && (
            <Suspense fallback={<div className="hint-box standalone">Hausmodell wird geladen…</div>}>
              <IfcBereich182
                objektId={selectedObject.id}
                objektName={selectedObject.name}
                nutzer={selectedUser}
                ansicht={IFC_ANSICHT182[viewMode]}
                onAnsicht={(ansicht) => { if (!ifcAktiv182) setzeKlassisch182(false); setViewMode(IFC_MODUS182[ansicht]) }}
                onDa={() => { ifcMerken(`da-${selectedObject.id}`, '1'); if (!ifcDa182?.da) setIfcDa182({ id: selectedObject.id, da: true }) }}
                klassisch={() => setzeKlassisch182(true)}
              />
            </Suspense>
          )}
          {selectedObject && !ifcAnsicht182 && (viewMode === 'floorplan' || ((enterPreview150""", 'Bereich')
a = once(a, "          {selectedObject && viewMode === 'floorplan' && !floor &&", "          {selectedObject && !ifcAnsicht182 && viewMode === 'floorplan' && !floor &&", 'floor-Hinweis')
a = once(a, "          {enterPreview150 === 'loading' && (viewMode", "          {!ifcAnsicht182 && enterPreview150 === 'loading' && (viewMode", 'loader')
a = once(a, "          {selectedObject && viewMode === 'wall' && floor && hasWallDetailAccess && (", "          {selectedObject && !ifcAnsicht182 && viewMode === 'wall' && floor && hasWallDetailAccess && (", 'wall')
a = once(a, "          {selectedObject && viewMode === 'wall' && floor && !hasWallDetailAccess && (", "          {selectedObject && !ifcAnsicht182 && viewMode === 'wall' && floor && !hasWallDetailAccess && (", 'wall-Hinweis')
a = once(a, "          {selectedObject && viewMode === 'board' && <BoardMock />}", "          {selectedObject && !ifcAnsicht182 && viewMode === 'board' && <BoardMock />}", 'board')
a = once(a, "          {selectedObject && viewMode === 'threeD' && floor && (", "          {selectedObject && !ifcAnsicht182 && viewMode === 'threeD' && floor && (", '3d')
a = once(a, "          {selectedObject && viewMode === 'threeD' && !floor &&", "          {selectedObject && !ifcAnsicht182 && viewMode === 'threeD' && !floor &&", '3d-Hinweis')
a = once(a, "  return <div className=\"placeholder3d\"><p>Verteileransicht: folgt nach dem Blueprint.</p></div>", "  return <div className=\"placeholder3d\"><p>Verteiler und Stromkreise gehören zum Hausmodell. Bitte unter „IFC-Modell“ eine IFC-Datei hochladen.</p></div>", 'BoardMock')
a = once(a, "  if (mode === 'board') return <StromIcon name=\"lightning\" title=\"Verteiler\" />\n", "  if (mode === 'board') return <StromIcon name=\"lightning\" title=\"Verteiler\" />\n  if (mode === 'model') return <StromIcon name=\"layers-all\" title=\"IFC-Modell\" />\n", 'Icon')
a = once(a, "              {viewModes.map((mode) => <option key={mode.id} value={mode.id}>{mode.label}</option>)}\n            </select>\n          </div>\n        </section>", "              {viewModes.filter((mode) => mode.id !== 'model').map((mode) => <option key={mode.id} value={mode.id}>{mode.label}</option>)}\n            </select>\n          </div>\n        </section>", 'Debug-Auswahl')
p.write_text(a, encoding='utf-8')
ziel = src / 'features/ifc'
if ziel.exists(): shutil.rmtree(ziel)
shutil.copytree(res / 'ifc', ziel)
dz = root / 'ifc_dienst'
if dz.exists(): shutil.rmtree(dz)
shutil.copytree(res / 'dienst', dz)
print('182: Quelltext angepasst')
