#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261223-2130_182b_ifc_hausmodell_viewer"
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
COMMIT_MESSAGE="Update 182b: IFC house model, viewer, circuits, plans"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="a23f2b06602597963ef3231b9c39dc81ebd13b6ebf5a32812f606debf150d460"
ALLOW_UNTESTED182="${STROM182_ALLOW_UNTESTED_BUNDLE:-0}"
if [ "${2:-}" = "allow-untested-bundle" ]; then ALLOW_UNTESTED182=1; fi
ALLOW_ARG182=""
if [ "$ALLOW_UNTESTED182" = "1" ]; then ALLOW_ARG182="allow-untested-bundle"; fi

# ----- 182b: Python-Pakete fuer den Pi (ARM, Python 3.11), feste Dateien mit Pruefsumme --------
liste182() {
  cat <<'LISTE182'
e568a859b489ba43013795c3d682758d1ee905fe08919d2c96b5c5676167b243 41035572 https://files.pythonhosted.org/packages/0e/19/557539d3e61786d6bc7b65bed170f36d5f7cc0cd4ec570aecd9425504152/ifcopenshell-0.8.5-py311-none-manylinux_2_31_aarch64.whl
28009937d8031054830160fce6d409ed342816b543597cece116d966c6d99e15 22320 https://files.pythonhosted.org/packages/15/aa/0aca39a37d3c7eb941ba736ede56d689e7be91cab5d9ca846bde3999eba6/isodate-0.7.2-py3-none-any.whl
c629b661023a014c37da873b4ff58a817398d12635d3bbb2c5a03be7fe5d1e12 113151 https://files.pythonhosted.org/packages/82/3d/14ce75ef66813643812f3093ab17e46d3a206942ce7376d31ec2d36229e7/lark-1.3.1-py3-none-any.whl
0ab0a9c4ffb1a6d95ef519fe4247dba8eb6b18ad93999f76b7f657039acabd47 15966692 https://files.pythonhosted.org/packages/33/a8/6fa8c1a345a8c85dbb21932c447bee07c30a2c2a3f31e369c0a84b300147/numpy-2.4.6-cp311-cp311-manylinux_2_27_aarch64.manylinux_2_28_aarch64.whl
a5e246f79eb80475e691bf93862cead98decd8a498cf53ba0516fcdc0f50dc1c 92853 https://files.pythonhosted.org/packages/2f/a9/52b89563d154433d79b51ed1eb4842bf7334cb2696891a7fe135618853d7/python_dateutil-4.0.0-py3-none-any.whl
7765e0e5d51d63eae0a911861cbda87165a01677bc9bce6ed20d06858ccde99f 2184352 https://files.pythonhosted.org/packages/11/97/dd0ce3bcc03b317298dec0f66e8b404e50cdb126dcb0a27f1c4801371ba5/shapely-2.2.0-cp311-cp311-manylinux_2_24_aarch64.manylinux_2_28_aarch64.whl
481caa481374e813c1b176ada14e97f1f67a4539ce9cfeb3f350d78d6370c2e8 45571 https://files.pythonhosted.org/packages/49/d3/b8441a820a491ddfc024b0b0cf0393375b75ea13866d9c66727e54c2fc80/typing_extensions-4.16.0-py3-none-any.whl
0a10eec6e13ef16b627fabed9a5f2ba61a62b1c67f327305f4e7e412a70b4aec 348210 https://files.pythonhosted.org/packages/0a/66/9a06c2227fedfd4919f0eaaa8b94377d9730882a7e4f95823c9a331ab5e1/tzdata-2026.6-py2.py3-none-any.whl
LISTE182
}
summe182() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
# Laedt jede Datei stueckweise weiter, bis die Pruefsumme stimmt. Haengt die Leitung 30 s, wird neu verbunden.
pakete_holen182() {
  local ordner="$1" soll gross url datei versuch netz fehlt=0
  mkdir -p "$ordner" || return 1
  while read -r soll gross url; do
    [ -n "$soll" ] || continue
    datei="$ordner/$(basename "$url")"
    if [ -f "$datei" ] && [ "$(summe182 "$datei")" = "$soll" ]; then continue; fi
    echo "      $(basename "$url") ($((gross / 1048576 + 1)) MB)"
    versuch=0
    while [ "$versuch" -lt "${VERSUCHE182:-12}" ]; do
      versuch=$((versuch + 1)); netz=""; if [ $((versuch % 2)) -eq 0 ]; then netz="-4"; fi
      # shellcheck disable=SC2086
      curl $netz -fsSL -C - --connect-timeout 20 --speed-limit 1000 --speed-time 30 -o "$datei.teil" "$url" </dev/null 2>/dev/null || true
      if [ -f "$datei.teil" ] && [ "$(wc -c < "$datei.teil" | tr -d ' ')" -ge "$gross" ]; then
        if [ "$(summe182 "$datei.teil")" = "$soll" ]; then mv "$datei.teil" "$datei"; break; fi
        rm -f "$datei.teil"
      fi
      sleep 2
    done
    { [ -f "$datei" ] && [ "$(summe182 "$datei")" = "$soll" ]; } || { echo "      nicht vollstaendig geladen: $(basename "$url")"; fehlt=1; }
  done <<< "$(liste182)"
  return "$fehlt"
}
passt182() { [ "$(uname -m)" = "aarch64" ] && [ "$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])' 2>/dev/null)" = "3.11" ]; }
PAKETE182="${PAKETE182:-$REMOTE_DEPLOY_DIR/strom-ifc-pakete}"
if [ "$MODE" = "--pakete-phase" ]; then
  if ! passt182; then echo "   Pi: $(uname -m), $(python3 -V 2>&1): Pakete kommen direkt von PyPI."; exit 0; fi
  if [ "${2:-}" = "nur-pruefen" ]; then VERSUCHE182=0; fi
  if pakete_holen182 "$PAKETE182"; then echo "   Alle Pakete liegen auf dem Pi."; exit 0; fi
  exit 75
