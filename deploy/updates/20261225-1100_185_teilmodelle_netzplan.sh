#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261225-1100_185_teilmodelle_netzplan"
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
COMMIT_MESSAGE="Update 185: partial models (house, furniture), schematic linked to IFC, furniture catalogue"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="c4aa1a3963fec5236281c1e6a54200f179ea4525fca8f16286ee105b07ac8085"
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
  echo "2) Update 185 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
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

  echo "1.3) Update 185 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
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
    fail "185 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 185: Teilmodelle, Netzplan, Einrichtung ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM185_IFC' "$STAGE_DIR/frontend/src/App.tsx" 2>/dev/null; then
  fail "185 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/types.ts frontend/src/components/iconSet169.ts frontend/src/building/stairTreads181.ts; do
  [ -s "$STAGE_DIR/$file" ] || fail "185 setzt mindestens Update 181 voraus; nichts veraendert (es fehlt $file)"
done
if grep -Fq 'STROM184_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 184"; elif grep -Fq 'STROM182_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 182b oder 183 (184 ist enthalten)"; else log "Ausgangsstand: 181 (182b bis 184 sind enthalten)"; fi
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
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "185 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "185 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch185.py" <<'STROM182_PATCH'
#!/usr/bin/env python3
"""Update 185: Teilmodelle, Netzplan, Einrichtung. Ausgangsstand 181, 182b, 183 oder 184."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM185_ROOT']); res = pathlib.Path(os.environ['STROM185_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app, patch185app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee', '184': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77', '184': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '184': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('184', '182', '181') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'185: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
if stand != '184': patch184app.anwenden(src)
patch185app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': '713d3b7774e0c0f84e622b3d317810969284e08d791c14eb6a13930c5569f5bc', 'types.ts': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', 'components/iconSet169.ts': 'a1f01cd014c5be0bf154eedcee9bd54140c9ab34cd88f0dc94975843f2d25cc5'}
if ende != soll: raise RuntimeError(f'185: Ergebnis weicht ab: {ende}')
print('185: Quelltext angepasst, Ausgangsstand', stand)
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "185 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == '7c0ec40f25b49720122e4ca087815e2defc9a38b057e3d947cbf04da39afc229'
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
cat > "$RESOURCE_DIR/test185.mjs" <<'STROM185_TEST'
// Update 185: Jeder Befehl der Oberflaeche muss im Dienst existieren; Geometrie fuer Blueprint, Treppen, Einrasten, Entzerrung
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
const src = process.env.STROM185_SOURCE; const ts = createRequire(path.join(process.env.STROM185_MODULES, 'x.js'))('typescript'); let n = 0
const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 185:', t); process.exit(1) } }; const nah = (a, b, e = 1e-6) => Math.abs(a - b) < e
const ordner = path.join(src, 'features/ifc'); const dienst = path.join(src, '../../ifc_dienst'); const lies = (f) => fs.readFileSync(path.join(ordner, f), 'utf8')
const dateien = fs.readdirSync(ordner).filter((f) => /\.tsx?$/.test(f)); const python = fs.readdirSync(dienst).filter((f) => f.endsWith('.py')).map((f) => fs.readFileSync(path.join(dienst, f), 'utf8')).join('\n')
const befehle = new Set(dateien.flatMap((f) => [...lies(f).matchAll(/befehl: '([a-z_]+)'/g)].map((m) => m[1]))); for (const b of befehle) ok(python.includes(`def ${b}(s, b)`), `Dienst kennt ${b} nicht`); ok(befehle.size > 40, `nur ${befehle.size} Befehle gefunden`)
for (const [f, t] of [['IfcBereich.tsx', 'useUebergang('], ['Blueprint.tsx', "'aussenwand_anlegen'"], ['Wandblatt.tsx', "'foto_aendern'"], ['Objekte.tsx', "'objekttyp_aendern'"], ['Verbinden.tsx', "'verbinden'"], ['Punkte.tsx', "'punkt_anlegen'"], ['Szene.ts', 'poseOben('], ['flug.ts', 'ein: 750, flug: 2500, zurueck: 1250, aus: 375']]) ok(lies(f).includes(t), `${f}: ${t}`)
const app = fs.readFileSync(path.join(src, 'App.tsx'), 'utf8'); ok(app.includes('STROM184_IFC') && app.includes("label: 'Objekte'") && app.includes('modellstand('), 'App-Rahmen 184')
const js = ts.transpileModule(lies('geo.ts'), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText; const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 't185-')), 'geo.mjs'); fs.writeFileSync(f, js); const G = await import(pathToFileURL(f).href)
for (const dreh of [0, Math.PI / 2, Math.PI, 1.5 * Math.PI]) { const l = { cx: 3, cy: -2, s: 47, w: 900, h: 600, dreh }; const p = G.zuBild(l, [7.25, 1.5]); const q = G.zuModell(l, p[0], p[1]); ok(nah(q[0], 7.25) && nah(q[1], 1.5), `Bild und Modell bei ${dreh}`); const m = /matrix\((.*)\)/.exec(G.matrix(l))[1].split(' ').map(Number); ok(nah(m[0] * 7.25 + m[2] * 1.5 + m[4], p[0], 1e-6) && nah(m[1] * 7.25 + m[3] * 1.5 + m[5], p[1], 1e-6), 'Matrix') }
for (const form of ['gerade', 'viertel', 'halb', 'podest', 'halbpodest']) for (const spiegeln of [false, true]) { const s = G.treppenstufen({ form, breite: 2, tiefe: 3, lauf: 0.9, steigungen: 15, wendel: 3, spiegeln, dreh: 90 }, 0, 0); const summe = s.reduce((a, x) => a + G.flaeche(x.punkte), 0); const soll = form === 'gerade' ? 6 : form === 'viertel' || form === 'podest' ? 3 * 0.9 + 1.1 * 0.9 : 6 - 0.2 * 2.1; ok(s.length === 14, `${form}: ${s.length} Stufen`); ok(nah(summe, soll, 0.01), `${form}: ${summe} statt ${soll} m2`); ok(s.every((x) => x.punkte.every((p) => Math.abs(p[0]) <= 1.5001 && Math.abs(p[1]) <= 1.0001)), `${form}: ausserhalb`) }
const netz = { ecken: [[0, 0], [4, 0]], kanten: [[[0, 0], [4, 0]]], xs: [0, 4], ys: [0] }; ok(G.einrasten(netz, [0.05, 0.03], 0.2, false).art === 'ecke', 'Ecke'); let e = G.einrasten(netz, [2.004, 0.05], 0.2, false); ok(e.art === 'kante' && e.p[0] === 2 && e.p[1] === 0, 'Kante'); e = G.einrasten(netz, [4.06, 2.337], 0.2, false); ok(e.art === 'achse' && e.p[0] === 4 && e.p[1] === 2.34, 'Flucht'); const d = G.andocken(netz, [[5, 1], [6, 1], [6, 2], [5, 2]], -0.93, 0, 0.2, false); ok(nah(d.dx, -1), 'Andocken')
const h = G.homographie([[0, 0], [100, 0], [90, 80], [5, 90]], [[10, 10], [210, 10], [210, 110], [10, 110]]); const t = (x, y) => { const w = h[6] * x + h[7] * y + h[8]; return [(h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w] }; ok(nah(t(90, 80)[0], 210, 1e-6) && nah(t(5, 90)[1], 110, 1e-6), 'Entzerrung'); ok(nah(G.winkelfest([0, 0], [2, 1.9], false)[0], G.winkelfest([0, 0], [2, 1.9], false)[1]), '45 Grad')
// 185: Netzplan rechnet, Teilmodelle filtern
ok(app.includes('STROM185_IFC') && app.includes("label: 'Netzplan'") && app.includes("label: 'Leitungen'"), 'App-Rahmen 185')
for (const [f2, t2] of [['IfcBereich.tsx', "'netz_platzieren'"], ['Netzplan.tsx', "'netz_verbinden'"], ['Modelle.tsx', "'modell_schieben'"], ['Platzieren.tsx', "'netz_verlegen'"], ['Wandblatt.tsx', 'Aus dem Netzplan'], ['Szene.ts', 'setzeBlass(']]) ok(lies(f2).includes(t2), `${f2}: ${t2}`)
const wo = fs.mkdtempSync(path.join(os.tmpdir(), 't185n-')); const um = (q) => ts.transpileModule(q, { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText
fs.writeFileSync(path.join(wo, 'api.mjs'), um(lies('api.ts').replaceAll('import.meta.env.BASE_URL', "'/strom-test/'"))); fs.writeFileSync(path.join(wo, 'netz.mjs'), um(lies('netz.ts')).replace("'./api'", "'./api.mjs'")); const Z = await import(pathToFileURL(path.join(wo, 'netz.mjs')).href); const A = await import(pathToFileURL(path.join(wo, 'api.mjs')).href)
const off = (guid, typ, gewerk = 'EL') => ({ guid, name: guid, typ, objekt: false, gewerk, typguid: null, definition: null, eigenschaften: {}, stromkreis: null }); const kan = (guid, von, nach, eigenschaften = {}) => ({ guid, name: guid, art: 'kabel', gewerk: 'EL', von, nach, von_an: null, nach_an: null, eigenschaften, stromkreis: null }); const ger = (guid, Art, w = {}) => ({ guid, name: guid, art: Art, eigenschaften: { Art, Reihe: 1, Platz: 1, ...w } })
const S0 = { objekt: 'x', version: 1, geschosse: [], raeume: [], koerper: [], einbauten: [{ guid: 'e1', name: 'e1', punkte: null, lage: [0, 0, 0], eigenschaften: { Typ: 'steckdose', Raum: 'WO' }, stromkreis: null, gewerk: 'EL' }], objekte: [], objekttypen: [], stromkreise: [], modelle: [], zuteil: { e1: 'M' }, waende: [], oeffnungen: [], treppen: [], dach: [], bauteile: [], verteiler: [{ guid: 'uv', name: 'uv', geschoss: null, geraete: [ger('fi', 'FI'), ger('f1', 'LS', { Nennstrom_A: 25 })] }], netz: { offen: [off('ha', 'hausanschluss_strom'), off('uv', 'verteiler'), off('d', 'abzweigdose'), off('s', 'steckdose')], klemmen: [{ guid: 'k', name: 'k', plaetze: 2, in: 'd', stromkreis: null }], kanten: [kan('1', 'ha', 'fi'), kan('2', 'fi', 'f1'), kan('3', 'f1', 'k', { Kabel: 'NYM-J 3×1,5' }), kan('4', 'k', 's')], lagen: {} } }
const nz = Z.netzAus(S0); ok(nz.knoten.length === 5 && nz.kanten.length === 4, 'Netz lesen'); ok(Z.zuVerlegen(nz).length === 3, 'Verdrahtung im Verteiler zaehlt nicht als Leitung'); const bi = Z.blattInhalt(S0, nz, 'strom'); ok(bi.offen.length === 1 && bi.offen[0].guid === 'e1', 'zu verbinden'); ok(Z.blattInhalt(S0, nz, 'wasser').knoten.length === 0, 'Wasser leer')
const an = Z.anordnen(bi.knoten, bi.kanten, nz, ['EL', 'PV'], {}); const kk = [...an.values()]; ok(kk.length === 4 && kk.every((q, i) => kk.every((w, j) => i === j || q.x + q.w <= w.x || w.x + w.w <= q.x || q.y + q.h <= w.y || w.y + w.h <= q.y)), 'Anordnung ohne Ueberlappung'); ok(an.get('ha').x < an.get('uv').x && an.get('uv').x < an.get('d').x && an.get('d').x < an.get('s').x, 'von der Quelle zum Verbraucher')
const be = Z.pruefen(S0, nz, 'strom').map((q) => q.text); ok(be.some((q) => q.includes('zu groß')), 'Leitungsschutz'); ok(!be.some((q) => q.includes('kein FI')), 'FI erkannt'); ok(!be.some((q) => q.includes('Hausanschluss')), 'Hausanschluss erkannt'); ok(Z.querschnitt('NYM-J 5×2,5') === 2.5 && Z.querschnitt('NYM-J 3x1,5') === 1.5, 'Querschnitt')
ok(A.auszug(S0, (g) => A.modellVon(S0, g) !== 'M').einbauten.length === 0 && A.auszug(S0, () => true).einbauten.length === 1, 'Teilmodelle filtern')
console.log(`PASS 185: ${n} Pruefungen, ${befehle.size} Befehle`)
STROM185_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_185.md" <<'STROM185_DOC'
# Update 185: Teilmodelle, Netzplan, Einrichtung

- **Modelle** (Knopf oben): Haus und Einrichtung sind getrennte Teilmodelle und liegen in allen Rubriken übereinander. Jedes lässt sich zeigen, blass stellen, ausblenden, sperren, ausrichten, einzeln als IFC speichern und austauschen. Weitere IFC-Dateien lassen sich dazuladen.
- **Netzplan** (neue Rubrik): Schaltplan für Strom, Wasser, Gas, Heizung und Daten. Bauteile hineinziehen, Anschlüsse verbinden, Schutzgeräte in Verteiler, Klemmen in Dosen. Stromkreise entstehen von selbst. Mit Prüfung auf grobe Lücken und SVG-Ausgabe.
- **Zu platzieren**: Was im Netzplan entsteht, wartet in Blueprint, Wanddetail und Objekte auf seinen Platz. Name, Verbindungen und GUID bleiben.
- **Zu verbinden**: Was im Haus gesetzt wird, erscheint im Netzplan.
- **Leitungen** (bisher Verteiler): verlegt die Leitungen des Netzplans entlang der Wände. Luftlinien zeigen, was noch fehlt, auch in 3D.
- **Objekte**: rund 60 Möbel und Geräte aus mehreren farbigen Teilen, im Plan mit Umrissen.
- 3D: Bauteile mit mehreren Farben und Glas, Farben und Baum nach Teilmodell.

Setzt mindestens Update 181 voraus. 182b, 183 und 184 sind enthalten. Nur Testumgebung /strom-test/, /strom/ bleibt unverändert.
STROM185_DOC
log "3) Quelltext patchen (IFC als Grundlage) ..."
python3 -m py_compile "$RESOURCE_DIR/patch185.py" >>"$DIAG_LOG" 2>&1 || fail "185 Python patch syntax error"
PYTHONDONTWRITEBYTECODE=1 STROM185_ROOT="$WORK_DIR" STROM185_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch185.py" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "185 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, IFC-Bereich 185 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM185_SOURCE="$WORK_DIR/frontend/src" STROM185_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test185.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "185 Regression IFC-Bereich fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "185 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 185' "$DIAG_LOG" | tail -n 15 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch185.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_185.md" "$WORK_DIR/docs/STROM_UPDATE_185.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "185 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "185 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "185 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "185 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "185 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "185 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "185 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "185 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "185 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "185 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "185 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "185 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in $(cd "$quelle" && ls ./*.py | grep -v /test_) requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "185 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "185 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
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
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "185 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"185"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; if [ -d "$IFC_OPT/app.alt" ]; then run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app" "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app.alt" "$IFC_OPT/app"; run_sudo systemctl restart strom-ifc.service >>"$DIAG_LOG" 2>&1 || true; log "      voriger Dienst wieder eingesetzt"; fi; fail "185 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then
    if run_sudo grep -Fq 'client_max_body_size 32m;' "$NGINX_SNIPPET"; then
      local vorher="$BACKUP_BASE/nginx_strom-test-locations_vor185_$(date +%Y%m%d-%H%M%S).conf"; run_sudo cp -a "$NGINX_SNIPPET" "$vorher"
      run_sudo sed -i '/strom-test\/ifc-api/,/^}/s/client_max_body_size 32m;/client_max_body_size 200m;/' "$NGINX_SNIPPET"
      if run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then log "      Dateigroesse auf 200 MB angehoben, Sicherung: $vorher"; else run_sudo cp -a "$vorher" "$NGINX_SNIPPET"; run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true; log "      schon vorhanden (Dateigroesse bleibt bei 32 MB)"; fi
    else log "      schon vorhanden"; fi
  else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor185_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "185 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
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
      fail "185 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
    fi
    log "      eingetragen, Sicherung: $sicherung"
  fi
  sleep 1
  if curl -fsS --noproxy '*' --max-time 8 -k --resolve home.moja.de:443:127.0.0.1 "https://home.moja.de/strom-test/ifc-api/gesund" 2>/dev/null | grep -q '"185"'; then log "PASS: Dienst ist ueber /strom-test/ifc-api/ erreichbar."; else log "HINWEIS: Die Adresse https://home.moja.de/strom-test/ifc-api/gesund liess sich vom Pi aus nicht pruefen. Bitte im Browser oeffnen; dort muss \"ok\": true stehen."; fi
}
if [ "${PATCH_ONLY:-0}" != "1" ]; then
  log "7) IFC-Dienst einrichten ..."
  ifc_dienst182
fi
log "8) Synchronize verified source into Stage ..."
rsync -a --delete --exclude='frontend/node_modules' --exclude='frontend/dist' --exclude='.git' \
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "185 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "185 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "185 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "185 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 185 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Bitte die Seite im Browser neu laden."
