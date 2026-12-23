#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261223-2300_183_waende_tueren_bearbeiten"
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
COMMIT_MESSAGE="Update 183: edit walls, doors and windows"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="509c5fa55b2b75d594f93fd8843af142d6605f9de1cb1f1dcd21059729f9b0a3"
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
  echo "2) Update 183 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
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

  echo "1.3) Update 183 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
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
    fail "183 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 183: Waende, Tueren und Fenster bearbeiten ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM183_' "$STAGE_DIR/frontend/src/features/ifc/api.ts" 2>/dev/null; then
  fail "183 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/features/ifc/api.ts ifc_dienst/ifc_kern.py; do
  [ -s "$STAGE_DIR/$file" ] || fail "183 setzt Update 182b voraus. Bitte zuerst 182b ausfuehren; nichts veraendert (es fehlt $file)"
done
grep -Fq 'STROM182_IFC' "$STAGE_DIR/frontend/src/App.tsx" || \
  fail "183 setzt den Stand 182b voraus; nichts veraendert"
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
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "183 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "183 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch183.py" <<'STROM182_PATCH'
#!/usr/bin/env python3
"""Update 183: Waende, Tueren und Fenster bearbeiten."""
import hashlib, os, pathlib, shutil
root = pathlib.Path(os.environ['STROM183_ROOT']); res = pathlib.Path(os.environ['STROM183_RESOURCES'])
for name, want in {'frontend/src/features/ifc/api.ts': '6f7a0715e034b802faaf29e7245945b9ed2346404c3cffbb2ec1c0048062a5de', 'frontend/src/features/ifc/Plan2D.tsx': 'acf2c700c914192e7cf8316f4b1826ba33be6e9d81a5437cf73494e8dbde3f64', 'ifc_dienst/ifc_kern.py': 'a6d96602d72ad6f296668b8b97d312e986f0e081d85c30732bba819858c718d6'}.items():
    have = hashlib.sha256((root / name).read_bytes()).hexdigest()
    if have != want: raise RuntimeError(f'183: {name} entspricht nicht Stand 182b ({have})')
for ziel, quelle in ((root / 'frontend/src/features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    shutil.rmtree(ziel); shutil.copytree(quelle, ziel)
print('183: Quelltext angepasst')
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
AAAEWVo=
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "183 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == '0a2acd8c8f8a8bd78146f6abe458aa7df4fb4773aacd61a2bfe7c58b2c0772e8'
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
cat > "$RESOURCE_DIR/test183.mjs" <<'STROM183_TEST'
// Update 183: Zuordnung von Oeffnungen zu Raumwaenden und Einbindung der Bearbeitung
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
const src = process.env.STROM183_SOURCE; const ts = createRequire(path.join(process.env.STROM183_MODULES, 'x.js'))('typescript'); let n = 0; const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 183:', t); process.exit(1) } }
const lies = (f) => fs.readFileSync(path.join(src, 'features/ifc', f), 'utf8'); const bauen = lies('Bauen.tsx')
for (const b of ['wand_verschieben', 'wand_dicke', 'wand_ende', 'wand_hoehe', 'wand_anlegen', 'wand_loeschen', 'oeffnung_anlegen', 'oeffnung_aendern', 'oeffnung_verschieben', 'oeffnung_loeschen']) { ok(bauen.includes(`'${b}'`), b); ok(fs.readFileSync(path.join(src, '../../ifc_dienst', b === 'oeffnung_verschieben' ? 'ifc_kern.py' : 'ifc_bau.py'), 'utf8').includes(`def ${b}(`), `Dienst ${b}`) }
ok(lies('Plan2D.tsx').includes("'wand_verschieben'"), 'Ziehen'); ok(lies('IfcBereich.tsx').includes('<WandDialog'), 'Dialog')
const i = bauen.indexOf('export function raumseiten'); const js = ts.transpileModule(bauen.slice(i, bauen.indexOf('export function OeffnungForm')), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText
const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 't183-')), 'a.mjs'); fs.writeFileSync(f, js); const { raumseiten } = await import(pathToFileURL(f).href)
const w = (code, links, rechts, normale) => ({ code, links, rechts, normale, laenge: Math.hypot(rechts[0] - links[0], rechts[1] - links[1]) })
const sicht = { raeume: [{ name: 'A', geschoss: 'EG', waende: [w('AA-S', [0, 3], [4, 3], [0, 1]), w('AA-N', [4, 0], [0, 0], [0, -1])] }, { name: 'B', geschoss: 'EG', waende: [w('BB-N', [4, 3.1], [0, 3.1], [0, -1])] }, { name: 'C', geschoss: 'OG', waende: [w('CC-N', [4, 3.1], [0, 3.1], [0, -1])] }] }
const s = raumseiten(sicht, { geschoss: 'EG', loch: [[1, 3, 0], [1.8, 3.1, 2]] }); ok(s.length === 2 && s[0].wand.code === 'AA-S' && Math.abs(s[0].links - 1) < 1e-9 && s[1].wand.code === 'BB-N' && Math.abs(s[1].links - 2.2) < 1e-9, 'beide Raumseiten mit Abstand von links')
console.log(`PASS 183: ${n} Pruefungen Umbau`)
STROM183_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_183.md" <<'STROM183_DOC'
# Update 183: Wände, Türen und Fenster im Hausmodell bearbeiten

