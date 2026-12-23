#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261223-1800_182_ifc_hausmodell_viewer"
MAC_PROJECT_DIR="${MAC_PROJECT_DIR:-/Users/andreasmelcher/_AM/PRIVAT/strom}"
REMOTE_HOST="${REMOTE_HOST:-mpwh@192.168.1.21}"
REMOTE_DEPLOY_DIR="${REMOTE_DEPLOY_DIR:-/home/mpwh/deploy}"
REMOTE_TMP_DIR="${REMOTE_TMP_DIR:-/tmp}"
STAGE_DIR="${STAGE_DIR:-/home/mpwh/strom_stage}"
PROD_DIR="${PROD_DIR:-/home/mpwh/strom}"
WEB_TEST_DIR="${WEB_TEST_DIR:-/var/www/strom-test}"
BACKUP_BASE="${BACKUP_BASE:-/home/mpwh}"
GITHUB_OWNER="mpwh23"
GITHUB_REPO="stromnetze"
GITHUB_BRANCH="main"
GITHUB_ALIAS="github-stromnetze"
GITHUB_REMOTE="git@${GITHUB_ALIAS}:${GITHUB_OWNER}/${GITHUB_REPO}.git"
COMMIT_MESSAGE="Update 182: IFC house model, viewer, circuits, plans"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="3b900e850fc787a9aef881a843393f246cdc8232c4c5f3e0bd969ece032e4eca"
ALLOW_UNTESTED182="${STROM182_ALLOW_UNTESTED_BUNDLE:-0}"
if [ "${2:-}" = "allow-untested-bundle" ]; then ALLOW_UNTESTED182=1; fi
ALLOW_ARG182=""
if [ "$ALLOW_UNTESTED182" = "1" ]; then ALLOW_ARG182="allow-untested-bundle"; fi

# -----------------------------------------------------------------------------
# Mac launcher
# One SSH master connection is opened first. This asks for the Pi password once;
# all following ssh/scp calls reuse the same authenticated connection.
# -----------------------------------------------------------------------------
if [ "$(uname -s)" = "Darwin" ] && [ -z "$MODE" ]; then
  echo "=== $SCRIPT_NAME / Mac ==="
  echo "Startordner:   $MAC_PROJECT_DIR"
  echo "GitHub:        https://github.com/${GITHUB_OWNER}/${GITHUB_REPO}"
  echo "Branch:        $GITHUB_BRANCH"
  echo "Pi:            $REMOTE_HOST"
  echo ""

  [ "$(pwd)" = "$MAC_PROJECT_DIR" ] || {
    echo "FEHLER: Bitte aus $MAC_PROJECT_DIR starten." >&2
    exit 1
  }
  command -v ssh >/dev/null 2>&1 || { echo "FEHLER: ssh fehlt auf dem Mac." >&2; exit 1; }
  command -v scp >/dev/null 2>&1 || { echo "FEHLER: scp fehlt auf dem Mac." >&2; exit 1; }

  SSH_CONTROL_PATH="/tmp/strom-ssh-${UID:-0}-$$"
  SSH_CONTROL_OPTS=(-o ControlMaster=auto -o ControlPath="$SSH_CONTROL_PATH" -o ControlPersist=600)

  close_ssh_master() {
    ssh -o ControlPath="$SSH_CONTROL_PATH" -O exit "$REMOTE_HOST" >/dev/null 2>&1 || true
    rm -f "$SSH_CONTROL_PATH" >/dev/null 2>&1 || true
  }
  trap close_ssh_master EXIT INT TERM

  echo "0) SSH-Verbindung zum Pi aufbauen ..."
  echo "   Das Pi-Passwort wird fuer diesen kompletten Lauf nur einmal abgefragt."
  ssh -M -N -f -o ControlMaster=yes -o ControlPath="$SSH_CONTROL_PATH" -o ControlPersist=600 "$REMOTE_HOST"
  ssh "${SSH_CONTROL_OPTS[@]}" "$REMOTE_HOST" "true" >/dev/null
  echo "   SSH-Masterverbindung steht."

  REMOTE_TMP_SCRIPT="${REMOTE_TMP_DIR}/$(basename "$SELF_PATH")"
  REMOTE_DEPLOY_SCRIPT="${REMOTE_DEPLOY_DIR}/$(basename "$SELF_PATH")"

  echo ""
  echo "1) Temporaere Hilfskopie auf den Pi uebertragen ..."
  echo "   Nur fuer den Git-Push mit dem dort vorhandenen Deploy-Key; noch kein Stage-Deployment."
  scp "${SSH_CONTROL_OPTS[@]}" "$SELF_PATH" "$REMOTE_HOST:$REMOTE_TMP_SCRIPT"

  echo ""
  echo "2) Update 182 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
  ssh -t "${SSH_CONTROL_OPTS[@]}" "$REMOTE_HOST" "chmod +x '$REMOTE_TMP_SCRIPT' && '$REMOTE_TMP_SCRIPT' --git-phase $ALLOW_ARG182"

  echo ""
  echo "3) Git-Push erfolgreich. Update-Script jetzt nach ~/deploy kopieren ..."
  scp "${SSH_CONTROL_OPTS[@]}" "$SELF_PATH" "$REMOTE_HOST:$REMOTE_DEPLOY_SCRIPT"

  echo ""
  echo "4) Stage-Update auf dem Pi ausfuehren ..."
  ssh -t "${SSH_CONTROL_OPTS[@]}" "$REMOTE_HOST" "rm -f '$REMOTE_TMP_SCRIPT'; chmod +x '$REMOTE_DEPLOY_SCRIPT'; cd '$REMOTE_DEPLOY_DIR'; './$(basename "$SELF_PATH")' --stage-phase $ALLOW_ARG182"
  exit $?
fi

# -----------------------------------------------------------------------------
# Pi Git phase. Uses the already configured HomePi deploy key:
#   Host github-stromnetze -> /root/.ssh/.../github-stromnetze
# No Mac Git repository and no GitHub CLI are required.
# -----------------------------------------------------------------------------
if [ "$MODE" = "--git-phase" ]; then
  if [ "$(id -u)" -ne 0 ]; then
    exec sudo -H "$SELF_PATH" --git-phase-root $ALLOW_ARG182
  fi
  MODE="--git-phase-root"
fi

if [ "$MODE" = "--git-phase-root" ]; then
  [ "$(id -u)" -eq 0 ] || { echo "FEHLER: Git-Phase muss als root laufen." >&2; exit 1; }
  [ -d "$STAGE_DIR/frontend/src" ] || { echo "FEHLER: Stage nicht gefunden: $STAGE_DIR" >&2; exit 1; }
  [ -f /root/.ssh/config ] || { echo "FEHLER: /root/.ssh/config fehlt." >&2; exit 1; }
  grep -Eq '^[[:space:]]*Host[[:space:]]+.*github-stromnetze([[:space:]]|$)' /root/.ssh/config || {
    echo "FEHLER: SSH-Alias github-stromnetze fehlt in /root/.ssh/config." >&2
    exit 1
  }

  GIT_TMP="/tmp/${SCRIPT_NAME}_gitrepo_$$"
  GIT_BUILD_BACKUP="/tmp/${SCRIPT_NAME}_gitbackup_$$"
  rm -rf "$GIT_TMP" "$GIT_BUILD_BACKUP"

  cleanup_git_phase() {
    rm -rf "$GIT_TMP" "$GIT_BUILD_BACKUP" 2>/dev/null || true
  }
  trap cleanup_git_phase EXIT

  echo "=== $SCRIPT_NAME / Git-Phase auf Pi ==="
  echo "GitHub Remote: $GITHUB_REMOTE"
  echo "Quelle:        $STAGE_DIR"
  echo ""

  echo "1.1) GitHub-Repository temporaer klonen ..."
  GIT_SSH_COMMAND="ssh -F /root/.ssh/config" git clone --branch "$GITHUB_BRANCH" "$GITHUB_REMOTE" "$GIT_TMP"

  echo "1.2) Aktuellen Stage-Source in das Git-Checkout synchronisieren ..."
  for dir in backend db deploy frontend tools ifc_dienst; do
    if [ -d "$STAGE_DIR/$dir" ]; then
      mkdir -p "$GIT_TMP/$dir"
      if [ "$dir" = "frontend" ]; then
        rsync -a --delete --exclude 'node_modules/' --exclude 'dist/' "$STAGE_DIR/$dir/" "$GIT_TMP/$dir/"
      elif [ "$dir" = "deploy" ]; then
        # Git-only Update-Historie nicht durch den Stage-Sync loeschen.
        rsync -a --delete --exclude 'updates/' "$STAGE_DIR/$dir/" "$GIT_TMP/$dir/"
      else
        rsync -a --delete "$STAGE_DIR/$dir/" "$GIT_TMP/$dir/"
      fi
    fi
  done
  for file in .gitignore .env.example Makefile README.md; do
    if [ -f "$STAGE_DIR/$file" ]; then
      cp -a "$STAGE_DIR/$file" "$GIT_TMP/$file"
    fi
  done

  echo "1.3) Update 182 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
  PATCH_ONLY=1 \
    STAGE_DIR="$GIT_TMP" \
    PROD_DIR="$STAGE_DIR" \
    BACKUP_BASE=/tmp \
    "$SELF_PATH" --stage-phase $ALLOW_ARG182

  mkdir -p "$GIT_TMP/deploy/updates"
  cp -a "$SELF_PATH" "$GIT_TMP/deploy/updates/$(basename "$SELF_PATH")"
  chmod 755 "$GIT_TMP/deploy/updates/$(basename "$SELF_PATH")"

  # 132f hat durch einen vorhandenen Symlink frontend/node_modules als Git-Eintrag
  # aufnehmen koennen. Ab 132g werden Abhaengigkeiten/Build-Artefakte nie versioniert.
  rm -rf "$GIT_TMP/frontend/node_modules" "$GIT_TMP/frontend/dist"
  git -C "$GIT_TMP" rm -r -f --cached --ignore-unmatch frontend/node_modules frontend/dist >/dev/null 2>&1 || true

  echo "1.4) Source committen ..."
  git -C "$GIT_TMP" config user.name "HomePi Adminpanel"
  git -C "$GIT_TMP" config user.email "homepi-adminpanel@localhost"
  git -C "$GIT_TMP" add -A
  if git -C "$GIT_TMP" diff --cached --quiet; then
    echo "Keine neue Git-Aenderung; pruefe/pushe Branch trotzdem."
  else
    git -C "$GIT_TMP" commit -m "$COMMIT_MESSAGE"
  fi
  git -C "$GIT_TMP" branch -M "$GITHUB_BRANCH"

  echo "1.5) Git-Push ueber HomePi Deploy-Key ..."
  GIT_SSH_COMMAND="ssh -F /root/.ssh/config" git -C "$GIT_TMP" push "$GITHUB_REMOTE" "$GITHUB_BRANCH:$GITHUB_BRANCH"

  echo ""
  echo "Git-Push erfolgreich."
  echo "Commit: $(git -C "$GIT_TMP" rev-parse --short HEAD)"
  exit 0
fi


if [ "$MODE" != "--stage-phase" ]; then
  echo "FEHLER: Unbekannter Modus '$MODE'. Auf dem Mac ohne Parameter starten." >&2
  exit 1
fi


DEPLOY_DIR="$REMOTE_DEPLOY_DIR"
if [ ! -d "$BACKUP_BASE" ]; then BACKUP_BASE="$(dirname "$STAGE_DIR")"; fi
BACKUP_DIR="$BACKUP_BASE/strom_stage_backup_${SCRIPT_NAME}_$(date +%Y%m%d-%H%M%S)"
WORK_DIR="$(mktemp -d "/tmp/${SCRIPT_NAME}_work_$(id -u)_XXXXXX")"
DIAG_LOG="/tmp/${SCRIPT_NAME}_diagnostics_$(date +%Y%m%d-%H%M%S)_$$.log"
run_sudo() { if [ "$(id -u)" -eq 0 ]; then "$@"; else sudo "$@"; fi; }
log() { echo "$@" | tee -a "$DIAG_LOG"; }
fail() { log ""; log "ERROR: $*"; log "Diagnostics: $DIAG_LOG"; if [ -f "$DIAG_LOG" ]; then echo '--- Last diagnostic lines ---'; tail -n 90 "$DIAG_LOG"; fi; exit 1; }
cleanup_work() { [ -n "${WORK_DIR:-}" ] && [ -d "$WORK_DIR" ] && rm -rf -- "$WORK_DIR" || true; }
trap cleanup_work EXIT
node_supported() {
  local major minor patch
  IFS=. read -r major minor patch <<< "${1#v}"
  major="${major:-0}"; minor="${minor:-0}"
  if [ "$major" -eq 20 ] && [ "$minor" -ge 19 ]; then return 0; fi
  if [ "$major" -eq 22 ] && [ "$minor" -ge 12 ]; then return 0; fi
  [ "$major" -gt 22 ]
}
select_node() {
  local candidate version best="" best_v=""
  for candidate in /home/mpwh/.nvm/versions/node/*/bin/node /root/.nvm/versions/node/*/bin/node /usr/local/bin/node /usr/bin/node; do
    [ -x "$candidate" ] || continue
    version="$($candidate -p 'process.versions.node' 2>/dev/null || true)"
    node_supported "$version" || continue
    if [ -z "$best" ] || [ "$(printf '%s\n%s\n' "$best_v" "$version" | sort -V | tail -n 1)" = "$version" ]; then best="$candidate";best_v="$version"; fi
  done
  [ -n "$best" ] || fail "Node >=20.19 or >=22.12 missing"
  export PATH="$(dirname "$best"):$PATH";hash -r 2>/dev/null || true
  log "Node: $best ($best_v), npm: $(npm -v 2>/dev/null || echo missing)"
}