fi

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
  echo "3b) Python-Pakete fuer den Hausmodell-Dienst (rund 57 MB, nur beim ersten Mal) ..."
  if ! ssh -t "${SSH_CONTROL_OPTS[@]}" "$REMOTE_HOST" "chmod +x '$REMOTE_DEPLOY_SCRIPT'; REMOTE_DEPLOY_DIR='$REMOTE_DEPLOY_DIR' '$REMOTE_DEPLOY_SCRIPT' --pakete-phase"; then
    echo "   Der Pi bekommt sie nicht vollstaendig. Der Mac laedt sie und gibt sie weiter ..."
    MAC_PAKETE="${TMPDIR:-/tmp}/strom-ifc-pakete"
    pakete_holen182 "$MAC_PAKETE" || { echo "FEHLER: Auch der Mac konnte die Pakete nicht laden. Bitte Internet pruefen und den Befehl noch einmal starten; Geladenes bleibt erhalten." >&2; exit 1; }
    scp "${SSH_CONTROL_OPTS[@]}" "$MAC_PAKETE"/*.whl "$REMOTE_HOST:$REMOTE_DEPLOY_DIR/strom-ifc-pakete/"
    ssh -t "${SSH_CONTROL_OPTS[@]}" "$REMOTE_HOST" "REMOTE_DEPLOY_DIR='$REMOTE_DEPLOY_DIR' '$REMOTE_DEPLOY_SCRIPT' --pakete-phase nur-pruefen" || { echo "FEHLER: Pakete auf dem Pi unvollstaendig." >&2; exit 1; }
  fi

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
a = once(a, "    const authenticated = await loginUser(user.id, password)\n    await activateUser(authenticated)\n", "    const authenticated = await loginUser(user.id, password)\n    void ifcAnmelden(authenticated.id, password).catch(() => undefined) // STROM182_IFC: Modelldienst gleich mit anmelden\n    await activateUser(authenticated)\n", 'beginUser')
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
0yIUX9EEv3pAmzNS+Ju60NewB3RxlH5pBnjo/+Q4BkeTGNXEHmc32wFbbh6W21FpwfA/Y595vBLmv41ertKdyZOek2i0gfE41Bom
8mK1uM9Iy9TELb3OIthWBOdirhsORboTEJguVV/mihl8KVMutb7DlB7rqaQ+VHCoPfIn+I1KrPQZSNuCqTk8ziXYVIjtxGI0w5ba
V4cDiNNLkna5OOtYcmdKJXSjLrlBt+asVK73uXTSO+Wb23pCR7ICWIIyWC7DHqOrwg8m2dzJJgN+X6SXc4OMWF66ld2H/ouC5Hb8
iwOXYzKGrY62UhSVoRAVGplPwQOGPkB5Ic15OjSES8yNGV4BW6d9YpSzfufvVU4K5M/XDdodaRtplLIRk7yZEUTJ86sHvaiN+tgG
ZH6LXXJA327hTU7bBvlQJSIo/Ldr3dWjbmnKsbh+c8cC31R4qEDsris0/3eGpUpGUFI8ONyMeIh1pYGRjomMlZXURwnhngTgBt1W
yNSpkQ8bNxA1z3Q9O43//fWMapBSXb/rDLKWpHEgbQXWBQaty4we4oRKBk51B6wMZq/ZC8AZu6Jf5A1MamCvBzRhgy9JUsmXLVPA
u10MkJ3M4xr1MhxKDgL3x1NFObHOu4CL0v/gh/b+j9SLp5bssvSHf25LoN11ZviWrrUUM/FJdhnf1lNrTOZ9q6aOl5FsRoCkJ8KB
n1RqSRznpuloOS3lud4FrDibxEXqHZeP3R5BGXT/iA5psUzHBx0WTBqXGaf+dWi52kgf/HyowuwutjejVd8kTmw59T0FYhIurkTG
VEcJky+BNwiyjhrsYj6oVx0L8xjzLGZRgcD+njcbLIVP0/KU6A7Sk4j2ojish94/DivVZKHsBbojz5/h8+Lj6ygOSesGfWzmzNN7
K3MqS9g9Jop4mpTfB6jQ9bSIAqP3tIFeN1ICN4Q12a/rUhMSsxzw7qtOXBbiBmv3ZSNgPQZXqx22WDtxetdSahR+l6saY0uXTSB8
2N+BAexb0fI8kyCyOzJ3N2M67BYBTewmY/5oVc4moyeqRPxLAlMlB0udJzvMkVYjzt6fOkl+iY0uGF8ThA3H/TSy0qStFRj6luF6
+00/pwGDe00/zMQpk5H7xMoyYhU4W+WxT6aDChSCmLxrrz9UMniljoggmuqdLZU8/lmjlv12TG+EBGkmWOsrCqNLN8MvZoMOdAox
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
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "182 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == 'fa5220b6eff1f3c06a477b6151bd4a4f3c1e36f731790189058cdea88baaf743'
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
- Konten ohne Passwort öffnen das Hausmodell ohne Rückfrage, aber nur aus dem Heimnetz.
- 182b: ifcopenshell 0.8.5 statt 0.9.0 (0.9.0 läuft auf ARM nicht unter Debian 12); Pakete werden mit Prüfsumme und Wiederaufnahme geladen, notfalls über den Mac.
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
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "182 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "182 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "182 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "182 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "182 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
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
    proxy_set_header X-Server-Addr $server_addr;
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