- Wand auswählen und ziehen, oder in den Eigenschaften um ein Maß verschieben. Türen, Räume, anstoßende Wände und Einbauten gehen mit.
- Dicke ändern (beide Seiten oder nur eine), freie Enden verlängern und kürzen, Höhe ändern, Wand löschen. Trennt sie zwei Räume, werden sie zusammengelegt.
- Neue Wand im Grundriss zeichnen. Teilt sie einen Raum, entsteht ein neuer Raum mit Namen und Kürzel.
- Türen, Fenster und Durchgänge einsetzen, Maße, Lage, Anschlag und Name ändern, ziehen, löschen; im Grundriss und in der Wandansicht.
- Unter Dachschrägen folgt die Oberkante der Schräge.
- Der Dienst lehnt ab, was nicht passt: Außenwände verschieben, in Schornstein, Treppe oder eine andere Wand schieben, Öffnungen über Einbauten.
- Nicht enthalten: Decken, Treppen, Dach und schräge Wände. Ob eine Wand trägt, prüft die App nicht.

Nur Testumgebung /strom-test/. Setzt 182b voraus.
STROM183_DOC
log "3) Quelltext patchen (Umbau) ..."
python3 -m py_compile "$RESOURCE_DIR/patch183.py" >>"$DIAG_LOG" 2>&1 || fail "183 Python patch syntax error"
STROM183_ROOT="$WORK_DIR" STROM183_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch183.py" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "183 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, Hausmodell 182, Umbau 183 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM182_SOURCE="$WORK_DIR/frontend/src" STROM182_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test182.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Hausmodell fehlgeschlagen; GitHub and Stage unchanged"
STROM183_SOURCE="$WORK_DIR/frontend/src" STROM183_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test183.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "183 Regression Umbau fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "183 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 182' -e 'PASS 183' "$DIAG_LOG" | tail -n 16 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch183.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_183.md" "$WORK_DIR/docs/STROM_UPDATE_183.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "183 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "183 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "183 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "183 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "183 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "183 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "183 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "183 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "183 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "183 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "183 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "183 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in ifc_kern.py ifc_bau.py ifc_plan.py ifc_dienst.py anmeldung.py selbsttest.py requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "183 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "183 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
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
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "183 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"183"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; fail "183 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then log "      schon vorhanden"; else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor183_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "183 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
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
      fail "183 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
    fi
    log "      eingetragen, Sicherung: $sicherung"
  fi
  sleep 1
  if curl -fsS --noproxy '*' --max-time 8 -k --resolve home.moja.de:443:127.0.0.1 "https://home.moja.de/strom-test/ifc-api/gesund" 2>/dev/null | grep -q '"183"'; then log "PASS: Dienst ist ueber /strom-test/ifc-api/ erreichbar."; else log "HINWEIS: Die Adresse https://home.moja.de/strom-test/ifc-api/gesund liess sich vom Pi aus nicht pruefen. Bitte im Browser oeffnen; dort muss \"ok\": true stehen."; fi
}
if [ "${PATCH_ONLY:-0}" != "1" ]; then
  log "7) IFC-Dienst einrichten ..."
  ifc_dienst182
fi
log "8) Synchronize verified source into Stage ..."
rsync -a --delete --exclude='frontend/node_modules' --exclude='frontend/dist' --exclude='.git' \
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "183 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "183 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "183 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "183 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 183 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Bitte die Seite im Browser neu laden."