# ----- 181: Hilfsfunktionen ----------------------------------------------------------------
dist_fingerprint182() {
  ( cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done ) | sha256sum | cut -d' ' -f1
}
check_bundle182() {
  local have; have="$(dist_fingerprint182 "$1")"
  log "Bundle-Fingerabdruck: $have"
  if [ "$have" = "$EXPECTED_BUNDLE182" ]; then
    log "PASS: Bundle ist identisch mit dem im Browser geprueften Bundle."
  elif [ "$ALLOW_UNTESTED182" = "1" ]; then
    log "WARNUNG: Bundle weicht vom geprueften Bundle ab ($EXPECTED_BUNDLE182); ausdruecklich erlaubt."
  else
    ( cd "$1" && find . -type f | LC_ALL=C sort | while IFS= read -r f; do sha256sum "$f"; done ) >>"$DIAG_LOG" 2>&1 || true
    fail "182 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 182: Hausmodell aus der IFC-Datei ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM182_' "$STAGE_DIR/frontend/src/App.tsx" 2>/dev/null; then
  fail "182 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/types.ts frontend/src/building/stairTreads181.ts; do
  [ -s "$STAGE_DIR/$file" ] || fail "182 Ausgangsdatei fehlt: $file"
done
grep -Fq 'STROM181_STAIR_TREADS' "$STAGE_DIR/frontend/src/App.tsx" || \
  fail "182 setzt den Stand 181 voraus (exakte Stufen 181 fehlen); nichts veraendert"
command -v python3 >/dev/null 2>&1 || fail "python3 fehlt"
command -v rsync >/dev/null 2>&1 || fail "rsync fehlt"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum fehlt"
select_node
log "1) Backup Stage ..."
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PATCH_ONLY: isolated Git checkout; no Stage backup"
else
  cp -a "$STAGE_DIR" "$BACKUP_DIR" || fail "Stage backup failed"
  log "   Stage-Backup: $BACKUP_DIR"
fi
log "2) Prepare isolated source ..."
rsync -a --exclude='/frontend/node_modules' --exclude='/frontend/dist' --exclude='/.git' \
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "182 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "182 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch182.py" <<'STROM182_PATCH'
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
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
Oux9xQAB2OoEgLATUPZwUbHEZ/sCAAAAAARZWg==
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "182 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == 'cbab0c8c4684885564700abcc3816fd3dc94de6e5e67beaec366202439525451'
with tarfile.open(fileobj=io.BytesIO(d), mode='r:xz') as t:
    for m in t.getmembers():
        assert m.isfile() and '..' not in m.name and not m.name.startswith('/')
        p = r / m.name; p.parent.mkdir(exist_ok=True); p.write_bytes(t.extractfile(m).read())
STROM182_AUSPACKEN
cat > "$RESOURCE_DIR/test166.mjs" <<'STROM181_TEST166'
// Regression 166 (enthaelt alle Pruefungen aus 165). Echtes three, echte OrbitControls.
// Prueft (1) Quelltextstruktur, (2) die Geometrie der Draufsicht, (3) dass ungesperrte
// OrbitControls den Fehler erzeugen und gesperrte ihn beseitigen.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'

const source = process.env.STROM166_SOURCE, modulesRaw = process.env.STROM166_MODULES
assert(source && modulesRaw, 'STROM166_SOURCE/STROM166_MODULES fehlen')
const modules = fs.realpathSync(modulesRaw)
const require = createRequire(path.join(modules, 'noop.js'))
const ts = require('typescript')
const THREE = await import(pathToFileURL(path.join(modules, 'three/build/three.module.js')).href)
const { OrbitControls } = await import(pathToFileURL(path.join(modules, 'three/examples/jsm/controls/OrbitControls.js')).href)
const read = name => fs.readFileSync(path.join(source, name), 'utf8')

// ---- 1) Struktur ---------------------------------------------------------------------------
const flight = read('components/CameraFlight150.tsx'), workspace = read('components/Building3DWorkspace.tsx')
const app = read('App.tsx'), bridge = read('components/cameraTransitions150.ts'), top = read('components/cameraTop165.ts')
for (const [name, code, kind] of [['CameraFlight150.tsx', flight, ts.ScriptKind.TSX],
  ['Building3DWorkspace.tsx', workspace, ts.ScriptKind.TSX], ['App.tsx', app, ts.ScriptKind.TSX],
  ['cameraTransitions150.ts', bridge, ts.ScriptKind.TS], ['cameraTop165.ts', top, ts.ScriptKind.TS]]) {
  const ast = ts.createSourceFile(name, code, ts.ScriptTarget.Latest, true, kind)
  assert.equal(ast.parseDiagnostics.length, 0, `${name}: Syntaxfehler`)
}
assert(workspace.includes('setRootState165({ controls })'), 'OrbitControls nicht im R3F-Store angemeldet')
assert.equal((workspace.match(/new OrbitControls\(/g) || []).length, 1, 'genau eine OrbitControls-Instanz')
assert.equal((flight.match(/\buseFrame\s*\(/g) || []).length, 1, 'zweiter Kameratreiber in CameraFlight150')
assert(flight.includes('control.enabled = false') && flight.includes('control.update = () => {}'), 'Controls werden nicht gesperrt')
assert(flight.includes('scene.onAfterRender'), 'Messung nach dem Zeichnen fehlt')
assert(flight.includes('measureBlueprint165()'), 'Live-Messung des Blueprints fehlt')
assert(flight.indexOf('active.verified >= VERIFY_FRAMES165') < flight.indexOf('notifyEnterReady150()'), 'Blende ohne Nachmessung')
assert(app.includes('registerEnterFailed165(') && app.includes('Building3DWorkspaceLazy165'), 'App-Anbindung 165 fehlt')
assert(!app.includes('storedViewport.zoom * 1.1'), 'alter Zoomausgleich x 1,1 noch vorhanden')
const removed = ['cameraBlueprintCenter156', 'cameraFloorMatch150r', 'cameraGridAlignment154', 'cameraGridAnalytic164',
  'cameraHandoffDiagnostics155', 'cameraViewportAlignment153', 'cameraViewportExact163', 'threeFloorExtrema150q']
const walk = dir => fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry =>
  entry.isDirectory() ? walk(path.join(dir, entry.name)) : [path.join(dir, entry.name)])
for (const file of walk(source).filter(name => /\.(ts|tsx)$/.test(name))) {
  const code = fs.readFileSync(file, 'utf8')
  for (const name of removed) {
    assert(!new RegExp(`from\\s+['"][^'"]*${name}['"]`).test(code), `${path.basename(file)} importiert noch ${name}`)
  }
}
for (const name of removed) assert(!fs.existsSync(path.join(source, 'components', name + '.ts')), `${name}.ts noch vorhanden`)
console.log('PASS 165: Quelltextstruktur')

// ---- 2) Geometrie --------------------------------------------------------------------------
const js = ts.transpileModule(top, { fileName: 'cameraTop165.ts',
  compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS } }).outputText
const scope = { exports: {} }
new Function('require', 'module', 'exports', js)(name => {
  if (name === 'three') return THREE
  throw Error('Unerwarteter Import ' + name)
}, scope, scope.exports)
const { solveTopView165, poseAt165, gridErrorPx165, lensAt165, planToWorld165, MIN_START_DISTANCE165 } = scope.exports
const BASE_FOV = 48, START_FOV = 2
function blueprint(center, pixelsPerMetre, viewport, rotation = 0) {
  const c = Math.cos(rotation) * pixelsPerMetre, s = Math.sin(rotation) * pixelsPerMetre
  const px = viewport.left + viewport.width / 2, py = viewport.top + viewport.height / 2
  return { ax: c, ay: s, bx: -s, by: c, x: px - (c * center[0] - s * center[1]), y: py - (s * center[0] + c * center[1]) }
}
function gridMatrix({ translation = [0, 0], scale = 1, yaw = 0 } = {}) {
  return new THREE.Matrix4().compose(new THREE.Vector3(translation[0], 0, translation[1]),
    new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 1, 0), yaw), new THREE.Vector3(scale, scale, scale))
}
function applyPose(camera, topView, orbit, s) {
  const pose = poseAt165(topView, orbit, s, BASE_FOV, START_FOV)
  camera.position.copy(pose.position); camera.quaternion.copy(pose.quaternion); camera.fov = pose.fov
  camera.near = Math.max(0.05, pose.distance * 0.2); camera.far = pose.distance * 2 + 500
  const o = topView.offset, f = pose.offsetFactor
  if (f > 1e-6 && (Math.abs(o.x) > 1e-6 || Math.abs(o.y) > 1e-6)) camera.setViewOffset(o.width, o.height, o.x * f, o.y * f, o.width, o.height)
  else camera.clearViewOffset()
  camera.updateMatrixWorld(true)
  return pose
}
const cases = [
  { name: 'Messwerte aus dem Handover (Canvas 280 px schmaler, 107 px hoeher)', c: [5.960, 3.849], ppm: 82.68,
    vp: [330, 251, 2054, 1492.9], canvas: [330, 143.8, 1774, 1623.2] },
  { name: 'herausgezoomt, weit verschoben', c: [24.7, 10.0], ppm: 13.2, vp: [330, 252, 1526, 735], canvas: [330, 145, 1276, 850] },
  { name: 'Zoom 1000 %', c: [2, 2], ppm: 600, vp: [330, 252, 1526, 735], canvas: [330, 145, 1276, 850] },
  { name: 'negativer Bereich', c: [-8.2, -3.7], ppm: 61.1, vp: [10, 45, 900, 720], canvas: [200, -150, 730, 870] },
  { name: 'gedrehtes Blueprint-SVG', c: [5, -6], ppm: 101.31, vp: [185, 280, 2150, 1200], canvas: [0, 100, 1500, 850], bpRotation: 0.3 },
  { name: 'verschobenes, skaliertes 3D-Raster', c: [4.15, -7.21], ppm: 97.1, vp: [330, 252, 1526, 735], canvas: [330, 145, 1276, 850],
    grid: { translation: [-31, 9], scale: 1.6 } },
  { name: 'gedrehtes Blueprint und gedrehtes 3D-Raster', c: [-1.22, -5.21], ppm: 40.3, vp: [330, 252, 1526, 735],
    canvas: [330, 145, 1276, 850], bpRotation: -0.27, grid: { yaw: 0.35 } },
]
const rect = ([left, top, width, height]) => ({ left, top, width, height })
let worstTop = 0
for (const test of cases) {
  const viewport = rect(test.vp), canvas = rect(test.canvas), grid = gridMatrix(test.grid)
  const bp = blueprint(test.c, test.ppm, viewport, test.bpRotation)
  const topView = solveTopView165(bp, viewport, canvas, grid, BASE_FOV)
  assert.notEqual(typeof topView, 'string', `${test.name}: ${topView}`)
  assert(Math.abs(topView.planCenter.x - test.c[0]) < 1e-9 && Math.abs(topView.planCenter.y - test.c[1]) < 1e-9, `${test.name}: Planmitte`)
  const camera = new THREE.PerspectiveCamera(BASE_FOV, canvas.width / canvas.height, 0.05, 400)
  const iso = new THREE.PerspectiveCamera(BASE_FOV, canvas.width / canvas.height, 0.05, 400)
  const house = planToWorld165(grid, 4.5, 4).setY(1.3)
  iso.position.copy(house).add(new THREE.Vector3(11, 11.4, 11)); iso.lookAt(house); iso.updateMatrixWorld(true)
  const orbit = { pivot: house.clone(), quaternion: iso.quaternion.clone(), distance: iso.position.distanceTo(house) }
  // s = 0: senkrecht ueber der Blueprint-Mitte, Raster deckungsgleich
  const start = applyPose(camera, topView, orbit, 0)
  const direction = camera.getWorldDirection(new THREE.Vector3())
  assert(Math.abs(direction.x) < 1e-9 && Math.abs(direction.y + 1) < 1e-9 && Math.abs(direction.z) < 1e-9, `${test.name}: nicht senkrecht`)
  const centerWorld = planToWorld165(grid, test.c[0], test.c[1])
  assert(Math.abs(camera.position.x - centerWorld.x) < 1e-7 && Math.abs(camera.position.z - centerWorld.z) < 1e-7, `${test.name}: Kamera nicht ueber der Blueprint-Mitte`)
  assert(start.distance >= MIN_START_DISTANCE165 - 1e-6, `${test.name}: Starthoehe ${start.distance}`)
  const error = gridErrorPx165(bp, viewport, canvas, grid, camera)
  assert(error && error.max < 1e-4, `${test.name}: Rasterfehler ${error && error.max} px`)
  worstTop = Math.max(worstTop, error.max)
  // 2,6 m hohe Wand am Rand des sichtbaren Blueprints: hoechstens wenige Pixel neben der Linie
  const edge = { x: test.c[0] + viewport.width / 2 / test.ppm, y: test.c[1] }
  const wallTop = planToWorld165(grid, edge.x, edge.y).add(new THREE.Vector3(0, 2.6 * (test.grid?.scale || 1), 0)).project(camera)
  const foot = planToWorld165(grid, edge.x, edge.y).project(camera)
  const parallax = Math.hypot((wallTop.x - foot.x) * canvas.width / 2, (wallTop.y - foot.y) * canvas.height / 2)
  assert(parallax < 6, `${test.name}: Wandversatz ${parallax.toFixed(2)} px`)
  // s = 1: exakt die freie 3D-Ansicht, normaler Blickwinkel, keine Linsenverschiebung
  const end = applyPose(camera, topView, orbit, 1)
  assert(end.position.distanceTo(iso.position) < 1e-6 && Math.abs(end.fov - BASE_FOV) < 1e-9 && end.offsetFactor === 0, `${test.name}: Flugende`)
  assert(camera.quaternion.angleTo(iso.quaternion) < 1e-9, `${test.name}: Blickrichtung am Flugende`)
  // unterwegs: Kamera blickt immer genau auf den wandernden Blickpunkt, Abstand bleibt sicher
  let previous = null
  for (let i = 0; i <= 200; i++) {
    const s = i / 200, pose = poseAt165(topView, orbit, s, BASE_FOV, START_FOV)
    const pivot = topView.pivot.clone().lerp(orbit.pivot, s)
    const forward = new THREE.Vector3(0, 0, -1).applyQuaternion(pose.quaternion)
    assert(pose.position.clone().addScaledVector(forward, pose.distance).distanceTo(pivot) < 1e-6, `${test.name}: Blickpunkt bei s=${s}`)
    assert(pose.distance >= Math.min(topView.distanceBase, orbit.distance) - 1e-9, `${test.name}: Kamera zu nah bei s=${s}`)
    if (previous) assert(pose.fov >= previous.fov - 1e-12, `${test.name}: Blickwinkel nicht monoton`)
    previous = pose
  }
  console.log('PASS 165:', test.name, '- Rasterfehler', error.max.toExponential(1), 'px, Wandversatz am Rand', parallax.toFixed(2), 'px')
}
assert(typeof solveTopView165({ x: 0, y: 0, ax: 50, ay: 0, bx: 5, by: 45 }, rect([0, 0, 500, 400]), rect([0, 0, 500, 400]), new THREE.Matrix4(), 48) === 'string', 'verzerrtes SVG nicht abgelehnt')
assert(typeof solveTopView165({ x: 0, y: 0, ax: 50, ay: 0, bx: 0, by: -50 }, rect([0, 0, 500, 400]), rect([0, 0, 500, 400]), new THREE.Matrix4(), 48) === 'string', 'gespiegeltes SVG nicht abgelehnt')
assert(Math.abs(lensAt165(48, 2, 1).fov - 48) < 1e-12 && Math.abs(lensAt165(48, 2, 0).fov - 2) < 1e-12, 'Blickwinkel-Endwerte')

