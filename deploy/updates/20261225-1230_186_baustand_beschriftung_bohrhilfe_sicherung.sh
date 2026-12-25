#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261225-1230_186_baustand_beschriftung_bohrhilfe_sicherung"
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
COMMIT_MESSAGE="Update 186: building phases, board labels, drill helper, 3D file import, backups"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="4d0cd5c4f389f3c6438750903846a271825cad0f3a67b8800f2228bc3dcbff34"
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
  echo "2) Update 186 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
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

  echo "1.3) Update 186 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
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
    fail "186 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 186: Baustaende, Beschriftung, Bohrhilfe, 3D-Dateien, Sicherung ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM186_SICHERUNGEN' "$STAGE_DIR/frontend/src/App.tsx" 2>/dev/null; then
  fail "186 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/types.ts frontend/src/components/iconSet169.ts frontend/src/building/stairTreads181.ts; do
  [ -s "$STAGE_DIR/$file" ] || fail "186 setzt mindestens Update 181 voraus; nichts veraendert (es fehlt $file)"
done
if grep -Fq 'STROM185_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 185"; elif grep -Fq 'STROM184_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 184 (185 ist enthalten)"; elif grep -Fq 'STROM182_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 182b oder 183 (184 und 185 sind enthalten)"; else log "Ausgangsstand: 181 (182b bis 185 sind enthalten)"; fi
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
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "186 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "186 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch186.py" <<'STROM182_PATCH'
#!/usr/bin/env python3
"""Update 186: Baustaende, Beschriftung, Bohrhilfe, 3D-Dateien, Sicherung. Ausgangsstand 181 bis 185."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM186_ROOT']); res = pathlib.Path(os.environ['STROM186_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app, patch185app, patch186app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee', '184': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414', '185': '713d3b7774e0c0f84e622b3d317810969284e08d791c14eb6a13930c5569f5bc'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77', '184': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe', '185': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '184': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe', '185': 'a1f01cd014c5be0bf154eedcee9bd54140c9ab34cd88f0dc94975843f2d25cc5'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('185', '184', '182', '181') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'186: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
if stand in ('181', '182'): patch184app.anwenden(src)
if stand != '185': patch185app.anwenden(src)
patch186app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': 'e574d31137b3cef97bc6d85f21a646ef4a9123f122cdaa931b7184ae0e2aef90', 'types.ts': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', 'components/iconSet169.ts': 'b057d63f17d9a2191125f8c6d4952413fc73f04ab57c8c2d1184bb76d035284d'}
if ende != soll: raise RuntimeError(f'186: Ergebnis weicht ab: {ende}')
print('186: Quelltext angepasst, Ausgangsstand', stand)
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
i2a0zHhrqQjs49dYrDkvTl5E/nXCyn9OGYRGni00whjCrmoGZ67bYZdu3CrcI/q/TG2IE9ZpzVbrjou7plCTnQOyGSvDCmCXKCd3
HvvajrGcDdx/lCU2LFrgkefuaA7AdddUG+WGM8cSYfrhQQu37fv1djcXSS4tBvrwmynmvdakFAZHLJtTWpXk5If7Z1N6+84DOPjY
z330wBfu82CvlRcizva73EHYB3AGoYHhQuscednIRk36bb2oQ2YS9APSWcU9+rr3Afbi182w9O54GPTJ0ayLfDeuyeJOpzXoWNPn
vIDhwi8V4TzfzQPwaNFC6htjEmRiqD9/y+RZyAiqJ3dnvc7IBwatbWYoSjmx6PrrS3GdpxGpZ5v98ekPPw1M+SI9LVZ7RaZ7AyvH
D1DLHFx6tDDYbpXLM3TypgsP1a+kpjXgK5BeDgDzOadqo/pThfiPR92WABimRlYugU1LGytIw73aB/A6YRDR1Znp1o5v1YzpevFN
Gj4C/fKswFFoHYEG0AMAJZtMXN7Gnmt43bMkMkyJlQ29O9hPLJnW6I5hkWQzEjyhFONmV5M4FlKrQhBB3tm28Hfgy2a9OfnAtOKW
mjMMmf9b+biKpDxcW6cZGSGHyjXGG6venvHZkqzzqDMQn6voNxGmwxEXKXCLbe4INXJkuBOHSYobTb8Rt84h/PvN/hXcoRa5LeV8
udkeeQ7ArGqokk2HgTFK1zZ3f5+oCqWBqzfRBL2Qdo1V0Juhc8lEF1EabE0Tym3IDw3QplQEBazBqz80s+wslnpx+B0yS7sPLart
OeUcYnQbwEyWoVjdJiTvQnzz/+XEwnul/Fu7yZrfPZQGSSTz3JiGumQM7iDxIOjKrpk7rIyqF9cwpuMntQBn0zb76lhXOhVL5mhY
TDTuFMMZgG9a6pWSr5IV4Xlec6mmFg0zp7YzC2USVtB1bjYhdSRI2bJb+tH13nW1RHxs78Qcc6gz3p3A47X3TE2rhWvBTfav9zZw
6rv97kahle5TYVbmi11rFLbwlwE2O6fH5YStwOaudVZiBX1vIv4l5xXCA8e68/b5LeRt/ocbzz+nD0MshifbfiUxI5uVlTDe1qhT
d5sD6EHuUaYmyEZ59bkFEDPAEsvGuzuN8Gr1ZOXAC19ATrYTvkt+tH1S0eegmuJAcLuEw3skU4oXibEcI29HctEviGOpRgyzvcnb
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
AgAAAAAEWVo=
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "186 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == 'c2d964678d118647f908c673f9f1057bcbf2a2217deb658cabad0932aace9754'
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
cat > "$RESOURCE_DIR/test186.mjs" <<'STROM186_TEST'
// Update 186: Jeder Befehl der Oberflaeche muss im Dienst existieren; Geometrie fuer Blueprint, Treppen, Einrasten, Entzerrung
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
const src = process.env.STROM186_SOURCE; const ts = createRequire(path.join(process.env.STROM186_MODULES, 'x.js'))('typescript'); let n = 0
const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 186:', t); process.exit(1) } }; const nah = (a, b, e = 1e-6) => Math.abs(a - b) < e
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
console.log(`PASS 186: ${n} Pruefungen, ${befehle.size} Befehle`)
STROM186_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_186.md" <<'STROM186_DOC'
# Update 186: Baustände, Beschriftung, Bohrhilfe, 3D-Dateien, Datensicherung

- **Baustand** (Knopf oben): das Haus früher, heute und nach einem geplanten Umbau, in allen Rubriken. Bisherige Stände entstehen aus den Angaben zur Herkunft. In einem geplanten Stand lassen sich Wände, Türen und Einrichtung abbrechen, neue Wände zeichnen und Teile versetzen, ohne das heutige Haus zu ändern. „Unterschied“ färbt neu rot und Abbruch gelb. „Umbau ist fertig“ macht daraus das heutige Haus. Jeder Stand geht als eigenes IFC hinaus.
- **Beschriften** (Leitungen, Sicherungen und Stromkreise; Netzplan, Verteiler): Streifen in echter Größe und Belegungsplan, zum Drucken, als PDF oder SVG.
- **Bohren** (Wanddetail): zeigt zu einer Stelle Leitungen und Auslässe in und hinter der Wand, Installationszonen nach DIN 18015-3 und die nächste Stelle ohne Eintrag.
- **3D-Datei laden** (Objekte, Neu platzieren): GLB, glTF, OBJ und STL mit Vorschau, Einheit, Drehung und Vereinfachung.
- **Sicherungen** (Nutzer & Objekt): alle Projekte in eine Datei, auf dem Server ablegen, hochladen und zurückholen. Zurückgeholtes kommt immer als neues Objekt.
- Auf dem Pi: `strom-sicherung.timer` sichert jede Nacht um 3:17 Uhr Hausmodelle und Datenbank nach `/var/backups/strom`. Ein zweites Ziel lässt sich in `/etc/strom/sicherung.conf` eintragen (`ZWEITZIEL=/mnt/usb/strom`).

Setzt mindestens Update 181 voraus. 182b bis 185 sind enthalten. Nur Testumgebung /strom-test/, /strom/ bleibt unverändert.
STROM186_DOC
log "3) Quelltext patchen (IFC als Grundlage) ..."
python3 -m py_compile "$RESOURCE_DIR/patch186.py" >>"$DIAG_LOG" 2>&1 || fail "186 Python patch syntax error"
PYTHONDONTWRITEBYTECODE=1 STROM186_ROOT="$WORK_DIR" STROM186_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch186.py" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "186 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, IFC-Bereich 186 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM186_SOURCE="$WORK_DIR/frontend/src" STROM186_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test186.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "186 Regression IFC-Bereich fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "186 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 186' "$DIAG_LOG" | tail -n 15 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch186.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_186.md" "$WORK_DIR/docs/STROM_UPDATE_186.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "186 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "186 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "186 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "186 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "186 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "186 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "186 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "186 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "186 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "186 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "186 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "186 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in $(cd "$quelle" && ls ./*.py | grep -v /test_) requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "186 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "186 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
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
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "186 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"186"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; if [ -d "$IFC_OPT/app.alt" ]; then run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app" "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app.alt" "$IFC_OPT/app"; run_sudo systemctl restart strom-ifc.service >>"$DIAG_LOG" 2>&1 || true; log "      voriger Dienst wieder eingesetzt"; fi; fail "186 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then
    if run_sudo grep -Fq 'client_max_body_size 32m;' "$NGINX_SNIPPET"; then
      local vorher="$BACKUP_BASE/nginx_strom-test-locations_vor186_$(date +%Y%m%d-%H%M%S).conf"; run_sudo cp -a "$NGINX_SNIPPET" "$vorher"
      run_sudo sed -i '/strom-test\/ifc-api/,/^}/s/client_max_body_size 32m;/client_max_body_size 200m;/' "$NGINX_SNIPPET"
      if run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then log "      Dateigroesse auf 200 MB angehoben, Sicherung: $vorher"; else run_sudo cp -a "$vorher" "$NGINX_SNIPPET"; run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true; log "      schon vorhanden (Dateigroesse bleibt bei 32 MB)"; fi
    else log "      schon vorhanden"; fi
  else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor186_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "186 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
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
      fail "186 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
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
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "186 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "186 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "186 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "186 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 186 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Bitte die Seite im Browser neu laden."
if [ "${SICHERUNG186:-1}" = "0" ]; then log "ACHTUNG: Die App laeuft, aber die taegliche Sicherung ist noch nicht in Ordnung (siehe HINWEIS unter 7f)."; fi
