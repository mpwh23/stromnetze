#!/usr/bin/env python3
"""Update 180: Objekt (Projekt) als Datei exportieren und als neues Objekt importieren."""
import hashlib, os, pathlib, shutil

root = pathlib.Path(os.environ['STROM180_ROOT'])
res = pathlib.Path(os.environ['STROM180_RESOURCES'])
src = root / 'frontend/src'
app_path, css_path = src / 'App.tsx', src / 'styles.css'
for path, want in [(app_path, '77afba3fbe901b950fc9423b1adaf2d9a4b53ab351ad346691345064545a7096'), (css_path, '3e2c381820a3e8d547870fe471986e8c8fe12f20bf6d090a384718d354dbd042')]:
    have = hashlib.sha256(path.read_bytes()).hexdigest()
    if have != want:
        raise RuntimeError(f'180: {path.name} entspricht nicht Stand 178 ({have})')
app = app_path.read_text(encoding='utf-8')
if 'STROM180_' in app:
    raise RuntimeError('180: bereits installiert')

def once(text, old, new):
    if text.count(old) != 1:
        raise RuntimeError(f'180: Stelle nicht eindeutig: {old[:70]!r} ({text.count(old)})')
    return text.replace(old, new)

app = once(app, "import { cleanSlab149 } from './building/levelGeometry149'\n",
    "import { cleanSlab149 } from './building/levelGeometry149'\n"
    "import { buildProjectFile180, downloadProjectFile180, importProject180, parseProjectFile180 } from './building/projectFile180' // STROM180_PROJECT_FILE\n")
app = once(app, "  createObject,\n  createRoom,\n", "  createObject,\n  createOpening,\n  createRoom,\n")

app = once(app, "  async function deleteSelectedObject() {\n",
"""  // STROM180_PROJECT_FILE: Export des gewaehlten Objekts, Import immer als neues Objekt.
  async function exportSelectedObject180() {
    if (!selectedObject) return ''
    await new Promise((resolve) => window.setTimeout(resolve, 400)) // laufende Speicherungen (260 ms) abwarten
    const exportFloor = await getDefaultFloor(selectedObject.id)
    const [exportRooms, exportOpenings, exportWallObjects] = await Promise.all([
      getRooms(exportFloor.id), getOpenings(exportFloor.id), getWallObjects(exportFloor.id)])
    const file = buildProjectFile180(selectedObject, exportFloor, exportRooms, exportOpenings, exportWallObjects, window.localStorage)
    const name = downloadProjectFile180(file)
    return `Exportiert: ${name} (${file.rooms.length} Raeume, ${file.wallObjects.length} Wandobjekte)`
  }

  async function importObjectFile180(source: File) {
    if (!selectedUser) return ''
    const file = parseProjectFile180(await source.text())
    const ownNames = objects.filter((item) => item.userId === selectedUser.id).map((item) => item.name)
    const result = await importProject180(file, selectedUser.id, ownNames,
      { createObject, getDefaultFloor, createRoom, createOpening, createWallObject, deleteObject }, window.localStorage)
    const nextObjects = await getObjects(selectedUser.id)
    setObjects(nextObjects)
    const imported = nextObjects.find((item) => item.id === result.objectId)
    if (imported) await selectObject(imported)
    return `Importiert als "${result.name}": ${result.rooms} Raeume, ${result.wallObjects} Wandobjekte, ${result.browserEntries} Ebenen-/Treppendaten`
      + (result.skipped.length ? ` (${result.skipped.length} fremde Eintraege uebersprungen)` : '')
  }

  async function deleteSelectedObject() {
""")
app = once(app, "            onCreateObject={createObjectForSelectedUser}\n",
    "            onCreateObject={createObjectForSelectedUser}\n"
    "            onExportObject={exportSelectedObject180}\n"
    "            onImportObject={importObjectFile180}\n")
app = once(app, "  onCreateObject,\n  onDeleteObject,\n}: {\n",
    "  onCreateObject,\n  onDeleteObject,\n  onExportObject,\n  onImportObject,\n}: {\n")
app = once(app, "  onCreateObject: (name: string) => Promise<void>\n  onDeleteObject: () => void\n}) {\n"
    "  const [newObjectOpen, setNewObjectOpen] = useState(false)\n",
    "  onCreateObject: (name: string) => Promise<void>\n  onDeleteObject: () => void\n"
    "  onExportObject: () => Promise<string>\n  onImportObject: (file: File) => Promise<string>\n}) {\n"
    "  const [newObjectOpen, setNewObjectOpen] = useState(false)\n"
    "  const [fileStatus180, setFileStatus180] = useState('')\n"
    "  const [fileBusy180, setFileBusy180] = useState(false)\n"
    "  const importInput180 = useRef<HTMLInputElement | null>(null)\n"
    "  async function runFile180(action: () => Promise<string>) {\n"
    "    setFileBusy180(true)\n"
    "    setFileStatus180('')\n"
    "    try { await guarded(async () => { setFileStatus180(await action()) }) } finally { setFileBusy180(false) }\n"
    "  }\n")
app = once(app,
"""            <button type="button" className="danger ghost-danger" disabled={!selectedObject} onClick={onDeleteObject}>Objekt loeschen</button>
          </div>
""",
"""            <button type="button" className="danger ghost-danger" disabled={!selectedObject} onClick={onDeleteObject}>Objekt loeschen</button>
          </div>
          <div className="button-row vertical object-file-actions180">
            <button type="button" className="object-export180" disabled={!selectedObject || fileBusy180} title="Gewaehltes Objekt mit Raeumen, Tueren, Fenstern, Ebenen, Treppen und Dach als Datei speichern" onClick={() => void runFile180(onExportObject)}>Objekt exportieren</button>
            <button type="button" className="object-import180" disabled={fileBusy180} title="Projektdatei (.strom.json) als neues Objekt anlegen; vorhandene Objekte bleiben unveraendert" onClick={() => importInput180.current?.click()}>Objekt importieren</button>
            <input ref={importInput180} type="file" accept=".json,.strom.json,application/json" hidden onChange={(event) => {
              const file = event.target.files?.[0]
              event.target.value = ''
              if (file) void runFile180(() => onImportObject(file))
            }} />
          </div>
          {(fileBusy180 || fileStatus180) && <p className="muted object-file-status180" role="status">{fileBusy180 ? 'Bitte warten ...' : fileStatus180}</p>}
""")
app_path.write_text(app, encoding='utf-8')

css = css_path.read_text(encoding='utf-8')
css_path.write_text(css.rstrip('\n') + '\n' + """
/* STROM180_PROJECT_FILE: Objekt exportieren/importieren */
.object-file-actions180 { margin-top: 0.45rem; }
.object-file-status180 { margin: 0.45rem 0 0; font-size: 0.78rem; line-height: 1.35; overflow-wrap: anywhere; }
""", encoding='utf-8')

shutil.copyfile(res / 'projectFile180.ts', src / 'building/projectFile180.ts')
(root / 'docs').mkdir(exist_ok=True)
shutil.copyfile(res / 'STROM_PROJEKTDATEI.md', root / 'docs/STROM_PROJEKTDATEI.md')
print('180: Quelltext gepatcht')