// ---- 3) Ursache und Wirkung mit echten OrbitControls ---------------------------------------
{
  const viewport = rect([330, 252, 1526, 735]), canvas = rect([330, 145, 1276, 850]), grid = new THREE.Matrix4()
  const bp = blueprint([7.5, 4], 60, viewport) // Blueprint 3 m neben der Hausmitte
  const topView = solveTopView165(bp, viewport, canvas, grid, BASE_FOV)
  const camera = new THREE.PerspectiveCamera(BASE_FOV, canvas.width / canvas.height, 0.05, 400)
  camera.position.set(15.3, 12.4, 14.8)
  const element = { style: {}, addEventListener() {}, removeEventListener() {}, clientHeight: canvas.height, clientWidth: canvas.width,
    getRootNode() { return { addEventListener() {}, removeEventListener() {} } },
    ownerDocument: { addEventListener() {}, removeEventListener() {} } }
  const controls = new OrbitControls(camera, element)
  controls.target.set(4.5, 1.3, 4); controls.enableDamping = true; controls.update()
  const orbit = { pivot: controls.target.clone(), quaternion: camera.quaternion.clone(), distance: camera.position.distanceTo(controls.target) }
  // Zustand vor 165: Kameraflug schreibt die Pose, danach laeuft controls.update() im selben Frame.
  applyPose(camera, topView, orbit, 0); controls.update(); camera.updateMatrixWorld(true)
  const before = gridErrorPx165(bp, viewport, canvas, grid, camera).max
  assert(before > 50, `Test unempfindlich: ungesperrte Controls erzeugen nur ${before} px`)
  // Zustand 165: Controls gesperrt wie in CameraFlight150.lock().
  const original = controls.update
  controls.enabled = false; controls.update = () => {}
  applyPose(camera, topView, orbit, 0); controls.update(); camera.updateMatrixWorld(true)
  const after = gridErrorPx165(bp, viewport, canvas, grid, camera).max
  assert(after < 1e-4, `gesperrte Controls: ${after} px`)
  // Flugende: Controls uebernehmen ohne Sprung.
  const end = applyPose(camera, topView, orbit, 1)
  const position = end.position.clone(), quaternion = camera.quaternion.clone()
  controls.update = original; controls.enabled = true; controls.update()
  assert(camera.position.distanceTo(position) < 1e-6 && camera.quaternion.angleTo(quaternion) < 1e-6, 'Sprung bei Uebergabe an die Controls')
  console.log(`PASS 165: OrbitControls ungesperrt ${before.toFixed(1)} px Versatz, gesperrt ${after.toExponential(1)} px, Uebergabe ohne Sprung`)
}


// ---- 4) 166: Rueckweg gespiegelt, Waende wachsen ------------------------------------------
{
  const growthSource = read('components/wallGrowth166.ts')
  const css = read('styles.css')
  assert(flight.includes('setGrowth166(pending.current ? 0 : 1)'), '166: 3D startet nicht mit Wandhoehe 0')
  assert(flight.includes('reverseTime166(active.from, tau)'), '166: Rueckweg ist nicht der gespiegelte Hinweg')
  assert(flight.includes('place(camera, active.top, active.orbit, t, grid)'), '166: Hinflug ohne Wandwachstum')
  assert(bridge.includes('export const EXIT_FLIGHT159=DURATION150/2') && bridge.includes('export const EXIT_FADE158=ENTER_FADE150/2'),
    '166: Rueckweg nicht doppelt so schnell')
  assert(css.includes('transition:opacity 375ms cubic-bezier(.75,0,.75,.9)'), '166: Rueckblende-CSS passt nicht zu EXIT_FADE158')
  assert(css.includes('transition:opacity 750ms ease'), '166: Hinblende-CSS veraendert')
  assert.equal((workspace.match(/<Growth166>/g) || []).length, 4, '166: Waende, Tueren, Treppen, Daecher der aktiven Ebene')
  assert.equal((workspace.match(/<Growth166 kind="level"/g) || []).length, 1, '166: weitere Etagen')
  for (const forbidden of ['<Growth166><FloorMesh', '<Growth166><FloorSlab149', '<Growth166><CanonicalGrid152'])
    assert(!workspace.includes(forbidden), '166: Boden/Raster duerfen nicht skaliert werden')
  const growthJs = ts.transpileModule(growthSource, { fileName: 'wallGrowth166.ts',
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } }).outputText
  const growthScope = { exports: {} }
  new Function('require', 'module', 'exports', growthJs)(() => THREE, growthScope, growthScope.exports)
  const G = growthScope.exports
  // Zeitverlauf: Hinweg Kamera Ease-out, Hoehe Ease-in-out; Rueckweg exakt rueckwaerts.
  assert.equal(G.progress166(0).camera, 0); assert.equal(G.progress166(1).camera, 1)
  assert.equal(G.progress166(0).height, 0); assert.equal(G.progress166(1).height, 1)
  assert(Math.abs(G.progress166(0.5).height - 0.5) < 1e-12, 'Ease-in-out symmetrisch')
  for (const t0 of [1, 0.73, 0.2]) {
    let previous = Infinity
    for (let i = 0; i <= 100; i++) {
      const tau = i / 100, t = G.reverseTime166(t0, tau)
      assert(Math.abs(t - t0 * (1 - tau)) < 1e-12 && t <= previous + 1e-12, 'Rueckweg laeuft nicht rueckwaerts')
      previous = t
    }
    assert.equal(G.reverseTime166(t0, 0), t0); assert.equal(G.reverseTime166(t0, 1), 0)
  }
  // Ease-in auf dem Rueckweg: am Anfang langsam, an der Draufsicht schnell.
  const s = tau => G.progress166(G.reverseTime166(1, tau)).camera
  assert(1 - s(0.1) < 0.002 && s(0.9) - s(1) > 0.2, 'Rueckflug ist kein Ease-in')
  // Hoehengruppen
  const wall = new THREE.Group(), level = new THREE.Group()
  const material = new THREE.MeshStandardMaterial({ opacity: 1, transparent: false })
  level.add(new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), material))
  const offWall = G.registerGrowth166(wall, 'height'), offLevel = G.registerGrowth166(level, 'level')
  G.setGrowth166(0)
  assert.equal(wall.scale.y, G.MIN_GROWTH166); assert.equal(level.scale.y, G.MIN_GROWTH166)
  assert(G.MIN_GROWTH166 * 2.0 > 0.015, 'Waende bei Hoehe 0 liegen nicht ueber dem Boden (1,5 cm)')
  assert(!level.visible && material.transparent && material.opacity === 0 && material.depthWrite === false, 'weitere Etage nicht ausgeblendet')
  G.setGrowth166(0.5)
  assert(Math.abs(wall.scale.y - (G.MIN_GROWTH166 + (1 - G.MIN_GROWTH166) * 0.5)) < 1e-12)
  assert(level.visible && Math.abs(material.opacity - 0.5) < 1e-12)
  G.setGrowth166(1)
  assert.equal(wall.scale.y, 1); assert.equal(level.scale.y, 1)
  assert(level.visible && material.transparent === false && material.opacity === 1 && material.depthWrite === true, 'Material nicht wiederhergestellt')
  G.setGrowth166(0); offLevel()
  assert(material.transparent === false && material.opacity === 1, 'Material nach Abmelden nicht wiederhergestellt')
  offWall(); G.setGrowth166(1)
  console.log('PASS 166: Rueckweg = Hinweg rueckwaerts (1250 ms Ease-in, Blende 375 ms), Waende wachsen 1 % -> 100 %')
}
console.log('PASS 166: alle Pruefungen bestanden')
STROM181_TEST166
cat > "$RESOURCE_DIR/test168.mjs" <<'STROM181_TEST168'
// Regression 168: Blueprint-Zoom. Statische Pruefung des gepatchten Quelltexts.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM168_SOURCE, modulesRaw = process.env.STROM168_MODULES
assert(source && modulesRaw, 'STROM168_SOURCE/STROM168_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
const ast = ts.createSourceFile('App.tsx', app, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
assert.equal(ast.parseDiagnostics.length, 0, 'App.tsx: Syntaxfehler')

const start = app.indexOf('function FloorplanEditor(')
const end = app.indexOf('function WallDetailEditor(')
assert(start > 0 && end > start, 'FloorplanEditor nicht gefunden')
const editor = app.slice(start, end)
assert(app.includes("import { flushSync } from 'react-dom'"), 'flushSync-Import fehlt')
assert(editor.includes("scroll.addEventListener('wheel', onWheel, passiveOff)") && editor.includes('{ passive: false }'),
  'Blueprint: nativer, nicht-passiver wheel-Listener fehlt')
assert(!/className="canvas-scroll" ref=\{canvasScrollRef\} onWheelCapture/.test(editor), 'Blueprint: React-onWheelCapture (passiv) noch aktiv')
assert(editor.includes('flushSync(() => setZoom(next))'), 'Zoom wird nicht synchron gezeichnet')
assert(editor.includes("Math.pow(2, -limited * (event.ctrlKey ? 0.01 : 0.002))"), 'Zoomfaktor nicht proportional zur Raddrehung')
assert(editor.includes('if (!frame) frame = window.requestAnimationFrame(run)'), 'Ereignisse werden nicht pro Bild gebuendelt')
assert(editor.includes("'gesturestart'") && editor.includes("'gesturechange'"), 'Safari-Pinch fehlt')
assert(editor.includes('flushViewportRef168.current() // letzte Ansicht'), 'Ansicht wird beim Verlassen nicht gespeichert')
assert(editor.includes('<CanvasRulers zoom={zoom} scrollRef={canvasScrollRef} syncRef={rulerSync168} />'), 'Lineale nicht entkoppelt')
assert(!/function handleCanvasScroll\(\) \{[^}]*setScrollPosition/.test(editor), 'Scroll baut den Editor weiter neu auf')
assert(editor.includes('zoomStep168(1.25)') && editor.includes('zoomStep168(1 / 1.25)'), 'Zoomknoepfe nicht multiplikativ')
assert(editor.includes('Mausrad und Zwei-Finger-Zoom zoomen am Mauszeiger'), 'Hilfetext nicht angepasst')
assert(app.includes("translate3d(${sheet.left - topBox.getBoundingClientRect().left}px, 0, 0)"), 'Lineal nicht an der Zeichnung ausgerichtet')
assert(css.includes('.canvas-ruler-track168 { position:absolute; inset:0; will-change:transform; }'), 'CSS Lineal-Spur fehlt')
assert(css.includes('.canvas-ruler-top, .canvas-ruler-left, .canvas-toolbox, .canvas-settings { backdrop-filter: none; }'), 'CSS Unschaerfe nicht entfernt')
// Wanddetail (klassisch) bleibt unveraendert.
const wall = app.slice(end)
assert(wall.includes('onWheelCapture={handleCanvasWheel}'), 'klassische Wandansicht unerwartet veraendert')
// Zoomformel: eine Raste (100 px) = 2^0,2 = +14,9 %; Hin und zurueck heben sich exakt auf.
const step = dy => Math.pow(2, -Math.max(-200, Math.min(200, dy)) * 0.002)
assert(Math.abs(step(-100) - 1.1487) < 1e-4 && Math.abs(step(-100) * step(100) - 1) < 1e-12, 'Zoomformel')
assert(Math.abs(step(-4) - 1.0056) < 1e-4, 'Trackpad: kleine Schritte')
console.log('PASS 168: Blueprint-Zoom am Mauszeiger, nicht-passiv, pro Bild gebuendelt, Lineale entkoppelt')
STROM181_TEST168
cat > "$RESOURCE_DIR/test169.mjs" <<'STROM181_TEST169'
// Regression 169: einheitlicher Iconsatz. Prueft den gepatchten Quelltext statisch.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM169_SOURCE, modulesRaw = process.env.STROM169_MODULES
assert(source && modulesRaw, 'STROM169_SOURCE/STROM169_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')

// 1) Iconsatz laden (TS -> JS) und Inhalte pruefen.
const setTs = read('components/iconSet169.ts')
const js = ts.transpileModule(setTs, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2020 } }).outputText
const { iconSet169, iconAlias169 } = await import('data:text/javascript;base64,' + Buffer.from(js).toString('base64'))
const names = Object.keys(iconSet169)
assert(names.length >= 60, `Iconsatz zu klein (${names.length})`)
const tones = new Set(['nav', 'create', 'edit', 'danger', 'view', 'layer', 'stair', 'object', 'power'])
for (const [name, [tone, body]] of Object.entries(iconSet169)) {
  assert(/^[a-z0-9-]+$/.test(name), `Iconname ungueltig: ${name}`)
  assert(tones.has(tone), `${name}: unbekannte Farbgruppe ${tone}`)
  assert(body.length > 10 && !/<script|on[a-z]+=|href=|style=|<svg/i.test(body), `${name}: unzulaessiger SVG-Inhalt`)
  // Tags ausgeglichen (nur selbstschliessende Formen oder Paare)
  const open = (body.match(/<(path|rect|circle|ellipse|line|polyline|polygon|g)\b[^>]*[^/]>/g) || []).length
  const close = (body.match(/<\/(path|rect|circle|ellipse|line|polyline|polygon|g)>/g) || []).length
  assert.equal(open, close, `${name}: SVG-Tags nicht ausgeglichen`)
  for (const cls of body.match(/class="([^"]+)"/g) || []) {
    for (const c of cls.slice(7, -1).split(/\s+/)) assert(['t', 'a', 'at', 'af', 'k', 'thin'].includes(c), `${name}: Klasse ${c}`)
  }
}
for (const [from, to] of Object.entries(iconAlias169)) assert(iconSet169[to], `Alias ${from} -> ${to} fehlt`)

