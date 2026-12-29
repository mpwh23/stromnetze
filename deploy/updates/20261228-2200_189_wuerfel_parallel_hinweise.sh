#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261228-2200_189_wuerfel_parallel_hinweise"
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
COMMIT_MESSAGE="Update 189: view cube with edges, corners and 90 degree arrows, parallel projection, tooltips"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="697c948e74b25b21b46e00bcfbdb95207fd248692b84aeeb35f1bfc4fcd42fb1"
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
  echo "2) Update 189 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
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

  echo "1.3) Update 189 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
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
    fail "189 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 189: Navigationswuerfel, Parallelprojektion, Hinweise ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM189_TIPP' "$STAGE_DIR/frontend/src/App.tsx" 2>/dev/null; then
  fail "189 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/types.ts frontend/src/components/iconSet169.ts frontend/src/building/stairTreads181.ts; do
  [ -s "$STAGE_DIR/$file" ] || fail "189 setzt mindestens Update 181 voraus; nichts veraendert (es fehlt $file)"
done
if grep -Fq 'STROM186_SICHERUNGEN' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 186"; elif grep -Fq 'STROM185_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 185 (186 ist enthalten)"; elif grep -Fq 'STROM184_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 184 (185 ist enthalten)"; elif grep -Fq 'STROM182_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 182b oder 183 (184 und 185 sind enthalten)"; else log "Ausgangsstand: 181 (182b bis 185 sind enthalten)"; fi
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
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "189 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "189 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch189.py" <<'STROM182_PATCH'
#!/usr/bin/env python3
"""Update 189: Navigationswuerfel, Parallelprojektion, Hinweise. Ausgangsstand 181 bis 186."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM189_ROOT']); res = pathlib.Path(os.environ['STROM189_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app, patch185app, patch186app, patch189app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee', '184': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414', '185': '713d3b7774e0c0f84e622b3d317810969284e08d791c14eb6a13930c5569f5bc', '186': 'e574d31137b3cef97bc6d85f21a646ef4a9123f122cdaa931b7184ae0e2aef90'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77', '184': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe', '185': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', '186': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '184': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe', '185': 'a1f01cd014c5be0bf154eedcee9bd54140c9ab34cd88f0dc94975843f2d25cc5', '186': 'b057d63f17d9a2191125f8c6d4952413fc73f04ab57c8c2d1184bb76d035284d'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('186', '185', '184', '182', '181') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'189: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
if stand in ('181', '182'): patch184app.anwenden(src)
if stand in ('181', '182', '184'): patch185app.anwenden(src)
if stand != '186': patch186app.anwenden(src)
patch189app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': '846a701c1f2c935744ce167d67f2f28da85c9b65813f41e95c005043c59d0e26', 'types.ts': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', 'components/iconSet169.ts': 'b057d63f17d9a2191125f8c6d4952413fc73f04ab57c8c2d1184bb76d035284d'}
if ende != soll: raise RuntimeError(f'189: Ergebnis weicht ab: {ende}')
print('189: Quelltext angepasst, Ausgangsstand', stand)
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
gjW2jEYxJ5p+ncpCYvdv1hmfHhhTunUaBmSfZxmL/0+LczKP/d4eeK3Rirc3M3sn2Aw2/zzEaIx+EIiTBXctJJsQzMdEmHioKeCf
lL0ekf+T3WdzzAKZ2k+jyMw5zI5R5+WxkiqEtjbTZY+L6MtuPDS1ymZb2P17VhPHiqWFvIz0TGcqQpcdwfdTeMFvRj5BgVkx4FFD
ojUno/2dEUm4Vw4J5JJkHPsChkytX0NMxJR90tev688kB859XrLrDJMVBmjNWbRYWRnVyxvIntwktwTYdg0T1hia2XM0ayZuQz+m
ek/XqBYQg7en8yQyspxxl/c0sgvLwXnmHQM0LSLRw538igMN1V/VFFexFMc4ctMBkwF5eNO7UGtb1UOasrXW/6M+aIPYjOEqtX71
MSkdJA77JO+A+jklgIpO8/kk5D5LfdO/jdhnTVQ1pd/BRR0KG/2ElDPg6TCT3w8QKJrnvrgH6FI2Gc4ex0IBimkg5mtFEXc3NkTx
II88YY0u6c+ofwEMzpMfyeFhJqSRU6+5SD/AOkGFezZr9m/pvZaGD4QD289K1dIgwkrvef8438D0Sa4DNpmwdRthlmlqlsyrwkmm
eQz0OLrJ1FoFBIFPl05UH6NlSBFReeko4kweVoYzX4kfGvg+nkgAe5XVhjTCK18gdoUHfMp1s4CD0eajBhX3wVCeUXMmsDWGcY7f
in+TIWu9DFLigDCy6hr5WwR9qVipU8Qu+XtvxfJ7+aMiqyoaLoFu9NBuWLwU5Jk8kPqmuPnwh48xJKplIGC4WkZRa9AByaDKTrDl
FrxxZ1CVYM2d7ANfNyKq7KMK2t+uTrkxUGHxV45CtLhdzYlUyvajuxPAwq+P+3oOtjMKVfUcPnp4vHAvn75cND9TSi9i77Vxi7Ph
V+jUT9Q6EstNfoBfUDfQPP5GCG2JLWDPcvIrng0RSTPPlqjHXOEFE3t16GQU3BgTEDMEDM2f5JZAUiNrkjdJrZIb8050628CAafy
WF55w+1C+iO8ucjphOXOVpxupuZ1bczj2za6HH4uoSdJOUNLKVJt1puB+VDpKFxiSCBdbU29gYxFb91nui2R8MNpb7cxYqg0JuMj
IXdNx4vpwZlVHgc9zMQx8vVzny3C98rGPFnO+oqENYOZzPloPchGPpxnegdFSwwLpfweUf1yXV6fHk4PfymTWDsdxtbTuR30qcgm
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
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "189 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == 'e6910e4e87276873a4a1e4f9f02fdb0773c2816d7c6953b6aa030501d2ed0fa9'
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
for (const s of ['STROM180_PROJECT_FILE', 'onExportObject={exportSelectedObject180}', 'onImportObject={importObjectFile180}', 'object-export180', 'object-import180', 'accept=".ifc,.ifczip,.zip,.json,.strom.json,application/json"'])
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
cat > "$RESOURCE_DIR/test189.mjs" <<'STROM189_TEST'
// Update 189: Jeder Befehl der Oberflaeche muss im Dienst existieren; Geometrie fuer Blueprint, Treppen, Einrasten, Entzerrung
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
const src = process.env.STROM189_SOURCE; const ts = createRequire(path.join(process.env.STROM189_MODULES, 'x.js'))('typescript'); let n = 0
const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 189:', t); process.exit(1) } }; const nah = (a, b, e = 1e-6) => Math.abs(a - b) < e
const ordner = path.join(src, 'features/ifc'); const dienst = path.join(src, '../../ifc_dienst'); const lies = (f) => fs.readFileSync(path.join(ordner, f), 'utf8')
const dateien = fs.readdirSync(ordner).filter((f) => /\.tsx?$/.test(f)); const python = fs.readdirSync(dienst).filter((f) => f.endsWith('.py')).map((f) => fs.readFileSync(path.join(dienst, f), 'utf8')).join('\n')
const befehle = new Set(dateien.flatMap((f) => [...lies(f).matchAll(/befehl: '([a-z_]+)'/g)].map((m) => m[1]))); for (const b of befehle) ok(python.includes(`def ${b}(s, b`), `Dienst kennt ${b} nicht`); ok(befehle.size > 40, `nur ${befehle.size} Befehle gefunden`)
for (const [f, t] of [['IfcBereich.tsx', 'useUebergang('], ['Blueprint.tsx', "'aussenwand_anlegen'"], ['Wandblatt.tsx', "'foto_aendern'"], ['Objekte.tsx', "'objekttyp_aendern'"], ['Verbinden.tsx', "'verbinden'"], ['Punkte.tsx', "'punkt_anlegen'"], ['Szene.ts', 'poseOben('], ['flug.ts', 'ein: 750, flug: 2500, zurueck: 1250, aus: 375']]) ok(lies(f).includes(t), `${f}: ${t}`)
const app = fs.readFileSync(path.join(src, 'App.tsx'), 'utf8'); ok(app.includes('STROM184_IFC') && app.includes("label: 'Objekte'") && app.includes('modellstand('), 'App-Rahmen 184')
const js = ts.transpileModule(lies('geo.ts'), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText; const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 't186-')), 'geo.mjs'); fs.writeFileSync(f, js); const G = await import(pathToFileURL(f).href)
for (const dreh of [0, Math.PI / 2, Math.PI, 1.5 * Math.PI]) { const l = { cx: 3, cy: -2, s: 47, w: 900, h: 600, dreh }; const p = G.zuBild(l, [7.25, 1.5]); const q = G.zuModell(l, p[0], p[1]); ok(nah(q[0], 7.25) && nah(q[1], 1.5), `Bild und Modell bei ${dreh}`); const m = /matrix\((.*)\)/.exec(G.matrix(l))[1].split(' ').map(Number); ok(nah(m[0] * 7.25 + m[2] * 1.5 + m[4], p[0], 1e-6) && nah(m[1] * 7.25 + m[3] * 1.5 + m[5], p[1], 1e-6), 'Matrix') }
for (const form of ['gerade', 'viertel', 'halb', 'podest', 'halbpodest']) for (const spiegeln of [false, true]) { const s = G.treppenstufen({ form, breite: 2, tiefe: 3, lauf: 0.9, steigungen: 15, wendel: 3, spiegeln, dreh: 90 }, 0, 0); const summe = s.reduce((a, x) => a + G.flaeche(x.punkte), 0); const soll = form === 'gerade' ? 6 : form === 'viertel' || form === 'podest' ? 3 * 0.9 + 1.1 * 0.9 : 6 - 0.2 * 2.1; ok(s.length === 14, `${form}: ${s.length} Stufen`); ok(nah(summe, soll, 0.01), `${form}: ${summe} statt ${soll} m2`); ok(s.every((x) => x.punkte.every((p) => Math.abs(p[0]) <= 1.5001 && Math.abs(p[1]) <= 1.0001)), `${form}: ausserhalb`) }
const netz = { ecken: [[0, 0], [4, 0]], kanten: [[[0, 0], [4, 0]]], xs: [0, 4], ys: [0] }; ok(G.einrasten(netz, [0.05, 0.03], 0.2, false).art === 'ecke', 'Ecke'); let e = G.einrasten(netz, [2.004, 0.05], 0.2, false); ok(e.art === 'kante' && e.p[0] === 2 && e.p[1] === 0, 'Kante'); e = G.einrasten(netz, [4.06, 2.337], 0.2, false); ok(e.art === 'achse' && e.p[0] === 4 && e.p[1] === 2.34, 'Flucht'); const d = G.andocken(netz, [[5, 1], [6, 1], [6, 2], [5, 2]], -0.93, 0, 0.2, false); ok(nah(d.dx, -1), 'Andocken')
const h = G.homographie([[0, 0], [100, 0], [90, 80], [5, 90]], [[10, 10], [210, 10], [210, 110], [10, 110]]); const t = (x, y) => { const w = h[6] * x + h[7] * y + h[8]; return [(h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w] }; ok(nah(t(90, 80)[0], 210, 1e-6) && nah(t(5, 90)[1], 110, 1e-6), 'Entzerrung'); ok(nah(G.winkelfest([0, 0], [2, 1.9], false)[0], G.winkelfest([0, 0], [2, 1.9], false)[1]), '45 Grad')
// 185: Netzplan rechnet, Teilmodelle filtern
ok(app.includes('STROM185_IFC') && app.includes("label: 'Netzplan'") && app.includes("label: 'Leitungen'"), 'App-Rahmen 185')
for (const [f2, t2] of [['IfcBereich.tsx', "'netz_platzieren'"], ['Netzplan.tsx', "'netz_verbinden'"], ['Modelle.tsx', "'modell_schieben'"], ['Platzieren.tsx', "'netz_verlegen'"], ['Wandblatt.tsx', 'Aus dem Netzplan'], ['Szene.ts', 'setzeBlass(']]) ok(lies(f2).includes(t2), `${f2}: ${t2}`)
const wo = fs.mkdtempSync(path.join(os.tmpdir(), 't186n-')); const um = (q) => ts.transpileModule(q, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText
fs.writeFileSync(path.join(wo, 'api.mjs'), um(lies('api.ts').replaceAll('import.meta.env.BASE_URL', "'/strom-test/'"))); fs.writeFileSync(path.join(wo, 'netz.mjs'), um(lies('netz.ts')).replace("'./api'", "'./api.mjs'")); const Z = await import(pathToFileURL(path.join(wo, 'netz.mjs')).href); const A = await import(pathToFileURL(path.join(wo, 'api.mjs')).href)
const off = (guid, typ, gewerk = 'EL') => ({ guid, name: guid, typ, objekt: false, gewerk, typguid: null, definition: null, eigenschaften: {}, stromkreis: null }); const kan = (guid, von, nach, eigenschaften = {}) => ({ guid, name: guid, art: 'kabel', gewerk: 'EL', von, nach, von_an: null, nach_an: null, eigenschaften, stromkreis: null }); const ger = (guid, Art, w = {}) => ({ guid, name: guid, art: Art, eigenschaften: { Art, Reihe: 1, Platz: 1, ...w } })
const S0 = { objekt: 'x', version: 1, geschosse: [], raeume: [], koerper: [], einbauten: [{ guid: 'e1', name: 'e1', punkte: null, lage: [0, 0, 0], eigenschaften: { Typ: 'steckdose', Raum: 'WO' }, stromkreis: null, gewerk: 'EL' }], objekte: [], objekttypen: [], stromkreise: [], modelle: [], zuteil: { e1: 'M' }, waende: [], oeffnungen: [], treppen: [], dach: [], bauteile: [], verteiler: [{ guid: 'uv', name: 'uv', geschoss: null, geraete: [ger('fi', 'FI'), ger('f1', 'LS', { Nennstrom_A: 25 })] }], netz: { offen: [off('ha', 'hausanschluss_strom'), off('uv', 'verteiler'), off('d', 'abzweigdose'), off('s', 'steckdose')], klemmen: [{ guid: 'k', name: 'k', plaetze: 2, in: 'd', stromkreis: null }], kanten: [kan('1', 'ha', 'fi'), kan('2', 'fi', 'f1'), kan('3', 'f1', 'k', { Kabel: 'NYM-J 3×1,5' }), kan('4', 'k', 's')], lagen: {} } }
const nz = Z.netzAus(S0); ok(nz.knoten.length === 5 && nz.kanten.length === 4, 'Netz lesen'); ok(Z.zuVerlegen(nz).length === 3, 'Verdrahtung im Verteiler zaehlt nicht als Leitung'); const bi = Z.blattInhalt(S0, nz, 'strom'); ok(bi.offen.length === 1 && bi.offen[0].guid === 'e1', 'zu verbinden'); ok(Z.blattInhalt(S0, nz, 'wasser').knoten.length === 0, 'Wasser leer')
const an = Z.anordnen(bi.knoten, bi.kanten, nz, ['EL', 'PV'], {}); const kk = [...an.values()]; ok(kk.length === 4 && kk.every((q, i) => kk.every((w, j) => i === j || q.x + q.w <= w.x || w.x + w.w <= q.x || q.y + q.h <= w.y || w.y + w.h <= q.y)), 'Anordnung ohne Ueberlappung'); ok(an.get('ha').x < an.get('uv').x && an.get('uv').x < an.get('d').x && an.get('d').x < an.get('s').x, 'von der Quelle zum Verbraucher')
const be = Z.pruefen(S0, nz, 'strom').map((q) => q.text); ok(be.some((q) => q.includes('zu groß')), 'Leitungsschutz'); ok(!be.some((q) => q.includes('kein FI')), 'FI erkannt'); ok(!be.some((q) => q.includes('Hausanschluss')), 'Hausanschluss erkannt'); ok(Z.querschnitt('NYM-J 5×2,5') === 2.5 && Z.querschnitt('NYM-J 3x1,5') === 1.5, 'Querschnitt')
ok(A.auszug(S0, (g) => A.modellVon(S0, g) !== 'M').einbauten.length === 0 && A.auszug(S0, () => true).einbauten.length === 1, 'Teilmodelle filtern')
// 186: Baustaende, Beschriftung, Bohrhilfe, 3D-Formen, Sicherungen
ok(app.includes('STROM186_SICHERUNGEN') && app.includes('object-backup186'), 'App-Rahmen 186'); for (const [f3, t3] of [['IfcBereich.tsx', '<Baustaende'], ['Baustaende.tsx', "'baustand_ausfuehren'"], ['Wandblatt.tsx', 'pruefeBohrung('], ['Objekte.tsx', '<DreiDatei'], ['Verteiler.tsx', '<Beschriftung'], ['Netzplan.tsx', '<Beschriftung'], ['Sicherungen.tsx', 'ausSicherung(']]) ok(lies(f3).includes(t3), `${f3} ohne ${t3}`)
const St = (guid, geplant = false) => ({ guid, name: guid, jahr: null, geplant, notiz: '', neu: 0, weg: 0 }); const S1 = { ...S0, staende: [St('A'), St('B'), St('C'), St('P', true), St('Q', true)], zeiten: { a: { ab: 'A' }, b: { ab: 'B', bis: 'C' }, c: { ab: 'C' }, p: { ab: 'P' }, w: { abbruch: ['P'] }, e1: { ab: 'C' } } }
const gibt = (wann) => { const d = A.daIn(S1, wann); return ['a', 'b', 'c', 'p', 'w', 'x'].filter(d).join('') }; for (const [w, soll] of [['', 'acwx'], ['A', 'awx'], ['B', 'abwx'], ['C', 'acwx'], ['P', 'acpx'], ['Q', 'acwx']]) ok(gibt(w) === soll, `Baustand ${w}: ${gibt(w)} statt ${soll}`)
ok(A.davor(S1, 'P') === '' && A.davor(S1, 'A') === null && A.davor(S1, '') === 'B' && A.davor(S1, 'B') === 'A', 'Vergleichsstand'); ok(A.imStand(S1, 'A').einbauten.length === 0 && A.imStand(S1, '').einbauten.length === 1 && A.imStand({ ...S1, zeiten: {} }, 'A').einbauten.length === 1, 'Sicht im Baustand')
const lade = async (name, mehr = (q) => q) => { fs.writeFileSync(path.join(wo, `${name}.mjs`), mehr(um(lies(`${name}.ts`)).replace(/from '\.\/(\w+)'/g, "from './$1.mjs'"))); return import(pathToFileURL(path.join(wo, `${name}.mjs`)).href) }; await lade('geo')
const D = await lade('beschriftung'); const messen = (x) => x.length * 0.58; for (const text of ['Licht', '07 Waschmaschine und Trockner im Keller', 'Donaudampfschifffahrtsgesellschaft', '']) for (const [b, h2] of [[16, 9], [30, 5], [16, 3]]) { const r = D.einpassen(text, b, h2, messen); ok(r.gr >= 1.19 && r.zeilen.length * r.gr * 1.14 <= h2 + 1.3 && r.zeilen.every((z) => messen(z) * r.gr <= b + 1e-6 || z.endsWith('…')), `Text passt nicht: ${text} ${b}x${h2} ${JSON.stringify(r)}`) }
const G1 = (guid, Art, Reihe, Platz, Breite_TE, mehr = {}) => ({ guid, name: guid, art: Art, eigenschaften: { Art, Reihe, Platz, Breite_TE, ...mehr } }); const V1 = { guid: 'V', name: 'HV <1>', geschoss: 'KG', geraete: [G1('fi', 'FI', 1, 1, 4, { Nennstrom_A: 40, Fehlerstrom_mA: 30 }), G1('l1', 'LS', 1, 5, 1, { Kennlinie: 'B', Nennstrom_A: 16 }), G1('l2', 'LS', 2, 12, 3, { Kennlinie: 'C', Nennstrom_A: 10, Beschriftung: 'Pumpe & Co' })] }
const S2 = { ...S0, einbauten: [], verteiler: [V1], stromkreise: [{ guid: 'k', name: '01 Herd', eigenschaften: {}, bauteile: [], schutz: 'l1' }], netz: { offen: [], klemmen: [], lagen: {}, kanten: [kan('q', 'fi', 'l1')] } }; const F = D.felder(S2, V1); ok(F.length === 2 && F.every((r) => r.reduce((x, q) => x + q.te, 0) === 12), 'Reihen ergeben 12 Plaetze'); ok(F[0][1].text === '01 Herd' && F[0][1].fi === 'fi' && F[1].at(-1).text === 'Pumpe & Co' && F[1].at(-1).fi === null, 'Felder'); const [sv] = D.streifen([{ name: V1.name, reihen: F }], D.MASS, messen); ok(sv.includes('width="297mm"') && sv.includes('width="210" height="14"') && sv.includes('&amp;') && !sv.includes('HV <1>'), 'Streifen in echter Groesse'); ok(D.belegungsplan(S2, V1).map((z) => `${z.platz} ${z.fi}`).join() === '1.1 ,1.5 1.1,2.12 ', 'Belegungsplan')
const Bo = await lade('bohren'); const wand = (code, links, rechts, normale) => ({ code, seite: 'N', links, rechts, laenge: 4, normale, profil: [[0, 0], [4, 0], [4, 2.5], [0, 2.5]], oeffnungen: code === 'R-N' ? [{ guid: 't', u0: 3, u1: 3.8, h0: 0, h1: 2 }] : [] }); const raum = (code, waende, umriss, fertig = []) => ({ guid: code, code, name: code === 'R' ? 'Zimmer' : 'Flur', geschoss: 'EG', z0: 0, hoehe: 2.5, umriss, waende, fertig, flaeche: 1, treppe: false })
const R1 = raum('R', [wand('R-N', [4, 0], [0, 0], [0, -1])], [[0, 0], [4, 0], [4, 4], [0, 4]]); const R2 = raum('F', [wand('F-S', [0, -0.12], [4, -0.12], [0, 1])], [[0, -3], [4, -3], [4, -0.12], [0, -0.12]]); const eb = (guid, ort, raumc, u, h, x, y) => ({ guid, name: guid, punkte: null, seite: 'N', lage: [x, y, h], eigenschaften: { Typ: 'steckdose', Ort: ort, Raum: raumc, Abstand_links: u, Hoehe: h, Breite: 0.08, Hoch: 0.08 }, stromkreis: null, gewerk: 'EL' }); const lt = (guid, punkte, Herkunft = 'gemessen') => ({ guid, name: guid, punkte, seite: null, lage: punkte[0], eigenschaften: { Typ: 'kabel', Herkunft }, stromkreis: null, gewerk: 'EL' })
const U0 = 4 - 0; const S3 = { ...S0, raeume: [R1, R2], waende: [{ guid: 'w', name: 'w', geschoss: 'EG', umriss: [[0, -0.12], [4, -0.12], [4, 0], [0, 0]], laengs: 'x', dicke: 0.12, laenge: 4, hoehe: 2.5, fest: false, aussen: [], oeffnungen: [] }], oeffnungen: [{ guid: 't', art: 'tuer', name: 'T' }], einbauten: [eb('Dose', 'R-N', 'R', 1, 0.3, U0 - 1, 0), eb('Drueben', 'F-S', 'F', 2, 1.2, 2, -0.12), lt('Kabel', [[2.4, -0.03, 0.8], [2.4, -0.03, 2.2]]), lt('Fern', [[1, 3, 0], [1, 3, 2]])] }
const La = Bo.wandlage(S3, R1, R1.waende[0]); const P = (u, h2, tief = 0.05) => Bo.pruefeBohrung(La, u, h2, tief, 0.008); ok(nah(La.dicke(2), 0.12, 0.011), `Wanddicke ${La.dicke(2)}`); ok(La.gefahren.length === 3, `Gefahren ${La.gefahren.map((q) => q.guid)}`); ok(P(1.62, 1.5).stufe === 'rot' && P(1.72, 1.5).stufe === 'gelb', 'Abstand zum Kabel'); ok(P(1, 1.5).stufe === 'gelb' && P(1, 1.5).gruende[0].text.startsWith('Senkrecht'), 'ueber der Dose'); ok(P(3.4, 1).stufe === 'rot', 'Tuer'); ok(P(2.4, 0.3).stufe === 'gelb', 'Installationszone'); ok(P(2.4, 1.5).stufe === 'frei' && P(2.4, 1.5, 0.2).durch, 'freie Stelle, durchbohrt'); ok(P(2, 1.2, 0.03).stufe !== 'rot' && P(2, 1.2, 0.11).stufe === 'rot', 'Dose auf der anderen Seite'); const aw = Bo.ausweichen(La, 1.62, 1.5, 0.05, 0.008); ok(aw && P(aw.u, aw.h).stufe === 'frei', 'Ausweichstelle')
const Dd = await lade('dreidatei', (q) => q.replace(/^import .*three.*$/gm, '')); const far = []; for (let i = 0; i < 4000; i += 1) far.push(i % 256, (i * 7) % 256, (i * 13) % 256, 0); const pa = Dd.palette(far); ok(pa.farben.length <= Dd.MAX_FARBEN && pa.farbe.length === 4000 && Math.max(...pa.farbe) < pa.farben.length, 'Farben zusammenfassen'); const pos = []; const idx = []; for (let i = 0; i <= 100; i += 1) for (let j = 0; j <= 100; j += 1) pos.push(i * 10, j * 10, Math.round(50 * Math.sin(i / 9))); for (let i = 0; i < 100; i += 1) for (let j = 0; j < 100; j += 1) { const q = i * 101 + j; idx.push(q, q + 101, q + 1, q + 1, q + 101, q + 102) } const ra = Dd.raster(idx, pos, new Array(10201).fill(0), 2000, 1000); ok(ra.I.length / 3 <= 2000 && ra.I.length / 3 > 600 && ra.I.every((q) => q < ra.F.length), `Raster ${ra.I.length / 3}`)
// 189: Navigationswuerfel und Hinweise
ok(app.includes("import './features/ifc/tipp' // STROM189_TIPP") && app.includes('viewTipps189[mode.id]'), 'App-Rahmen 189'); ok(lies('Viewer3D.tsx').includes('<Wuerfel ') && lies('Szene.ts').includes('drehen(w: Drehung)') && lies('tipp.ts').includes('tippStarten()'), 'Wuerfel und Hinweise eingebaut')
const wq = lies('Wuerfel.tsx'); const teil189 = wq.slice(wq.indexOf('type Flaeche'), wq.indexOf('const RAND')).replaceAll('Punkt3', 'number[]'); fs.writeFileSync(path.join(wo, 'wuerfel.mjs'), um(teil189)); const Wu = await import(pathToFileURL(path.join(wo, 'wuerfel.mjs')).href)
const felder = new Map(); for (const f9 of Object.keys(Wu.FLAECHEN)) for (const x of [-1, 0, 1]) for (const y of [-1, 0, 1]) { const d = Wu.feldrichtung(f9, x, y); ok(d.filter(Boolean).length === 1 + Math.abs(x) + Math.abs(y), `Feld ${f9} ${x} ${y}: ${d}`); felder.set(d.join(), (felder.get(d.join()) ?? 0) + 1) }
ok(felder.size === 26 && [...felder].every(([d, z]) => d.split(',').filter((q) => q !== '0').length === z), `Felder ${felder.size}`)
const css = lies('ifc.css'); for (const [f9, [r9, u9, n9]] of Object.entries(Wu.FLAECHEN)) { const m = css.match(new RegExp(`\\.ifc-wuerfel \\.${f9} \\{ transform: matrix3d\\(([^)]*)\\)`)); const v = m[1].split(',').map(Number); ok([r9, u9, n9].every((a, i) => a.every((q, k) => q === v[i * 4 + k])) && n9.every((q, k) => q * 32 === v[12 + k]), `Matrix ${f9} passt nicht zur Blickrichtung`) }
console.log(`PASS 189: ${n} Pruefungen, ${befehle.size} Befehle`)
STROM189_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_189.md" <<'STROM189_DOC'
# Update 189: Navigationswürfel, Parallelprojektion, Hinweise an allen Icons

- **Würfel** (3D Haus, oben rechts), nach dem Vorbild von Fusion: Flächen, 12 Kanten (45°) und 8 Ecken anklicken. Ziehen am Würfel dreht das Haus. Vier Pfeile drehen um 90° nach links, rechts, oben und unten. Zwei gebogene Pfeile rollen das Bild um 90°, sichtbar nur bei gerader Ansicht. Das Haus-Symbol führt zur Ausgangsansicht, Rechtsklick öffnet „Blick“.
- **Perspektive / Parallel** direkt unter dem Würfel (Taste O). Die Wahl bleibt nach dem Neuladen und beim Wechsel der Rubrik erhalten. Bisher ging sie beim Wechsel verloren.
- **Hinweise beim Überfahren mit der Maus** an allen Icons der App, nach 0,3 Sekunden und einheitlich gestaltet (`features/ifc/tipp.ts`). Quelle bleibt `title` oder `aria-label`.

Setzt mindestens Update 181 voraus. 182b bis 186 sind enthalten. Der IFC-Dienst bleibt auf Stand 186. Nur Testumgebung /strom-test/, /strom/ bleibt unverändert.
STROM189_DOC
log "3) Quelltext patchen (IFC als Grundlage) ..."
python3 -m py_compile "$RESOURCE_DIR/patch189.py" >>"$DIAG_LOG" 2>&1 || fail "189 Python patch syntax error"
PYTHONDONTWRITEBYTECODE=1 STROM189_ROOT="$WORK_DIR" STROM189_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch189.py" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "189 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, IFC-Bereich 186 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM189_SOURCE="$WORK_DIR/frontend/src" STROM189_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test189.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "189 Regression IFC-Bereich fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "189 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 189' "$DIAG_LOG" | tail -n 15 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch189.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_189.md" "$WORK_DIR/docs/STROM_UPDATE_189.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "189 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "189 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "189 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "189 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "189 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "189 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "189 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "189 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "189 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "189 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "189 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "189 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in $(cd "$quelle" && ls ./*.py | grep -v /test_) requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "189 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "189 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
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
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "189 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"186"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; if [ -d "$IFC_OPT/app.alt" ]; then run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app" "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app.alt" "$IFC_OPT/app"; run_sudo systemctl restart strom-ifc.service >>"$DIAG_LOG" 2>&1 || true; log "      voriger Dienst wieder eingesetzt"; fi; fail "189 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then
    if run_sudo grep -Fq 'client_max_body_size 32m;' "$NGINX_SNIPPET"; then
      local vorher="$BACKUP_BASE/nginx_strom-test-locations_vor189_$(date +%Y%m%d-%H%M%S).conf"; run_sudo cp -a "$NGINX_SNIPPET" "$vorher"
      run_sudo sed -i '/strom-test\/ifc-api/,/^}/s/client_max_body_size 32m;/client_max_body_size 200m;/' "$NGINX_SNIPPET"
      if run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then log "      Dateigroesse auf 200 MB angehoben, Sicherung: $vorher"; else run_sudo cp -a "$vorher" "$NGINX_SNIPPET"; run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true; log "      schon vorhanden (Dateigroesse bleibt bei 32 MB)"; fi
    else log "      schon vorhanden"; fi
  else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor189_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "189 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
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
    client_max_body_size 200m;
}
NGINX182
    if ! run_sudo nginx -t >>"$DIAG_LOG" 2>&1 || ! run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then
      run_sudo cp -a "$sicherung" "$NGINX_SNIPPET"; run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true
      fail "189 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
    fi
    log "      eingetragen, Sicherung: $sicherung"
  fi
  sleep 1
  if curl -fsS --noproxy '*' --max-time 8 -k --resolve home.moja.de:443:127.0.0.1 "https://home.moja.de/strom-test/ifc-api/gesund" 2>/dev/null | grep -q '"186"'; then log "PASS: Dienst ist ueber /strom-test/ifc-api/ erreichbar."; else log "HINWEIS: Die Adresse https://home.moja.de/strom-test/ifc-api/gesund liess sich vom Pi aus nicht pruefen. Bitte im Browser oeffnen; dort muss \"ok\": true stehen."; fi
}
# ----- 186: taegliche Datensicherung auf dem Pi. Fehler hier brechen das Update nicht ab, werden aber deutlich gemeldet. -----
sicherung186() {
  local skript="${SICHER_SKRIPT:-/usr/local/sbin/strom-sicherung}" units="${SICHER_UNITS:-/etc/systemd/system}"
  run_sudo tee "$skript.neu" >/dev/null <<'SICHERN186' || { log "HINWEIS: Sicherungsskript nicht angelegt"; return 1; }
#!/usr/bin/env bash
# Stromnetze: taegliche Sicherung. Hausmodelle als ZIP (Dienst strom-ifc) und die Datenbank.
# Einstellungen (freiwillig) in /etc/strom/sicherung.conf, zum Beispiel:  ZWEITZIEL=/mnt/usb/strom
# Die Datenbank-Dateien enthalten Nutzerkonten. Sie sind nur fuer root lesbar und gehoeren nicht in Webordner.
set -u; umask 077; export LC_ALL=C.UTF-8
OPT=/opt/strom-ifc; DATEN=/var/lib/strom-ifc; ZIEL=/var/backups/strom; ZWEITZIEL=""; BEHALTEN_DB=14; BEHALTEN_ZIP=40; ENVDATEI=/etc/strom/strom.env
if [ -r "${SICHERUNG_CONF:-/etc/strom/sicherung.conf}" ]; then . "${SICHERUNG_CONF:-/etc/strom/sicherung.conf}"; fi
fehler=0; melde() { echo "$*"; }; schief() { echo "FEHLER: $*" >&2; fehler=1; }
install -d -m 0700 "$ZIEL" || { schief "Ordner $ZIEL fehlt"; exit 1; }
# 1) Hausmodelle: der Dienstnutzer packt, hier wird nur kopiert
if runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$OPT/venv/bin/python" "$OPT/app/sicherung.py" auto "$DATEN"; then
  neu="$(find "$DATEN/sicherungen" -maxdepth 1 -type f -name 'auto_*.zip' 2>/dev/null | sort | tail -n 1)"
  if [ -n "$neu" ] && [ ! -f "$ZIEL/$(basename "$neu")" ]; then
    if cp "$neu" "$ZIEL/.neu.zip" && mv "$ZIEL/.neu.zip" "$ZIEL/$(basename "$neu")"; then melde "Hausmodelle: $ZIEL/$(basename "$neu")"; else rm -f "$ZIEL/.neu.zip"; schief "Hausmodelle nicht kopiert"; fi
  fi
else schief "Hausmodelle nicht gesichert"; fi
# 2) Datenbank mit Nutzern, Objekten und bisherigen Zeichnungen
db="$(sed -n 's/^DATABASE_URL=.*\/\([A-Za-z0-9_]*\)\(?.*\)\{0,1\}$/\1/p' "$ENVDATEI" 2>/dev/null | head -n 1)"; case "$db" in ''|*[!A-Za-z0-9_]*) db=strom;; esac
if command -v pg_dump >/dev/null 2>&1; then
  datei="$ZIEL/db_$(date +%Y%m%d-%H%M%S).pgcustom"
  if ( cd / && runuser -u postgres -- pg_dump -Fc "$db" ) >"$ZIEL/.neu.pg" && [ -s "$ZIEL/.neu.pg" ]; then mv "$ZIEL/.neu.pg" "$datei"; melde "Datenbank: $datei ($(stat -c %s "$datei") Byte)"; else rm -f "$ZIEL/.neu.pg"; schief "Datenbank nicht gesichert"; fi
else schief "pg_dump fehlt"; fi
# 3) Aufraeumen: nur eigene Dateien, nur wenn eben alles geklappt hat
if [ "$fehler" = 0 ]; then
  find "$ZIEL" -maxdepth 1 -type f -name 'db_*.pgcustom' | sort -r | tail -n +"$((BEHALTEN_DB + 1))" | while IFS= read -r x; do rm -f -- "$x"; done
  find "$ZIEL" -maxdepth 1 -type f -name 'auto_*.zip' | sort -r | tail -n +"$((BEHALTEN_ZIP + 1))" | while IFS= read -r x; do rm -f -- "$x"; done
fi
# 4) Zweites Ziel, etwa ein USB-Stick oder eine Netzwerkplatte. Es muss schon eingehaengt sein.
if [ -n "$ZWEITZIEL" ]; then
  if [ -d "$ZWEITZIEL" ] && [ "$(stat -c %d "$ZWEITZIEL")" != "$(stat -c %d "$ZIEL")" ]; then
    if rsync -rt --include='auto_*.zip' --include='db_*.pgcustom' --exclude='*' "$ZIEL/" "$ZWEITZIEL/"; then melde "Kopie: $ZWEITZIEL"; else schief "Kopie nach $ZWEITZIEL fehlgeschlagen"; fi
  else schief "$ZWEITZIEL ist nicht eingehaengt oder liegt auf derselben Platte"; fi
fi
exit "$fehler"
SICHERN186
  run_sudo sed -i "s#^OPT=/opt/strom-ifc; DATEN=/var/lib/strom-ifc;#OPT=$IFC_OPT; DATEN=$IFC_DATEN;#" "$skript.neu"
  run_sudo bash -n "$skript.neu" 2>>"$DIAG_LOG" || { log "HINWEIS: Sicherungsskript fehlerhaft"; run_sudo rm -f "$skript.neu"; return 1; }
  { run_sudo chown root:root "$skript.neu" && run_sudo chmod 0700 "$skript.neu" && run_sudo mv "$skript.neu" "$skript"; } >>"$DIAG_LOG" 2>&1 || { log "HINWEIS: Sicherungsskript nicht eingesetzt"; return 1; }
  run_sudo tee "$units/strom-sicherung.service" >/dev/null <<EINHEIT186
[Unit]
Description=Stromnetze: Hausmodelle und Datenbank sichern
After=postgresql.service strom-ifc.service

[Service]
Type=oneshot
ExecStart=$skript
Nice=10
IOSchedulingClass=idle
TimeoutStartSec=30min
EINHEIT186
  run_sudo tee "$units/strom-sicherung.timer" >/dev/null <<'WECKER186'
[Unit]
Description=Stromnetze: jede Nacht sichern

[Timer]
OnCalendar=*-*-* 03:17:00
Persistent=true

[Install]
WantedBy=timers.target
WECKER186
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable --now strom-sicherung.timer; } >>"$DIAG_LOG" 2>&1 || { log "HINWEIS: Zeitplan strom-sicherung.timer startet nicht"; return 1; }
  if run_sudo "$skript" 2>&1 | tee -a "$DIAG_LOG" | sed 's/^/      /'; then log "      taeglich um 3:17 Uhr, Ablage /var/backups/strom"; else log "HINWEIS: Die erste Sicherung ist nicht vollstaendig gelungen, siehe Meldung oben."; return 1; fi
}
if [ "${PATCH_ONLY:-0}" != "1" ]; then
  log "7) IFC-Dienst einrichten ..."
  ifc_dienst182
  log "   f) Taegliche Datensicherung"
  SICHERUNG186=1; if ! sicherung186; then SICHERUNG186=0; fi
fi
log "8) Synchronize verified source into Stage ..."
rsync -a --delete --exclude='frontend/node_modules' --exclude='frontend/dist' --exclude='.git' \
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "189 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "189 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "189 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "189 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 189 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Bitte die Seite im Browser neu laden."
if [ "${SICHERUNG186:-1}" = "0" ]; then log "ACHTUNG: Die App laeuft, aber die taegliche Sicherung ist noch nicht in Ordnung (siehe HINWEIS unter 7f)."; fi