// 2) Alle verwendeten Iconnamen muessen im Satz stehen (auch ueber Bedingungen/Hilfsfunktionen).
const files = ['App.tsx', 'components/Building3DWorkspace.tsx', 'components/RoofEditor148.tsx']
const used = new Map()
for (const rel of files) {
  const text = read(rel)
  const sf = ts.createSourceFile(rel, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
  assert.equal(sf.parseDiagnostics.length, 0, `${rel}: Syntaxfehler`)
  const fns = new Map()
  const walkFns = (n) => { if (ts.isFunctionDeclaration(n) && n.name) fns.set(n.name.text, n); ts.forEachChild(n, walkFns) }
  walkFns(sf)
  const leaves = (e, out) => {
    if (!e) return
    if (ts.isParenthesizedExpression(e)) return leaves(e.expression, out)
    if (ts.isStringLiteral(e) || ts.isNoSubstitutionTemplateLiteral(e)) return out.push(e.text)
    if (ts.isConditionalExpression(e)) { leaves(e.whenTrue, out); return leaves(e.whenFalse, out) }
    if (ts.isIdentifier(e)) {
      let scope = e.parent
      while (scope && !ts.isFunctionLike(scope)) scope = scope.parent
      let found = false
      const look = (n) => { if (ts.isVariableDeclaration(n) && ts.isIdentifier(n.name) && n.name.text === e.text && n.initializer) { found = true; leaves(n.initializer, out) } ts.forEachChild(n, look) }
      if (scope) look(scope)
      if (!found) out.push('?param:' + e.text)
      return
    }
    if (ts.isCallExpression(e) && ts.isIdentifier(e.expression) && fns.has(e.expression.text)) {
      const look = (n) => { if (ts.isReturnStatement(n)) leaves(n.expression, out); ts.forEachChild(n, look) }
      return look(fns.get(e.expression.text))
    }
    out.push('?expr:' + e.getText())
  }
  const visit = (n) => {
    if ((ts.isJsxSelfClosingElement(n) || ts.isJsxOpeningElement(n))) {
      const tag = n.tagName.getText()
      assert(tag !== 'StromIcon150', `${rel}: StromIcon150 noch verwendet`)
      if (tag === 'StromIcon') {
        const attr = n.attributes.properties.find((p) => ts.isJsxAttribute(p) && p.name.getText() === 'name')
        assert(attr && attr.initializer, `${rel}: StromIcon ohne name`)
        const out = []
        if (ts.isStringLiteral(attr.initializer)) out.push(attr.initializer.text)
        else leaves(attr.initializer.expression, out)
        for (const v of out) used.set(v, (used.get(v) || 0) + 1)
      }
    }
    ts.forEachChild(n, visit)
  }
  visit(sf)
}
const unknown = [...used.keys()].filter((n) => !iconSet169[n])
assert.deepEqual(unknown, [], 'Unbekannte oder nicht aufloesbare Iconnamen: ' + unknown.join(', '))
assert(used.size >= 55, `zu wenige Icons verwendet (${used.size})`)

// 3) Keine Zeichen-/Emoji-Ersatzicons und kein zweiter Iconsatz mehr.
const app = read('App.tsx'), ws = read('components/Building3DWorkspace.tsx'), css = read('styles.css')
for (const [rel, text] of [['App.tsx', app], ['Building3DWorkspace.tsx', ws]]) {
  const m = text.match(/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}▸▾◌✕↺↻]/u)
  assert(!m, `${rel}: Zeichen-Icon ${m && m[0]} noch vorhanden`)
}
assert(!fs.existsSync(path.join(source, '../public/strom-icons-v7.svg')), 'alte Sprite-Datei noch vorhanden')
assert(!/strom-icons-v7|<use\b/.test(app + ws + read('components/StromIcon.tsx')), 'Sprite-Verweis noch vorhanden')
assert(read('components/StromIcon150.tsx').includes("import StromIcon from './StromIcon'"), 'StromIcon150 leitet nicht weiter')
assert(css.includes('STROM169_ICONS') && css.includes('[data-tone="danger"]') && css.includes('--si-accent:currentColor'), 'Icon-CSS fehlt')
assert(ws.includes('aria-pressed={transparent}><StromIcon name="walls-transparent"'), 'Waende transparent: Zustand nicht angezeigt')
assert(app.includes('function stairLibraryIcon169('), 'Treppenbibliothek ohne Icons')
// 165/166/168 bleiben erhalten.
assert(app.includes('STROM168_WHEEL_ZOOM'), '168 fehlt')
console.log(`PASS 169: ${names.length} Icons, ${used.size} verschiedene im Einsatz, alle aufloesbar, keine Zeichen-Icons, Sprite entfernt`)
STROM181_TEST169
cat > "$RESOURCE_DIR/test170.mjs" <<'STROM181_TEST170'
// Regression 170: Treppenrichtung und Raum loeschen. Statische Pruefung des gepatchten Quelltexts.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM170_SOURCE, modulesRaw = process.env.STROM170_MODULES
assert(source && modulesRaw, 'STROM170_SOURCE/STROM170_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
const sf = ts.createSourceFile('App.tsx', app, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
assert.equal(sf.parseDiagnostics.length, 0, 'App.tsx: Syntaxfehler')
const fn = (name) => { const s = app.indexOf(`function ${name}(`); assert(s > 0, name + ' fehlt'); return app.slice(s, app.indexOf('\n  }\n', s) + 4) }

// Treppenrichtung
const choose = fn('chooseStairDirection147')
assert(choose.includes('if (other) { onSelectRoom(other.id); return }'), 'Richtung anklicken zeigt den Treppenraum nicht')
assert(choose.includes('if (currentDirection && currentDirection !== direction) return'), 'nicht angelegte Gegenrichtung aendert die Richtung')
const create = fn('createOtherStair147')
assert(create.includes('stairCreating170.current = true') && create.includes('finally { stairCreating170.current = false'), 'Gegenrichtung nicht gegen Doppelklick geschuetzt')
assert(create.includes('onSelectRoom(selectedRoom.id)') && !create.includes('onSelectRoom(created.id)'), 'Auswahl springt nach dem Anlegen')
assert(app.includes("disabled={stairMissing170('up')}") && app.includes("disabled={stairMissing170('down')}"), 'Gegenrichtung nicht ausgegraut')
assert(app.includes('Neue Treppe · Richtung wählen') && app.includes('strom-stair-ask170'), 'Richtungsabfrage fehlt')
assert(/stairRoomsHere147\.length === 1 && \(\s*<div className="strom-stair-create-row170">/.test(app), 'Gegenrichtung-Knopf nicht an eine einzelne Richtung gebunden')
assert(app.includes("if (event.key === 'Delete' && !stairPanelOpen && (selectedRoom || allSelected))"), 'Entf im Treppeneditor loescht den Raum')
// Raum loeschen
const confirm = fn('confirmDeleteSelectedRoom')
const iWall = confirm.indexOf('await deleteWallObjectsOfRoom170(roomId, target.floorId)'), iRoom = confirm.indexOf('await deleteRoom(roomId)')
assert(iWall > 0 && iRoom > iWall, 'Wandobjekte werden nicht vor dem Raum entfernt')
assert(confirm.includes('setDeleteError170(message)') && confirm.includes('setDeleteBusy170(false)'), 'Fehler/Fortschritt im Fenster fehlt')
assert(fn('deleteWallObjectsOfRoom170').includes('entry.roomId === roomId'), 'nur Wandobjekte dieses Raums loeschen')
assert(app.includes('busy={deleteBusy170}') && app.includes('error={deleteError170}'), 'Fenster bekommt Zustand nicht')
assert(app.includes("{error && <p className=\"confirm-modal-error170\" role=\"alert\">"), 'Fehlertext im Fenster fehlt')
assert(app.includes('roomType: room.roomType, // STROM170'), 'Rueckgaengig verliert den Raumtyp')
assert(css.includes('.strom-stair-direction-actions147 button.strom-stair-missing170') && css.includes('.confirm-modal-delete170 .confirm-modal-confirm170'), 'CSS 170 fehlt')
// Vorstufen bleiben
assert(app.includes('STROM168_WHEEL_ZOOM') && fs.existsSync(path.join(source, 'components/iconSet169.ts')), '168/169 fehlen')
console.log('PASS 170: Treppenrichtung (Abfrage, ausgegraut, Gegenrichtung, Wechsel) und Raum loeschen (Wandobjekte zuerst, Fehler sichtbar)')
STROM181_TEST170
cat > "$RESOURCE_DIR/test171.mjs" <<'STROM181_TEST171'
// Regression 171: Treppendurchgang -> gekoppelter Treppenraum. Statische Pruefung + Logiktest.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM171_SOURCE, modulesRaw = process.env.STROM171_MODULES
assert(source && modulesRaw, 'STROM171_SOURCE/STROM171_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
const sf = ts.createSourceFile('App.tsx', app, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
assert.equal(sf.parseDiagnostics.length, 0, 'App.tsx: Syntaxfehler')

// Logik des Kopplungsmoduls
const modTs = fs.readFileSync(path.join(source, 'building/stairFlights171.ts'), 'utf8')
const js = ts.transpileModule(modTs, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2020 } }).outputText
const m = await import('data:text/javascript;base64,' + Buffer.from(js).toString('base64'))
const data = new Map([['strom.floorplan.layers.f1.stairFlights171', JSON.stringify({ d2: 'u1', x: 'x', bad: 5 })], ['other', '{"d2":"zz"}']])
const store = { get length() { return data.size }, key: (i) => [...data.keys()][i] ?? null, getItem: (k) => data.get(k) ?? null }
assert.equal(m.stairLayoutOwner171('d2', store), 'u1', 'gekoppelter Raum liest Eigentuemer')
assert.equal(m.stairLayoutOwner171('u1', store), 'u1', 'Eigentuemer liest sich selbst')
assert.equal(m.stairLayoutOwner171('x', store), 'x', 'Selbstverweis ignoriert')
assert.deepEqual(m.readStairFlights171('f1', store), { d2: 'u1' }, 'ungueltige Eintraege verworfen')
assert.equal(m.stairFlightPartner171({ d2: 'u1' }, 'u1'), 'd2')
assert.equal(m.stairFlightPartner171({ d2: 'u1' }, 'd2'), 'u1')
assert.equal(m.stairFlightPartner171({ d2: 'u1' }, 'q'), null)
assert.equal(m.baseStairName171('Treppe (abwärts)'), 'Treppe')
assert.equal(m.baseStairName171('Treppe (abwärts) (aufwärts)'), 'Treppe (abwärts)')

// Einbau in App.tsx
assert(app.includes('return `strom-stair-layout:${stairLayoutOwner171(roomId)}`'), 'Stufen nicht gemeinsam')
assert(app.includes('return `strom-stair-edge-assignments:${stairLayoutOwner171(roomId)}`'), 'Kanten nicht gemeinsam')
assert(app.includes("onClick={event=>{event.stopPropagation();setSelectedPortal171(room.id);onSelectRoom('');setTool('select')}}"), 'Durchgang nicht auswaehlbar')
assert(app.includes('function createCoupledStair171(source: Room)') && app.includes('const nextFlights: StairFlights171 = { ...stairFlights171, [created.id]: source.id }'), 'gekoppeltes Anlegen fehlt')
assert(app.includes("const here: StairDirection147 = stairDirections147[source.id] === 'down' ? 'up' : 'down'"), 'Richtung nicht gegenlaeufig')
assert(app.includes('.filter(({ room }) => { // STROM171'), 'Durchgang bleibt trotz Treppenraum sichtbar')
assert(app.includes('const gone = (id: string) => seen.has(id) && !ids.has(id)'), 'Kopplung wird zu frueh bereinigt')
assert(app.includes('const source = coupledChanged && !ownerChanged ? coupled : owner'), 'Grundriss nicht gekoppelt')
assert(app.includes('if (roomDrag || groupDrag || polygonEdgeDrag || vertexDrag || rectHandleDrag) return'), 'Abgleich waehrend des Ziehens')
assert(app.includes('{!stairPartnerId171 && <button type="button" className="strom-stair-swap170"'), 'gekoppelte Richtung tauschbar')
assert(app.includes('className="strom-stair-link171"'), 'Kopplung nicht angezeigt')
assert(app.includes('name: `${baseStairName171(selectedRoom.name)} ('), 'Name der Gegenrichtung doppelt')
assert(css.includes('.strom-stair-portal148.selected polygon') && css.includes('.strom-stair-link171'), 'CSS 171 fehlt')
assert(app.includes('STROM170_STAIR_DIRECTION') && app.includes('STROM168_WHEEL_ZOOM'), '168/170 fehlen')
console.log('PASS 171: Treppendurchgang auswaehlbar, gekoppelter Treppenraum (Stufen und Grundriss gemeinsam), Ergaenzung der Gegenrichtung')
STROM181_TEST171
cat > "$RESOURCE_DIR/test172.mjs" <<'STROM181_TEST172'
// Regression 172: Treppen im 3D je Etage; Aussenwand einer Nachbarebene uebernehmen. Statische Pruefung.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM172_SOURCE, modulesRaw = process.env.STROM172_MODULES
assert(source && modulesRaw, 'STROM172_SOURCE/STROM172_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')
const app = read('App.tsx'), ws = read('components/Building3DWorkspace.tsx'), css = read('styles.css')
for (const [name, text] of [['App.tsx', app], ['Building3DWorkspace.tsx', ws]]) {
  const sf = ts.createSourceFile(name, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
  assert.equal(sf.parseDiagnostics.length, 0, name + ': Syntaxfehler')
}
// 3D: aktive Etage zeigt nur ihre Treppen
assert(ws.includes('const activeStairs146 = stairs.filter((surface146) => surface146.levelId === activeLevel.id)\n'), '3D: Treppen aller Etagen weiterhin sichtbar')
assert(ws.includes('stairs={activeStairs146}'), '3D: Szene nutzt gefilterte Treppen nicht')
assert(ws.includes('{entry146.stairs.map((surface146) => ('), '3D: weitere Etagen bringen ihre Treppen nicht mehr mit')
// Aussenwand uebernehmen
assert(app.includes('const outerWallsOf172 = (layerId: string) => rooms.filter((room) => isOuterWallRoom(room)'), 'Aussenwand-Erkennung fehlt')
assert(app.includes("if (index < 0 || outerWallsOf172(activeLayerId).length) return []"), 'Angebot trotz vorhandener Aussenwand')
assert(app.includes("relation: 'darunter'") && app.includes("relation: 'darüber'"), 'Nachbarebenen darunter/darueber fehlen')
assert(app.includes('async function adoptOuterWall172(') && app.includes('wallThicknessM: wall.wallThicknessM,') && app.includes('vertices: wall.vertices.map((point) => ({ ...point })),'), 'Kopie unvollstaendig')
assert(app.includes('for (const id of createdIds) next[id] = activeLayerId'), 'Kopie nicht der aktiven Ebene zugeordnet')
assert(app.includes('{outerOffer172 && (') && app.includes('className="strom-stair-direction-floating147 strom-stair-ask170 strom-outer-offer172"'), 'Angebotsfenster fehlt')
assert(app.includes("void chooseTool('outerwall')"), 'Selbst zeichnen fehlt')
assert(css.includes('.strom-outer-offer-outline172 polygon'), 'CSS 172 fehlt')
assert(app.includes('STROM171_STAIR_FLIGHT') && app.includes('STROM170_STAIR_DIRECTION'), '170/171 fehlen')
console.log('PASS 172: Treppen im 3D nur auf ihrer Etage; Aussenwand von Nachbarebene uebernehmen')
STROM181_TEST172
cat > "$RESOURCE_DIR/test173.mjs" <<'STROM181_TEST173'
// Regression 173 (Stand 175): ein Ebenenmenue (Blueprint/3D), standardmaessig offen; verschiebbare Fenster. Statische Pruefung.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM173_SOURCE, modulesRaw = process.env.STROM173_MODULES
assert(source && modulesRaw, 'STROM173_SOURCE/STROM173_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')
const files = { app: 'App.tsx', ws: 'components/Building3DWorkspace.tsx', menu: 'components/LevelMenu173.tsx', drag: 'components/floatDrag173.ts', store: 'building/levelStore173.ts', icon: 'components/StromIcon.tsx' }
const src = Object.fromEntries(Object.entries(files).map(([k, rel]) => {
  const text = read(rel)
  const sf = ts.createSourceFile(rel, text, ts.ScriptTarget.Latest, true, rel.endsWith('x') ? ts.ScriptKind.TSX : ts.ScriptKind.TS)
  assert.equal(sf.parseDiagnostics.length, 0, rel + ': Syntaxfehler')
  return [k, text]
}))
const css = read('styles.css')
// Ein Menue fuer beide
assert.equal((src.app.match(/<LevelMenu173\b/g) || []).length, 1, 'Blueprint nutzt das gemeinsame Menue nicht')
assert.equal((src.ws.match(/<LevelMenu173\b/g) || []).length, 1, '3D nutzt das gemeinsame Menue nicht')
assert(!src.app.includes("<div className={`canvas-layer-menu ${layersOpen ? 'open' : ''}`} aria-label=\"Ebenen\">"), 'altes Blueprint-Menue noch vorhanden')
assert(!src.ws.includes('building3d-floating-level-row145'), 'altes 3D-Menue noch vorhanden')
for (const part of ['layer-zero-marker151', 'layer-eye', 'aria-label="Ebenenname"', 'layer-height-control', 'layer-slab-control149', 'layer-grip', 'layer-add', 'layer-delete'])
  assert(src.menu.includes(part), 'Menue: ' + part + ' fehlt')
// standardmaessig offen
assert(src.app.includes('const [layersOpen, setLayersOpen] = useState(true) // STROM173: Ebenenmenue standardmaessig offen'), 'Blueprint-Menue nicht offen')
assert(src.ws.includes('const [levelsOpen145, setLevelsOpen145] = useState(true)'), '3D-Menue nicht offen')
assert(src.app.includes("const [layersOpen, setLayersOpen] = useState(true) // STROM173\n"), 'Wand-Menue nicht offen')
// 3D: gleiche Daten
for (const fn of ['patchRawLayer173(floor, id, { name })', 'moveRawLayer173(floor, dragId, targetId)', 'writeZeroLevel151(floor.id, id, window.localStorage)', 'async function confirmDeleteLevel173()', 'function addLevel173()'])
  assert(src.ws.includes(fn), '3D: ' + fn + ' fehlt')
assert(src.ws.includes('entry146.id !== activeLevel.id && levelVisible173(entry146.id)'), '3D: Auge wirkt nicht auf weitere Etagen')
// verschiebbar
const ids = [...(src.app + src.ws + src.menu).matchAll(/floatRef173\('([a-z0-9-]+)'\)/g)].map((m) => m[1])
for (const id of ['blueprint-info', 'blueprint-door', 'blueprint-recess', 'blueprint-distance', 'blueprint-draft', 'blueprint-recess-help', 'levels', 'roof'])
  assert(ids.includes(id), 'nicht verschiebbar: ' + id)
assert(src.menu.includes('ref={floatRef173(floatId)}') && src.ws.includes('floatId="levels"') && src.app.includes('floatId="levels"'), 'Ebenenmenues nicht verschiebbar (175: gemeinsame ID)')
assert(src.drag.includes("el.style.setProperty('position', 'fixed')") && src.drag.includes('NO_DRAG') && src.drag.includes("addEventListener('dblclick'"), 'Verschiebe-Logik unvollstaendig')
assert(src.icon.includes('export default memo(StromIcon)') && css.includes('svg.strom-icon, svg.strom-icon * { pointer-events: none !important; }'), 'Icon-Klickziel nicht stabil')
assert(src.app.includes('STROM172_OUTER_WALL_ADOPT') && src.ws.includes('STROM172_STAIR_LEVELS'), '172 fehlt')
console.log('PASS 173: ein Ebenenmenue fuer Blueprint und 3D (offen), alle schwebenden Fenster verschiebbar')
STROM181_TEST173
cat > "$RESOURCE_DIR/test174.mjs" <<'STROM181_TEST174'
// Regression 174: beliebige Ebenen einblenden, Vorgaben Solo/Nachbar/Alle. Logiktest + statische Pruefung.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM174_SOURCE, modulesRaw = process.env.STROM174_MODULES
assert(source && modulesRaw, 'STROM174_SOURCE/STROM174_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')
const js = ts.transpileModule(read('building/levelVisibility174.ts'), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2020 } }).outputText
const v = await import('data:text/javascript;base64,' + Buffer.from(js).toString('base64'))
const L = [{ id: 'a' }, { id: 'b' }, { id: 'c' }, { id: 'd' }]
const vis = (list) => list.map((l) => (l.visible ? 1 : 0)).join('')
assert.equal(vis(v.applyPreset174(L, 'b', 'solo')), '0100')
assert.equal(vis(v.applyPreset174(L, 'b', 'neighbors')), '1110')
assert.equal(vis(v.applyPreset174(L, 'a', 'neighbors')), '1100')
assert.equal(vis(v.applyPreset174(L, 'b', 'all')), '1111')
assert.equal(v.derivePreset174(v.applyPreset174(L, 'c', 'neighbors'), 'c'), 'neighbors')
assert.equal(v.derivePreset174(v.applyPreset174(L, 'c', 'solo'), 'c'), 'solo')
assert.equal(v.derivePreset174([{ id: 'a', visible: true }, { id: 'b', visible: false }, { id: 'c', visible: false }, { id: 'd', visible: true }], 'a'), 'custom')
assert.equal(v.derivePreset174([{ id: 'a', visible: true }, { id: 'b', visible: true }], 'a', 'neighbors'), 'neighbors', 'Gleichstand per Hinweis')
assert.equal(v.derivePreset174([{ id: 'a', visible: true }, { id: 'b', visible: true }], 'a', 'all'), 'all')
// Umstellung: bisheriger Modus bestimmt die Schalter
const store = (entries) => { const m = new Map(Object.entries(entries)); return { getItem: (k) => m.get(k) ?? null, setItem: (k, x) => m.set(k, x), m } }
const P = 'strom.floorplan.layers.f1.'
const list = JSON.stringify([{ id: 'a', visible: true }, { id: 'b', visible: true }, { id: 'c', visible: true }, { id: 'd', visible: false }])
let s = store({ [P + 'list']: list, [P + 'active']: '"b"', [P + 'visibilityMode']: '"active"' }); v.migrateVisibility174('f1', s)
assert.equal(vis(JSON.parse(s.m.get(P + 'list'))), '0100', 'Umstellung solo'); assert.equal(s.m.get(P + 'visibility174'), '1')
s = store({ [P + 'list']: list, [P + 'active']: '"b"', [P + 'visibilityMode']: '"adjacentGhostDims"' }); v.migrateVisibility174('f1', s)
assert.equal(vis(JSON.parse(s.m.get(P + 'list'))), '1110', 'Umstellung Nachbar')
s = store({ [P + 'list']: list, [P + 'active']: '"b"', [P + 'visibilityMode']: '"allGhostNoDims"' }); v.migrateVisibility174('f1', s)
assert.equal(vis(JSON.parse(s.m.get(P + 'list'))), '1110', 'Umstellung Alle (ausgeblendete bleiben aus)')
s.m.set(P + 'list', list); v.migrateVisibility174('f1', s)
assert.equal(s.m.get(P + 'list'), list, 'Umstellung nur einmal')
// Einbau
const app = read('App.tsx'), ws = read('components/Building3DWorkspace.tsx'), menu = read('components/LevelMenu173.tsx'), css = read('styles.css')
assert(app.includes('migrateVisibility174(floorId, window.localStorage)') && read('building/levelStore173.ts').includes('migrateVisibility174(floor.id, window.localStorage)'), 'Umstellung nicht eingebaut')
assert(app.includes("return { visible: true, ghost: true, dimensions: layerVisibilityMode === 'adjacentGhostDims', interactive: false }"), 'Blueprint: Ebenen nicht einzeln einblendbar')
assert(app.includes("setLayers((current) => current.map((layer) => layer.id === id ? { ...layer, visible: layer.visible === false } : layer))"), 'Blueprint-Auge')
assert(app.includes('onPreset={(preset) => applyLevelPreset174(preset)}') && ws.includes('onPreset={(preset) => applyLevelPreset174(preset)}'), 'Vorgaben nicht angeschlossen')
assert(menu.includes("{ id: 'solo', label: 'Solo'") && menu.includes("{ id: 'neighbors', label: 'Nachbar'") && menu.includes("{ id: 'all', label: 'Alle'"), 'Vorgabe-Knoepfe fehlen')
assert(!ws.includes('useState(false)\n  const [separateLevels146') && ws.includes('const showAllLevels146 = layers173.some('), '3D: eigener Alle-Etagen-Zustand noch vorhanden')
assert(ws.includes('  const extraLevels146 = showAllLevels146\n') && ws.includes('showAllLevels146={showAllLevels146}'), 'Wanddetail zeigt keine weiteren Etagen')
assert(ws.includes("patchRawLayer173(floor, id, { visible: !levelVisible173(id) })") && !ws.includes('setShowAllLevels146(true)'), '3D-Auge blendet weiterhin alle ein')
assert(css.includes('.level-menu173 .layer-visibility-presets174 button.active'), 'CSS 174 fehlt')
console.log('PASS 174: Ebenen einzeln einblendbar (Blueprint, 3D Haus, Wanddetail), Solo/Nachbar/Alle, Umstellung')
STROM181_TEST174
cat > "$RESOURCE_DIR/test175.mjs" <<'STROM181_TEST175'
// Regression 175: Eigenschaften oben in 3D Haus/Wanddetail; Fensterpositionen in Bildschirmkoordinaten.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM175_SOURCE, modulesRaw = process.env.STROM175_MODULES
assert(source && modulesRaw, 'STROM175_SOURCE/STROM175_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')
const app = read('App.tsx'), ws = read('components/Building3DWorkspace.tsx'), drag = read('components/floatDrag173.ts'), css = read('styles.css')
for (const [name, text, kind] of [['App.tsx', app, ts.ScriptKind.TSX], ['Building3DWorkspace.tsx', ws, ts.ScriptKind.TSX], ['floatDrag173.ts', drag, ts.ScriptKind.TS]]) {
  const sf = ts.createSourceFile(name, text, ts.ScriptTarget.Latest, true, kind)
  assert.equal(sf.parseDiagnostics.length, 0, name + ': Syntaxfehler')
}
// Eigenschaften oben
assert(!ws.includes('<aside className="building3d-inspector">'), '3D: rechte Seitenleiste noch vorhanden')
const iBar = ws.indexOf('className={`properties-topbar building3d-properties175'), iContent = ws.indexOf('<div className="building3d-content">'), iToolbar = ws.indexOf('<div className="building3d-toolbar">')
assert(iToolbar > 0 && iBar > iToolbar && iContent > iBar, '3D: Eigenschaftenleiste nicht zwischen Werkzeugleiste und Ansicht')
for (const part of ['shiftSelectedRoom((xMm / 1000) - centroid.x, (yMm / 1000) - centroid.y)', '<DoorForm model={model} door={selectedDoor}', "'Keine Auswahl'", 'building3d-directional175'])
  assert(ws.includes(part), '3D-Eigenschaften: ' + part + ' fehlt')
assert(ws.includes("<div ref={floatRef173('roof')} className=\"strom-roof-floating148\"><RoofEditor148 floorId={floor.id}"), '3D: Dachschraege nicht schwebend')
assert(css.includes('.building3d-layout > .building3d-content { grid-template-columns: minmax(0, 1fr) !important; }'), '3D: Ansicht nicht volle Breite')
assert(ws.includes('const allLevelsVisible174 = layers173.length > 1 && layers173.every('), 'eine Ebene gilt als "Alle Etagen"')
// Positionen gehalten
assert(app.includes('floatId="levels"') && ws.includes('floatId="levels"') && app.includes("ref={floatRef173('levels')}"), 'Ebenenfenster nicht mit gemeinsamer ID')
assert(app.includes("ref={floatRef173('roof')}"), 'Dachschraege nicht mit gemeinsamer ID')
for (const part of ["el.style.setProperty('position', 'fixed')", 'const lastSeen = new Map<string, Pos175>()', 'function targetPos(', "window.addEventListener('resize'", 'return () => {', "OLD173 = 'strom.ui.floatOffsets173'"])
  assert(drag.includes(part), 'Verschieben: ' + part + ' fehlt')
assert(css.includes('.canvas-card.wall-detail-card { z-index: 11; }'), 'Wanddetail verdeckt gehaltene Fenster')
assert(ws.includes('STROM174_LEVEL_VISIBILITY'), '174 fehlt')
console.log('PASS 175: Eigenschaften oben in 3D Haus/Wanddetail; Fenster behalten ihre Bildschirmposition beim Ansichtswechsel')
STROM181_TEST175
cat > "$RESOURCE_DIR/test176.mjs" <<'STROM181_TEST176'
// Regression 176: Ziehen nur ausgewaehlt; Tueren/Fenster orange, Fenster als H, Masse; Einheiten im Ebenenfenster; Z=0-Icon.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'

const source = process.env.STROM176_SOURCE, modulesRaw = process.env.STROM176_MODULES
assert(source && modulesRaw, 'STROM176_SOURCE/STROM176_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const read = (rel) => fs.readFileSync(path.join(source, rel), 'utf8')
const app = read('App.tsx'), menu = read('components/LevelMenu173.tsx'), css = read('styles.css'), icons = read('components/iconSet169.ts')
for (const [name, text] of [['App.tsx', app], ['LevelMenu173.tsx', menu]]) {
  const sf = ts.createSourceFile(name, text, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX)
  assert.equal(sf.parseDiagnostics.length, 0, name + ': Syntaxfehler')
}
// Einheiten lesen (Funktion aus der Komponente)
const start = menu.indexOf('export function parseLengthMm176('), end = menu.indexOf('\n}\n', start) + 3
const fnJs = ts.transpileModule(menu.slice(start, end).replace('export function', 'function'), { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText
const parse = new Function(fnJs + '\nreturn parseLengthMm176')()
const cases = [['2600', 2600], ['2600mm', 2600], ['2600 mm', 2600], ['2,6 m', 2600], ['2.6m', 2600], ['260cm', 2600], ['26dm', 2600], ['1m', 1000], ['0,25 M', 250], ['12,5', 13], ['.5m', 500], ['abc', null], ['2 600', 2600], ['', null], ['m', null]]
for (const [input, expected] of cases) assert.equal(parse(input), expected, `"${input}" -> ${expected}`)
// Ziehen nur ausgewaehlt
assert(app.includes('if (!allSelected && room.id !== selectedRoomId) {') && app.includes('STROM176_SELECT_BEFORE_DRAG'), 'Ziehen nicht ausgewaehlter Objekte')
assert(app.includes('if (suppressCanvasClickRef.current) { suppressCanvasClickRef.current = false; return }'), 'Klick nach Verschieben waehlt aus')
assert(app.includes('// STROM176: Raumname eines nicht ausgewaehlten Raums'), 'Raumname zieht unausgewaehlten Raum')
// Oeffnungen
assert(app.includes("(item.objectType === 'door' || item.objectType === 'window')"), 'Fenster nicht im Blueprint')
assert(app.includes("'blueprint-window-jamb176'") && app.includes("'blueprint-window-glass176'"), 'Fenster nicht als H')
assert(app.includes('BRH ${o.sillMm}') && app.includes('showDimensions={dimensionsVisible && tool === \'select\'}'), 'Masse an Oeffnungen fehlen')
assert(css.includes('.blueprint-openings176 .blueprint-door176 .blueprint-wall-door-edge { stroke: #b45309; }') && css.includes('stroke: #b45309; stroke-width: 2.2'), 'Oeffnungen nicht orange')
// Ebenenfenster
assert(!menu.includes('type="number"') && (menu.match(/<MmField176 /g) || []).length === 2, 'Masseingabe nicht ersetzt')
assert(!menu.includes('(mm)</span>'), 'Einheit steht noch ueber dem Feld')
assert(!menu.includes('type="radio"') && menu.includes('role="radio"') && menu.includes('<StromIcon name="zero-level"'), 'Z=0 nicht als Icon')
assert(icons.includes('"zero-level": ["layer",'), 'Icon zero-level fehlt')
assert(css.includes('.level-menu173 .mm-unit176') && css.includes('button.layer-zero176.active'), 'CSS 176 fehlt')
assert(app.includes('STROM175') || read('components/Building3DWorkspace.tsx').includes('STROM175_PROPERTIES_TOP'), '175 fehlt')
console.log('PASS 176: Ziehen nur ausgewaehlt, Tueren/Fenster orange (Fenster als H, Masse), Einheiten m/dm/cm/mm, Z=0-Icon')
STROM181_TEST176
cat > "$RESOURCE_DIR/test177.mjs" <<'STROM181_TEST177'
// Regression 177: Tueren/Fenster als Haarlinien, Masse dezent (statische Pruefung).
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
const source = process.env.STROM177_SOURCE
assert(source, 'STROM177_SOURCE fehlt')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
const block = css.slice(css.indexOf('STROM177_HAIRLINES'))
assert(block.length > 100, 'CSS 177 fehlt')
for (const sel of ['polygon.blueprint-wall-connection-door', '.blueprint-wall-door-edge', 'line.blueprint-window-jamb176', 'line.blueprint-window-glass176'])
  assert(block.includes(sel), 'Haarlinie fehlt: ' + sel)
assert((block.match(/stroke-width: 0\.75px; vector-effect: non-scaling-stroke;/g) || []).length === 3, 'Linienstaerke nicht 0,75 px')
assert(block.includes('font-weight: 500;') && block.includes('font-size: calc(var(--floorplan-small-text-size, 12.8px) * 0.9) !important;') && block.includes('opacity: 0.8;'), 'Masse nicht dezent')
assert(css.includes('STROM176_OPENINGS'), '176 fehlt')
console.log('PASS 177: Tueren/Fenster als Haarlinien (0,75 px), Masse dezent')
STROM181_TEST177
cat > "$RESOURCE_DIR/test178.mjs" <<'STROM181_TEST178'
// Regression 178: Masse von Tueren/Fenstern mittig in der Oeffnung (statische Pruefung).
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
const source = process.env.STROM178_SOURCE
assert(source, 'STROM178_SOURCE fehlt')
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8')
const i = app.indexOf('STROM178_LABEL_CENTER')
assert(i > 0, 'Marker 178 fehlt')
const near = app.slice(i, i + 400)
assert(near.includes('const labelAt = mid(midA, midB)'), 'Beschriftung nicht mittig')
assert(!app.includes('inner.x + nx * 0.2'), 'alte Beschriftungsposition noch vorhanden')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
assert(css.includes('STROM177_HAIRLINES') && app.includes('STROM176_OPENINGS'), '176/177 fehlen')
console.log('PASS 178: Masse mittig in Tuer/Fenster')
STROM181_TEST178
cat > "$RESOURCE_DIR/test180.mjs" <<'STROM181_TEST180'
// Regression 180: Projektdatei exportieren/importieren (Modul mit echtem TypeScript uebersetzt, Ablauf mit Fake-API).
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'
const source = process.env.STROM180_SOURCE, modulesRaw = process.env.STROM180_MODULES
assert(source && modulesRaw, 'STROM180_SOURCE/STROM180_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const code = fs.readFileSync(path.join(source, 'building/projectFile180.ts'), 'utf8')
const js = ts.transpileModule(code, { compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } }).outputText
const scope = { exports: {} }
new Function('require', 'module', 'exports', js)(() => ({}), scope, scope.exports)
const M = scope.exports
class Store { constructor(o = {}) { this.m = new Map(Object.entries(o)) } get length() { return this.m.size } key(i) { return [...this.m.keys()][i] ?? null }
  getItem(k) { return this.m.has(k) ? this.m.get(k) : null } setItem(k, v) { this.m.set(k, String(v)) } }
const F = 'aaaaaaaa-0000-4000-8000-000000000001', R1 = 'bbbbbbbb-0000-4000-8000-000000000001', R2 = 'bbbbbbbb-0000-4000-8000-000000000002'
const floor = { id: F, houseId: 'h', name: 'EG', levelIndex: 0, elevationM: 0, heightM: 2.6, createdAt: 'x' }
const sq = (x) => [{ x, y: 0 }, { x: x + 4, y: 0 }, { x: x + 4, y: 3 }, { x, y: 3 }]
const rooms = [{ id: R1, floorId: F, name: 'Wohnen', shapeType: 'rectangle', roomType: 'room', wallThicknessM: 0.115, vertices: sq(0), areaM2: 12, createdAt: 'x' },
  { id: R2, floorId: F, name: 'Treppe', shapeType: 'polygon', roomType: 'stair', wallThicknessM: 0.2, vertices: sq(4), areaM2: 12, createdAt: 'x' }]
const walls = [{ id: 'w-1', floorId: F, roomId: R1, edgeIndex: 1, objectType: 'door', x: 0.5, y: 0.6, w: 0.2, h: 0.8, groupId: 'g', createdAt: 'x' }]
const store = new Store({ [`strom.floorplan.layers.${F}.roomAssignments`]: JSON.stringify({ [R1]: 'layer-main', [R2]: 'layer-main' }),
  [`strom.floorplan.layers.${F}.list`]: JSON.stringify([{ id: 'layer-main', name: 'EG', visible: true }]),
  [`strom-stair-layout:${R2}`]: 'kein json ' + R2, 'strom.selectedObjectId': 'o1', ['fremd.' + F]: '1', 'strom.floorplan.layers.other.list': '[]' })
const file = M.buildProjectFile180({ id: 'o1', name: 'Haus/1' }, floor, rooms, [], walls, store, new Date(2026, 11, 2, 9, 5))
assert.equal(file.format, 'strom-projekt'); assert.equal(file.version, 1)
assert.deepEqual(file.browserData.map((e) => e.key).sort(), [`strom-stair-layout:${R2}`, `strom.floorplan.layers.${F}.list`, `strom.floorplan.layers.${F}.roomAssignments`])
assert.equal(file.browserData.find((e) => e.key.startsWith('strom-stair')).text, 'kein json ' + R2)
assert.equal(M.projectFileName180('Haus/1 äö', new Date(2026, 11, 2, 9, 5)), 'Haus_1_äö_20261202-0905.strom.json')
const text = JSON.stringify(file, null, 2)
const parsed = M.parseProjectFile180('﻿' + text)
assert.deepEqual(parsed.rooms, file.rooms); assert.deepEqual(parsed.wallObjects, file.wallObjects)
const bad = (patch, msg) => assert.throws(() => M.parseProjectFile180(JSON.stringify({ ...file, ...patch })), (e) => e.message.includes(msg), msg)
bad({ format: 'x' }, '"format"'); bad({ version: 2 }, 'Version 2 ist neuer'); bad({ rooms: [{ ...file.rooms[0], vertices: sq(0).slice(0, 2) }] }, 'weniger als 3')
bad({ wallObjects: [{ ...file.wallObjects[0], roomId: 'x' }] }, 'verweist auf keinen Raum'); bad({ rooms: [file.rooms[0], file.rooms[0]] }, 'mehrfach')
bad({ browserData: [{ key: 'strom.a' }] }, 'genau eines'); bad({ rooms: [{ ...file.rooms[0], vertices: [{ x: 'a', y: 0 }, ...sq(0)] }] }, 'keine Zahl')
assert.throws(() => M.parseProjectFile180('{'), /kein gueltiges JSON/)
assert.equal(M.uniqueImportName180('Haus', ['haus', 'Haus (Import)']), 'Haus (Import 2)'); assert.equal(M.uniqueImportName180('Neu', ['Haus']), 'Neu')
// Ablauf mit Fake-API
let seq = 0; const log = []
const api = { createObject: async (u, n) => { log.push('obj ' + n); return { id: 'O', userId: u, name: n } },
  getDefaultFloor: async () => ({ ...floor, id: 'NF', heightM: 2.5 }), createRoom: async (p) => { log.push('room ' + p.name + ' ' + p.roomType); return { ...p, id: 'NR' + (++seq) } },
  createOpening: async (p) => ({ ...p, id: 'NO' + (++seq) }), createWallObject: async (p) => { log.push('wall ' + p.roomId); return { ...p, id: 'NW' + (++seq) } },
  deleteObject: async (id) => { log.push('delete ' + id) } }
const target = new Store()
const result = await M.importProject180(parsed, 'u1', ['Haus/1'], api, target)
assert.equal(result.name, 'Haus/1 (Import)'); assert.deepEqual(log, ['obj Haus/1 (Import)', 'room Wohnen room', 'room Treppe stair', 'wall NR1'])
assert.equal(target.getItem('strom.floorplan.layers.NF.roomAssignments'), JSON.stringify({ NR1: 'layer-main', NR2: 'layer-main' }))
assert.equal(target.getItem('strom-stair-layout:NR2'), 'kein json NR2')
assert.equal(target.getItem('strom.wall.height.NF'), '2.6', 'Wandhoehe aus der Datei')
assert.equal(JSON.parse(target.getItem('strom.floorplan.layers.NF.list'))[0].heightM, 2.6)
// Fehler am Server: neues Objekt wird entfernt, nichts in den Speicher geschrieben
log.length = 0; const target2 = new Store()
await assert.rejects(M.importProject180(parsed, 'u1', [], { ...api, createWallObject: async () => { throw new Error('500') } }, target2), /Import abgebrochen/)
assert(log.includes('delete O')); assert.equal(target2.length, 0)
// Fremde Schluessel in der Datei werden nicht geschrieben
const evil = M.parseProjectFile180(JSON.stringify({ ...file, browserData: [...file.browserData, { key: 'strom.selectedUserId', json: 'x' }, { key: 'evil.' + F, json: 1 }] }))
const target3 = new Store(); const r3 = await M.importProject180(evil, 'u1', [], api, target3)
assert.deepEqual(r3.skipped, ['strom.selectedUserId', 'evil.' + F]); assert.equal(target3.getItem('strom.selectedUserId'), null)
// App-Anbindung
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8')
for (const s of ['STROM180_PROJECT_FILE', 'onExportObject={exportSelectedObject180}', 'onImportObject={importObjectFile180}', 'object-export180', 'object-import180', 'accept=".json,.strom.json,application/json"'])
  assert(app.includes(s), 'App: ' + s)
assert(fs.existsSync(path.join(source, '../../docs/STROM_PROJEKTDATEI.md')), 'Formatbeschreibung fehlt')
console.log('PASS 180: Projektdatei Export/Import (Format, Pruefung, ID-Umschluesselung, Abbruch, App-Anbindung)')
STROM181_TEST180
cat > "$RESOURCE_DIR/test181.mjs" <<'STROM181_TEST'
// Regression 181: exakte Stufenform (Trittflaechen-Polygone) in Blueprint, Wanddetail und 3D.
import fs from 'node:fs'
import path from 'node:path'
import assert from 'node:assert/strict'
import { createRequire } from 'node:module'
const source = process.env.STROM181_SOURCE, modulesRaw = process.env.STROM181_MODULES
assert(source && modulesRaw, 'STROM181_SOURCE/STROM181_MODULES fehlen')
const require = createRequire(path.join(fs.realpathSync(modulesRaw), 'noop.js'))
const ts = require('typescript')
const load = (file, deps = {}) => {
  const js = ts.transpileModule(fs.readFileSync(path.join(source, file), 'utf8'), { compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } }).outputText
  const scope = { exports: {} }
  new Function('require', 'module', 'exports', js)((name) => deps[name] ?? {}, scope, scope.exports)
  return scope.exports
}
const T = load('building/stairTreads181.ts')
const S = load('building/stair3d.ts', { './stairTreads181': T })
const store = (o) => ({ getItem: (k) => (k in o ? o[k] : null) })
const sq = (x) => [{ x, y: 0 }, { x: x + 0.25, y: 0 }, { x: x + 0.25, y: 1 }, { x, y: 1 }]
const data = { risers: 4, riseM: 0.18, treads: [1, 2, 3].map((step) => ({ step, points: sq(step * 0.25) })), walkline: [{ x: 0.1, y: 0.5, s: 0 }, { x: 1.0, y: 0.5, s: 4 }] }
assert(T.parseStairTreads181(data), 'gueltige Daten abgelehnt')
assert.equal(T.parseStairTreads181({ ...data, risers: 1 }), null)
assert.equal(T.parseStairTreads181({ ...data, treads: [{ step: 4, points: sq(0) }] }), null, 'Stufe >= Steigungen')
assert.equal(T.parseStairTreads181({ ...data, treads: [{ step: 1, points: sq(0).slice(0, 2) }] }), null)
// Sichtbarkeit: bis 1 m ueber dem eigenen Boden bzw. unter dem oberen Boden
const big = { ...data, risers: 12, riseM: 0.1921, treads: Array.from({ length: 11 }, (_, i) => ({ step: i + 1, points: sq(i * 0.25) })), walkline: [{ x: 0, y: 0.5, s: 0.5 }, { x: 3, y: 0.5, s: 11.5 }] }
const lower = big.treads.filter((t) => T.treadVisible181(big, t.step, false)).map((t) => t.step)
const upper = big.treads.filter((t) => T.treadVisible181(big, t.step, true)).map((t) => t.step)
assert.deepEqual(lower, [1, 2, 3, 4, 5]); assert.deepEqual(upper, [7, 8, 9, 10, 11])
const wl = T.visibleWalkline181(big, false), wu = T.visibleWalkline181(big, true)
assert(wl.length === 2 && Math.abs(wl[1].x - (1 / 0.1921 - 0.5) * 3 / 11) < 1e-6, 'Lauflinie unten nicht an 1 m gekappt')
assert(wu.length === 2 && wu[1].x === 3, 'Lauflinie oben endet nicht am Austritt')
// 3D: exakte Stufen gehen den Rechteck-Elementen vor; Hoehe aus der Ebene
const room = { id: 'r1', vertices: sq(0), roomType: 'stair' }
const surfaces = S.buildStair3DSurfaces([room], 0.72, store({ 'strom-stair-treads181:r1': JSON.stringify(data), 'strom-stair-layout:r1': JSON.stringify([{ id: 'a', kind: 'stair', xM: 0, yM: 0, widthM: 1, heightM: 1, rotationDeg: 0, steps: 9 }]) }))
assert.equal(surfaces.length, 3, 'Rechteck-Elemente nicht ersetzt')
assert.deepEqual(surfaces.map((s) => s.elevationM), [0.18, 0.36, 0.54])
assert.deepEqual(surfaces[1].points, sq(0.5))
assert.equal(S.buildStair3DSurfaces([room], 2.5, store({ 'strom-stair-layout:r1': JSON.stringify([{ id: 'a', kind: 'stair', xM: 0, yM: 0, widthM: 1, heightM: 1, rotationDeg: 0, steps: 9 }]) })).length, 9, 'Rechteck-Elemente ohne exakte Stufen kaputt')
// Anbindung
const app = fs.readFileSync(path.join(source, 'App.tsx'), 'utf8'), vis = fs.readFileSync(path.join(source, 'building/stairVisibility143.ts'), 'utf8')
for (const s of ['function StairTreadsOverlay181', 'stairViewUpper181={stairDirections147[room.id] === \'down\'}', '<StairTreadsNotice181 roomId={room.id} />', 'showHidden={false}', 'tread181-${tread.step}', '!stairTreads181 && stairLayoutElements.length > 0'])
  assert(app.includes(s), 'App: ' + s)
assert(vis.includes('readStairTreads181(room.id, storage)'), '3D-Ebenen erkennen exakte Stufen nicht')
const css = fs.readFileSync(path.join(source, 'styles.css'), 'utf8')
assert(css.includes('STROM181_STAIR_TREADS') && css.includes('.stair-tread181.hidden'), 'CSS 181 fehlt')
console.log('PASS 181: exakte Stufenform (Blueprint 1-m-Sichtbereich, Lauflinie, Wanddetail, 3D vor Rechteck-Elementen)')
STROM181_TEST
cat > "$RESOURCE_DIR/test182.mjs" <<'STROM182_TEST'
// Update 182: Einbindung des Hausmodells und Rechenhelfer
import fs from 'node:fs'
import path from 'node:path'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
import os from 'node:os'
const src = process.env.STROM182_SOURCE; const require = createRequire(path.join(process.env.STROM182_MODULES, 'x.js')); const ts = require('typescript')
let n = 0; const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 182:', t); process.exit(1) } }
const app = fs.readFileSync(path.join(src, 'App.tsx'), 'utf8')
for (const f of ['api.ts', 'Szene.ts', 'Viewer3D.tsx', 'Plan2D.tsx', 'Erfassen.tsx', 'Eigenschaften.tsx', 'Verteiler.tsx', 'Daten.tsx', 'IfcBereich.tsx', 'ifc.css']) ok(fs.existsSync(path.join(src, 'features/ifc', f)), f)
ok(/lazy\(\(\) => import\('\.\/features\/ifc\/IfcBereich'\)\)/.test(app), 'erst bei Bedarf laden'); ok(app.includes('void ifcAbmelden()'), 'Abmelden'); ok(app.includes('ifcAnmelden(authenticated.id, password)'), 'Anmelden')
ok((app.match(/!ifcAnsicht182 && /g) ?? []).length >= 9, 'bisherige Ansichten ausgeblendet'); ok(!/from 'three/.test(fs.readFileSync(path.join(src, 'features/ifc/api.ts'), 'utf8')), 'api ohne three')
for (const f of fs.readdirSync(path.join(src, 'features/ifc'))) if (/\.css$/.test(f)) for (const z of fs.readFileSync(path.join(src, 'features/ifc', f), 'utf8').matchAll(/(?:^|\})\s*([^{}@]+)\{/g)) for (const s of z[1].replace(/\/\*[\s\S]*?\*\//g, '').split(',')) ok(/\.ifc|\.werk-|\.main-area:has\(\.ifc\)|^\s*(to|from)\s*$|\)\s*$|\S+\)/.test(s) || !s.trim(), `CSS ausserhalb .ifc: ${s.trim()}`)
const js = ts.transpileModule(fs.readFileSync(path.join(src, 'features/ifc/api.ts'), 'utf8').replace('import.meta.env.BASE_URL', "'/strom-test/'"), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText
const d = fs.mkdtempSync(path.join(os.tmpdir(), 't182-')); const f = path.join(d, 'api.mjs'); fs.writeFileSync(f, js); const a = await import(pathToFileURL(f).href); fs.rmSync(d, { recursive: true })
ok(a.IFC_BASIS === '/strom-test/ifc-api', 'Adresse'); ok(a.m2(1.2) === '1,20' && a.m2(-0.0001) === '0,00' && a.m2(2.305) === '2,305' && a.m2(-2.305) === '−2,305', 'Zahlen'); ok(a.zahl('1,20') === 1.2 && a.zahl('') === null && a.zahl('x') === null, 'Eingabe')
const wand = (code, seite, l, r, nn) => ({ code, seite, links: l, rechts: r, laenge: Math.hypot(r[0] - l[0], r[1] - l[1]), normale: nn })
const raum = { code: 'WO', geschoss: 'EG', z0: 0, waende: [wand('WO-N', 'N', [4, 0], [0, 0], [0, -1]), wand('WO-O', 'O', [0, 0], [0, 3], [-1, 0]), wand('WO-S', 'S', [0, 3], [4, 3], [0, 1])] }
const s = a.stelleFinden([raum], 3, 0.02, 1.1, null, [0, -1], 0.1); ok(s?.wand.code === 'WO-N' && Math.abs(s.links - 1) < 1e-9 && Math.abs(s.hoehe - 1.1) < 1e-9, 'Nordwand: links ist Westen')
ok(a.stelleFinden([raum], 0.03, 1, null, 'EG', null, 0.4)?.wand.code === 'WO-O', 'Ostwand'); ok(a.stelleFinden([raum], 2, 1.5, null, 'EG', null, 0.4) === null, 'Raummitte'); ok(a.stelleFinden([raum], 0.03, 1, null, 'OG', null, 0.4) === null, 'anderes Geschoss')
globalThis.fetch = async () => new Response('<!doctype html>', { headers: { 'Content-Type': 'text/html' } }); ok(await a.hatModell('x') === null, 'Startseite ist kein Modell')
globalThis.fetch = async () => new Response('{"fehler":"gibt es nicht"}', { status: 404, headers: { 'Content-Type': 'application/json' } }); ok(await a.hatModell('x') === false, 'kein Modell')
console.log(`PASS 182: ${n} Pruefungen Hausmodell`)
STROM182_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_182.md" <<'STROM182_DOC'
# Update 182: Hausmodell aus der IFC-Datei

Je Objekt lässt sich eine IFC-Datei hochladen. Danach kommen alle Ansichten aus dieser Datei; sie ist die einzige Datenquelle.

- **3D Haus** ist ein IFC-Viewer: Objektbaum (nach Geschoss, Art, Raum, Gewerk) mit Suche, Ein- und Ausblenden, Eigenschaften, fünf Darstellungen, Farben nach Art, Geschoss, Gewerk oder Sicherheit der Angabe, frei liegende Schnittebenen und Schnittbox, Messen, Begehen, gemerkte Blickwinkel, Bild speichern.
- **Blueprint** zeigt den Grundriss aus dem Modell. Einbauten setzen und verschieben, Türen und Fenster verschieben, Räume umbenennen, messen.
- **Wanddetail** zeigt jede Wand mit Maßen. Einbauten setzen und ziehen, Leitungen zeichnen.
- **Verteiler**: Reihen, Schutzgeräte, Stromkreise, Zuordnung, Leitungen zwischen Einbauten.
- **IFC-Modell**: Pläne im Maßstab, Raumbuch, Einbauten- und Stromkreisliste, Versionen, IFC herunterladen und wieder einspielen.
- Die bisherige Zeichnung bleibt über „Bisherige Zeichnung“ erreichbar. Objekte ohne IFC-Datei verhalten sich wie vorher.
- Neuer Dienst `strom-ifc.service` (Quelle `ifc_dienst/`, Beschreibung `ifc_dienst/LIESMICH.md`). Go-Backend und Datenbank sind unverändert.

Nur Testumgebung /strom-test/.
STROM182_DOC
log "3) Quelltext patchen (Hausmodell) ..."
python3 -m py_compile "$RESOURCE_DIR/patch182.py" >>"$DIAG_LOG" 2>&1 || fail "182 Python patch syntax error"
STROM182_ROOT="$WORK_DIR" STROM182_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch182.py" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "182 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, Hausmodell 182 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM182_SOURCE="$WORK_DIR/frontend/src" STROM182_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test182.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "182 Regression Hausmodell fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "182 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 182' "$DIAG_LOG" | tail -n 15 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch182.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_182.md" "$WORK_DIR/docs/STROM_UPDATE_182.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "182 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "182 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "182 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "182 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "182 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "182 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "182 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten, etwa 60 MB Download)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "182 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "182 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "182 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in ifc_kern.py ifc_plan.py ifc_dienst.py anmeldung.py selbsttest.py requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "182 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "182 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
  run_sudo rm -rf "$IFC_OPT/app.alt"; if [ -d "$IFC_OPT/app" ]; then run_sudo mv "$IFC_OPT/app" "$IFC_OPT/app.alt"; fi
  run_sudo mv "$IFC_OPT/app.neu" "$IFC_OPT/app"
  log "   d) Dienst starten"
  run_sudo tee "$IFC_UNIT" >/dev/null <<UNIT182
[Unit]
Description=Stromnetze IFC-Dienst (Hausmodell)
After=network.target strom-api.service

[Service]
User=strom-ifc
Group=strom-ifc
WorkingDirectory=$IFC_OPT/app
Environment=IFC_DATEN=$IFC_DATEN IFC_PORT=$IFC_PORT STROM_API=http://127.0.0.1:8088/api PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
EnvironmentFile=-/etc/strom/strom-ifc.env
ExecStart=$IFC_OPT/venv/bin/python $IFC_OPT/app/ifc_dienst.py
Restart=on-failure
RestartSec=3
UMask=0077
MemoryMax=1500M
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
ReadWritePaths=$IFC_DATEN
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
IPAddressDeny=any
IPAddressAllow=localhost
CapabilityBoundingSet=
RestrictSUIDSGID=yes
LockPersonality=yes

[Install]
WantedBy=multi-user.target
UNIT182
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "182 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"182"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; fail "182 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then log "      schon vorhanden"; else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor182_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "182 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
    run_sudo tee -a "$NGINX_SNIPPET" >/dev/null <<'NGINX182'

# STROM182: Hausmodell (IFC-Dienst)
location ^~ /strom-test/ifc-api/ {
    proxy_pass http://127.0.0.1:8096/;
    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header X-Forwarded-Prefix /strom-test/ifc-api/;
    proxy_set_header Authorization "";
    proxy_read_timeout 180s;
    client_max_body_size 32m;
}
NGINX182
    if ! run_sudo nginx -t >>"$DIAG_LOG" 2>&1 || ! run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then
      run_sudo cp -a "$sicherung" "$NGINX_SNIPPET"; run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true
      fail "182 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
    fi
    log "      eingetragen, Sicherung: $sicherung"
  fi
  sleep 1
  if curl -fsS --noproxy '*' --max-time 8 -k --resolve home.moja.de:443:127.0.0.1 "https://home.moja.de/strom-test/ifc-api/gesund" 2>/dev/null | grep -q '"182"'; then log "PASS: Dienst ist ueber /strom-test/ifc-api/ erreichbar."; else log "HINWEIS: Die Adresse https://home.moja.de/strom-test/ifc-api/gesund liess sich vom Pi aus nicht pruefen. Bitte im Browser oeffnen; dort muss \"ok\": true stehen."; fi
}
if [ "${PATCH_ONLY:-0}" != "1" ]; then
  log "7) IFC-Dienst einrichten ..."
  ifc_dienst182
fi
log "8) Synchronize verified source into Stage ..."
rsync -a --delete --exclude='frontend/node_modules' --exclude='frontend/dist' --exclude='.git' \
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "182 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "182 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "182 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "182 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 182 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Naechster Schritt: im Browser anmelden, Objekt waehlen, IFC-Modell, Datei hochladen."
