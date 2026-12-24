#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_NAME="20261224-0030_184_alles_auf_ifc"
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
COMMIT_MESSAGE="Update 184: whole app on IFC (drawing, wall detail, objects, connections, viewer)"
SELF_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
MODE="${1:-}"
# STROM182: Fingerabdruck des Bundles, das vor der Auslieferung im echten Browser geprueft wurde.
EXPECTED_BUNDLE182="0156de9ee0bc3f387051383a6efe7f8d96140fd0b24737471119d3f2b8bb31cf"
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
  echo "2) Update 184 im isolierten Git-Checkout bauen, pruefen und nach GitHub pushen ..."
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

  echo "1.3) Update 184 isoliert anwenden, TypeScript/Vite-Build, Tests und Bundle-Abgleich ..."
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
    fail "184 Bundle weicht vom im Browser geprueften Bundle ab (erwartet $EXPECTED_BUNDLE182). $2 Bewusst trotzdem: STROM182_ALLOW_UNTESTED_BUNDLE=1 vor den Mac-Befehl setzen."
  fi
}

log "=== Update 184: Alle Rubriken auf dem IFC ==="
IFC_OPT="${IFC_OPT:-/opt/strom-ifc}"
IFC_DATEN="${IFC_DATEN:-/var/lib/strom-ifc}"
IFC_PORT=8096
IFC_UNIT=/etc/systemd/system/strom-ifc.service
NGINX_SNIPPET="${NGINX_SNIPPET:-/etc/nginx/snippets/strom-test-locations.conf}"
log "Stage: $STAGE_DIR"
log "Diagnostics: $DIAG_LOG"
if grep -Fq 'STROM184_IFC' "$STAGE_DIR/frontend/src/App.tsx" 2>/dev/null; then
  fail "184 ist bereits installiert; nichts veraendert"
fi
for file in frontend/src/App.tsx frontend/src/types.ts frontend/src/components/iconSet169.ts frontend/src/building/stairTreads181.ts; do
  [ -s "$STAGE_DIR/$file" ] || fail "184 setzt mindestens Update 181 voraus; nichts veraendert (es fehlt $file)"
done
if grep -Fq 'STROM182_IFC' "$STAGE_DIR/frontend/src/App.tsx"; then log "Ausgangsstand: 182b oder 183"; else log "Ausgangsstand: 181 (182b und 183 sind in 184 enthalten)"; fi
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
  "$STAGE_DIR/" "$WORK_DIR/" >>"$DIAG_LOG" 2>&1 || fail "184 source copy failed"
DEPENDENCIES=""
for candidate in "$STAGE_DIR/frontend/node_modules" "$PROD_DIR/frontend/node_modules" /home/mpwh/strom_stage/frontend/node_modules; do
  if [ -f "$candidate/typescript/lib/typescript.js" ] && [ -d "$candidate/vite" ] && \
     [ -d "$candidate/three" ] && [ -d "$candidate/@react-three/fiber" ]; then
    DEPENDENCIES="$candidate";break
  fi
done
[ -n "$DEPENDENCIES" ] || fail "184 TypeScript/Vite/Three dependencies unavailable"
ln -s "$DEPENDENCIES" "$WORK_DIR/frontend/node_modules"
RESOURCE_DIR="$WORK_DIR/182_resources"
mkdir -p "$RESOURCE_DIR"
cat > "$RESOURCE_DIR/patch184.py" <<'STROM182_PATCH'
#!/usr/bin/env python3
"""Update 184: Alle Rubriken auf dem IFC. Ausgangsstand 181, 182b oder 183."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM184_ROOT']); res = pathlib.Path(os.environ['STROM184_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('181', '182') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'184: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
patch184app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414', 'types.ts': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe', 'components/iconSet169.ts': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe'}
if ende != soll: raise RuntimeError(f'184: Ergebnis weicht ab: {ende}')
print('184: Quelltext angepasst, Ausgangsstand', stand)
STROM182_PATCH
cat > "$RESOURCE_DIR/ifc182.b64" <<'STROM182_ARCHIV'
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
4DVETFXPscRn+wIAAAAABFla
STROM182_ARCHIV
python3 - "$RESOURCE_DIR" <<'STROM182_AUSPACKEN' || fail "184 Archiv beschaedigt; nichts veraendert"
import base64, hashlib, io, pathlib, sys, tarfile
r = pathlib.Path(sys.argv[1]); d = base64.b64decode((r / 'ifc182.b64').read_text())
assert hashlib.sha256(d).hexdigest() == 'a9aa075ff4ee973b397c82b66240f91f227889c3efbbe86c7a9a4fad7fd0c094'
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
cat > "$RESOURCE_DIR/test184.mjs" <<'STROM184_TEST'
// Update 184: Jeder Befehl der Oberflaeche muss im Dienst existieren; Geometrie fuer Blueprint, Treppen, Einrasten, Entzerrung
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { createRequire } from 'node:module'
import { pathToFileURL } from 'node:url'
const src = process.env.STROM184_SOURCE; const ts = createRequire(path.join(process.env.STROM184_MODULES, 'x.js'))('typescript'); let n = 0
const ok = (b, t) => { n += 1; if (!b) { console.error('FAIL 184:', t); process.exit(1) } }; const nah = (a, b, e = 1e-6) => Math.abs(a - b) < e
const ordner = path.join(src, 'features/ifc'); const dienst = path.join(src, '../../ifc_dienst'); const lies = (f) => fs.readFileSync(path.join(ordner, f), 'utf8')
const dateien = fs.readdirSync(ordner).filter((f) => /\.tsx?$/.test(f)); const python = fs.readdirSync(dienst).filter((f) => f.endsWith('.py')).map((f) => fs.readFileSync(path.join(dienst, f), 'utf8')).join('\n')
const befehle = new Set(dateien.flatMap((f) => [...lies(f).matchAll(/befehl: '([a-z_]+)'/g)].map((m) => m[1]))); for (const b of befehle) ok(python.includes(`def ${b}(s, b)`), `Dienst kennt ${b} nicht`); ok(befehle.size > 40, `nur ${befehle.size} Befehle gefunden`)
for (const [f, t] of [['IfcBereich.tsx', 'useUebergang('], ['Blueprint.tsx', "'aussenwand_anlegen'"], ['Wandblatt.tsx', "'foto_aendern'"], ['Objekte.tsx', "'objekttyp_aendern'"], ['Verbinden.tsx', "'verbinden'"], ['Punkte.tsx', "'punkt_anlegen'"], ['Szene.ts', 'poseOben('], ['flug.ts', 'ein: 750, flug: 2500, zurueck: 1250, aus: 375']]) ok(lies(f).includes(t), `${f}: ${t}`)
const app = fs.readFileSync(path.join(src, 'App.tsx'), 'utf8'); ok(app.includes('STROM184_IFC') && app.includes("label: 'Objekte'") && app.includes('modellstand('), 'App-Rahmen 184')
const js = ts.transpileModule(lies('geo.ts'), { compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022 } }).outputText; const f = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 't184-')), 'geo.mjs'); fs.writeFileSync(f, js); const G = await import(pathToFileURL(f).href)
for (const dreh of [0, Math.PI / 2, Math.PI, 1.5 * Math.PI]) { const l = { cx: 3, cy: -2, s: 47, w: 900, h: 600, dreh }; const p = G.zuBild(l, [7.25, 1.5]); const q = G.zuModell(l, p[0], p[1]); ok(nah(q[0], 7.25) && nah(q[1], 1.5), `Bild und Modell bei ${dreh}`); const m = /matrix\((.*)\)/.exec(G.matrix(l))[1].split(' ').map(Number); ok(nah(m[0] * 7.25 + m[2] * 1.5 + m[4], p[0], 1e-6) && nah(m[1] * 7.25 + m[3] * 1.5 + m[5], p[1], 1e-6), 'Matrix') }
for (const form of ['gerade', 'viertel', 'halb', 'podest', 'halbpodest']) for (const spiegeln of [false, true]) { const s = G.treppenstufen({ form, breite: 2, tiefe: 3, lauf: 0.9, steigungen: 15, wendel: 3, spiegeln, dreh: 90 }, 0, 0); const summe = s.reduce((a, x) => a + G.flaeche(x.punkte), 0); const soll = form === 'gerade' ? 6 : form === 'viertel' || form === 'podest' ? 3 * 0.9 + 1.1 * 0.9 : 6 - 0.2 * 2.1; ok(s.length === 14, `${form}: ${s.length} Stufen`); ok(nah(summe, soll, 0.01), `${form}: ${summe} statt ${soll} m2`); ok(s.every((x) => x.punkte.every((p) => Math.abs(p[0]) <= 1.5001 && Math.abs(p[1]) <= 1.0001)), `${form}: ausserhalb`) }
const netz = { ecken: [[0, 0], [4, 0]], kanten: [[[0, 0], [4, 0]]], xs: [0, 4], ys: [0] }; ok(G.einrasten(netz, [0.05, 0.03], 0.2, false).art === 'ecke', 'Ecke'); let e = G.einrasten(netz, [2.004, 0.05], 0.2, false); ok(e.art === 'kante' && e.p[0] === 2 && e.p[1] === 0, 'Kante'); e = G.einrasten(netz, [4.06, 2.337], 0.2, false); ok(e.art === 'achse' && e.p[0] === 4 && e.p[1] === 2.34, 'Flucht'); const d = G.andocken(netz, [[5, 1], [6, 1], [6, 2], [5, 2]], -0.93, 0, 0.2, false); ok(nah(d.dx, -1), 'Andocken')
const h = G.homographie([[0, 0], [100, 0], [90, 80], [5, 90]], [[10, 10], [210, 10], [210, 110], [10, 110]]); const t = (x, y) => { const w = h[6] * x + h[7] * y + h[8]; return [(h[0] * x + h[1] * y + h[2]) / w, (h[3] * x + h[4] * y + h[5]) / w] }; ok(nah(t(90, 80)[0], 210, 1e-6) && nah(t(5, 90)[1], 110, 1e-6), 'Entzerrung'); ok(nah(G.winkelfest([0, 0], [2, 1.9], false)[0], G.winkelfest([0, 0], [2, 1.9], false)[1]), '45 Grad')
console.log(`PASS 184: ${n} Pruefungen, ${befehle.size} Befehle`)
STROM184_TEST
cat > "$RESOURCE_DIR/STROM_UPDATE_184.md" <<'STROM184_DOC'
# Update 184: Alle Rubriken auf dem IFC

Das IFC ist jetzt die Datengrundlage der ganzen App. Ein leeres Objekt bekommt sein IFC von selbst. Bisherige Zeichnungen lassen sich mit einem Klick umwandeln und bleiben zum Nachsehen erhalten.

- **Blueprint** zeichnet Räume, freie Formen, Außenwand, Wände, Aussparungen, Treppen, Dachflächen, Türen und Fenster, je Geschoss. Treppen lassen sich auch nachträglich ändern, drehen, spiegeln und umkehren. Einrasten, getippte Maße, Räume erkennen, Außenwand vom Nachbargeschoss, Rückgängig.
- **Wanddetail** setzt, zieht und richtet Auslässe aus. Fotos werden entzerrt hinterlegt. Abstände ab Ecke, Tür oder Fenster, Höhe ab Boden oder Decke. Durchführungen gehen durch die ganze Wand. Fertig aufgenommene Wände lassen sich abhaken.
- **Objekte** (neu) definiert Geräte mit Maßen und Anschlüssen und stellt sie in den Raum. Abstände zu den Wänden sind eintragbar.
- **Verteiler** verbindet Auslässe und Anschlüsse, auch über Geschosse, und ordnet Stromkreise zu.
- **3D Haus** zeigt alles, nach Kategorien schaltbar. Kontextmenü, Filter, Schnitte, Begehen, gemerkte Ansichten.
- **IFC-Modell** zeigt Inhalt und Prüfung, Pläne, sechs Listen, Versionen und die Sicherung mit Fotos.
- Blende und Flug zwischen Blueprint, Wanddetail und 3D Haus wie bisher (750 / 2500 / 1250 / 375 ms).
- Fremde IFC-Dateien (IFC2x3, IFC4, .ifczip) werden eingelesen, auf Meter gebracht und in die Rubriken einsortiert.
- Offene Punkte und Annahmen stehen im IFC und lassen sich abhaken.
- Zwei Geräte zugleich: Änderungen erscheinen nach wenigen Sekunden auf dem anderen Gerät.
- Handy: Rubriken unten, Werkzeuge mit Beschriftung.

Setzt mindestens Update 181 voraus. 182b und 183 sind enthalten. Nur Testumgebung /strom-test/, /strom/ bleibt unverändert.
STROM184_DOC
log "3) Quelltext patchen (IFC als Grundlage) ..."
python3 -m py_compile "$RESOURCE_DIR/patch184.py" >>"$DIAG_LOG" 2>&1 || fail "184 Python patch syntax error"
PYTHONDONTWRITEBYTECODE=1 STROM184_ROOT="$WORK_DIR" STROM184_RESOURCES="$RESOURCE_DIR" python3 "$RESOURCE_DIR/patch184.py" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Ausgangsstand passt nicht; GitHub and Stage unchanged"
log "4) Full TypeScript/Vite build BEFORE committing ..."
( cd "$WORK_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "184 TypeScript/Vite build failed; GitHub and Stage unchanged"
log "5) Regression: 165/166, Zoom 168, Icons 169, Treppen 170/171, 3D-Treppen/Aussenwand 172, Ebenenmenue 173, Sichtbarkeit 174, Eigenschaften/Fenster 175, Ziehen/Oeffnungen 176, Haarlinien 177, Masse mittig 178, Projektdatei 180, Stufen 181, IFC-Bereich 184 ..."
STROM166_SOURCE="$WORK_DIR/frontend/src" STROM166_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test166.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression 165/166 fehlgeschlagen; GitHub and Stage unchanged"
STROM168_SOURCE="$WORK_DIR/frontend/src" STROM168_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test168.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Blueprint-Zoom 168 fehlgeschlagen; GitHub and Stage unchanged"
STROM169_SOURCE="$WORK_DIR/frontend/src" STROM169_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test169.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Iconsatz 169 fehlgeschlagen; GitHub and Stage unchanged"
STROM170_SOURCE="$WORK_DIR/frontend/src" STROM170_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test170.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Treppenrichtung/Loeschen 170 fehlgeschlagen; GitHub and Stage unchanged"
STROM171_SOURCE="$WORK_DIR/frontend/src" STROM171_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test171.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Treppendurchgang 171 fehlgeschlagen; GitHub and Stage unchanged"
STROM172_SOURCE="$WORK_DIR/frontend/src" STROM172_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test172.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression 3D-Treppen/Aussenwand 172 fehlgeschlagen; GitHub and Stage unchanged"
STROM173_SOURCE="$WORK_DIR/frontend/src" STROM173_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test173.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Ebenenmenue/Fenster 173 fehlgeschlagen; GitHub and Stage unchanged"
STROM174_SOURCE="$WORK_DIR/frontend/src" STROM174_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test174.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Ebenen-Sichtbarkeit 174 fehlgeschlagen; GitHub and Stage unchanged"
STROM175_SOURCE="$WORK_DIR/frontend/src" STROM175_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test175.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Eigenschaften/Fensterpositionen 175 fehlgeschlagen; GitHub and Stage unchanged"
STROM176_SOURCE="$WORK_DIR/frontend/src" STROM176_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test176.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Ziehen/Oeffnungen/Ebenenfenster 176 fehlgeschlagen; GitHub and Stage unchanged"
STROM177_SOURCE="$WORK_DIR/frontend/src" STROM177_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test177.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Haarlinien 177 fehlgeschlagen; GitHub and Stage unchanged"
STROM178_SOURCE="$WORK_DIR/frontend/src" STROM178_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test178.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Masse mittig 178 fehlgeschlagen; GitHub and Stage unchanged"
STROM180_SOURCE="$WORK_DIR/frontend/src" STROM180_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test180.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression Projektdatei 180 fehlgeschlagen; GitHub and Stage unchanged"
STROM181_SOURCE="$WORK_DIR/frontend/src" STROM181_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test181.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression exakte Stufen fehlgeschlagen; GitHub and Stage unchanged"
STROM184_SOURCE="$WORK_DIR/frontend/src" STROM184_MODULES="$DEPENDENCIES" \
  node "$RESOURCE_DIR/test184.mjs" >>"$DIAG_LOG" 2>&1 || \
  fail "184 Regression IFC-Bereich fehlgeschlagen; GitHub and Stage unchanged"
( cd "$WORK_DIR/ifc_dienst" && for f in *.py; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1],encoding="utf-8").read())' "$f" || exit 1; done ) >>"$DIAG_LOG" 2>&1 || \
  fail "184 Python-Dienst fehlerhaft; GitHub and Stage unchanged"
grep -F -e 'PASS 166: alle' -e 'PASS 168' -e 'PASS 169' -e 'PASS 170' -e 'PASS 171' -e 'PASS 172' -e 'PASS 173' -e 'PASS 174' -e 'PASS 175' -e 'PASS 176' -e 'PASS 177' -e 'PASS 178' -e 'PASS 180' -e 'PASS 181' -e 'PASS 184' "$DIAG_LOG" | tail -n 15 || true
log "6) Bundle mit dem im Browser geprueften Bundle vergleichen ..."
check_bundle182 "$WORK_DIR/frontend/dist" "GitHub and Stage unchanged."
mkdir -p "$WORK_DIR/deploy/updates" "$WORK_DIR/docs"
cp -a "$RESOURCE_DIR/patch184.py" "$WORK_DIR/deploy/updates/${SCRIPT_NAME}_patch.py"
cp -a "$RESOURCE_DIR/STROM_UPDATE_184.md" "$WORK_DIR/docs/STROM_UPDATE_184.md"
rm -rf "$RESOURCE_DIR"
# ----- 182: IFC-Dienst einrichten, vor jeder Aenderung an Stage und Testseite -----------------
ifc_dienst182() {
  local quelle="$WORK_DIR/ifc_dienst" soll i ok=0 frei
  [ -f "$NGINX_SNIPPET" ] || fail "184 nginx-Datei fehlt: $NGINX_SNIPPET; Stage und Testseite unveraendert"
  python3 -c 'import sys; sys.exit(0 if (3,11) <= sys.version_info[:2] <= (3,14) else 1)' || fail "184 braucht Python 3.11 bis 3.14, vorhanden: $(python3 -V 2>&1); Stage und Testseite unveraendert"
  frei="$(df -Pm "$(dirname "$IFC_OPT")" | awk 'NR==2{print $4}')"; [ "${frei:-0}" -ge 900 ] || fail "184 zu wenig Platz auf dem Pi (${frei:-?} MB frei, 900 MB noetig); Stage und Testseite unveraendert"
  if ! systemctl is-active --quiet strom-ifc.service && ss -ltn 2>/dev/null | grep -q ":$IFC_PORT "; then fail "184 Port $IFC_PORT ist schon belegt; Stage und Testseite unveraendert"; fi
  log "   a) Benutzer und Ordner"
  id strom-ifc >/dev/null 2>&1 || run_sudo useradd --system --home-dir "$IFC_DATEN" --shell /usr/sbin/nologin strom-ifc || fail "184 Benutzer strom-ifc nicht angelegt; Stage und Testseite unveraendert"
  run_sudo install -d -m 0755 "$IFC_OPT" || fail "184 Ordner $IFC_OPT nicht angelegt"
  run_sudo install -d -m 0700 -o strom-ifc -g strom-ifc "$IFC_DATEN" || fail "184 Ordner $IFC_DATEN nicht angelegt"
  log "   b) Python-Umgebung (beim ersten Mal einige Minuten)"
  soll="$(sha256sum "$quelle/requirements.txt" | cut -d' ' -f1)-$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  if [ "$(cat "$IFC_OPT/venv/.stand182" 2>/dev/null || true)" != "$soll" ]; then
    if ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
      { run_sudo apt-get update && run_sudo apt-get install -y python3-venv; } >>"$DIAG_LOG" 2>&1 || fail "184 python3-venv liess sich nicht installieren; Stage und Testseite unveraendert"
    fi
    run_sudo rm -rf "$IFC_OPT/venv.neu"
    run_sudo python3 -m venv "$IFC_OPT/venv.neu" >>"$DIAG_LOG" 2>&1 || fail "184 Python-Umgebung nicht angelegt; Stage und Testseite unveraendert"
    if passt182; then
      pakete_holen182 "$PAKETE182" || fail "184 Python-Pakete unvollstaendig; Stage und Testseite unveraendert"
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --no-index --find-links "$PAKETE182" --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "184 Python-Pakete nicht installiert; Stage und Testseite unveraendert"
    else
      run_sudo "$IFC_OPT/venv.neu/bin/python" -m pip install --timeout 120 --retries 10 --no-cache-dir --only-binary=:all: --disable-pip-version-check -r "$quelle/requirements.txt" >>"$DIAG_LOG" 2>&1 || fail "184 Python-Pakete nicht installiert (Internet auf dem Pi?); Stage und Testseite unveraendert"
    fi
    echo "$soll" | run_sudo tee "$IFC_OPT/venv.neu/.stand182" >/dev/null
    run_sudo rm -rf "$IFC_OPT/venv.alt"; if [ -d "$IFC_OPT/venv" ]; then run_sudo mv "$IFC_OPT/venv" "$IFC_OPT/venv.alt"; fi
    run_sudo mv "$IFC_OPT/venv.neu" "$IFC_OPT/venv"; run_sudo rm -rf "$IFC_OPT/venv.alt"
  else log "      schon vorhanden"; fi
  log "   c) Selbsttest auf dem Pi"
  run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo install -d -m 0755 "$IFC_OPT/app.neu"
  for i in $(cd "$quelle" && ls ./*.py | grep -v /test_) requirements.txt LIESMICH.md; do run_sudo install -m 0644 "$quelle/$i" "$IFC_OPT/app.neu/$i" || fail "184 Dienstdatei $i nicht kopiert"; done
  run_sudo runuser -u strom-ifc -- env PYTHONDONTWRITEBYTECODE=1 "$IFC_OPT/venv/bin/python" "$IFC_OPT/app.neu/selbsttest.py" -v 2>&1 | tee -a "$DIAG_LOG" | grep -F 'PASS Selbsttest' || fail "184 Selbsttest des IFC-Dienstes fehlgeschlagen; Stage und Testseite unveraendert"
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
  { run_sudo systemctl daemon-reload && run_sudo systemctl enable strom-ifc.service && run_sudo systemctl restart strom-ifc.service; } >>"$DIAG_LOG" 2>&1 || fail "184 Dienst startet nicht; Stage und Testseite unveraendert"
  for i in $(seq 1 30); do if curl -fsS --noproxy '*' --max-time 3 "http://127.0.0.1:$IFC_PORT/gesund" 2>/dev/null | grep -q '"184"'; then ok=1; break; fi; sleep 1; done
  if [ "$ok" != "1" ]; then run_sudo journalctl -u strom-ifc -n 40 --no-pager >>"$DIAG_LOG" 2>&1 || true; if [ -d "$IFC_OPT/app.alt" ]; then run_sudo rm -rf "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app" "$IFC_OPT/app.neu"; run_sudo mv "$IFC_OPT/app.alt" "$IFC_OPT/app"; run_sudo systemctl restart strom-ifc.service >>"$DIAG_LOG" 2>&1 || true; log "      voriger Dienst wieder eingesetzt"; fi; fail "184 Dienst antwortet nicht; Stage und Testseite unveraendert"; fi
  log "      laeuft auf 127.0.0.1:$IFC_PORT"
  log "   e) nginx-Weiterleitung /strom-test/ifc-api/"
  if run_sudo grep -Fq '/strom-test/ifc-api/' "$NGINX_SNIPPET"; then
    if run_sudo grep -Fq 'client_max_body_size 32m;' "$NGINX_SNIPPET"; then
      local vorher="$BACKUP_BASE/nginx_strom-test-locations_vor184_$(date +%Y%m%d-%H%M%S).conf"; run_sudo cp -a "$NGINX_SNIPPET" "$vorher"
      run_sudo sed -i '/strom-test\/ifc-api/,/^}/s/client_max_body_size 32m;/client_max_body_size 200m;/' "$NGINX_SNIPPET"
      if run_sudo nginx -t >>"$DIAG_LOG" 2>&1 && run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1; then log "      Dateigroesse auf 200 MB angehoben, Sicherung: $vorher"; else run_sudo cp -a "$vorher" "$NGINX_SNIPPET"; run_sudo systemctl reload nginx >>"$DIAG_LOG" 2>&1 || true; log "      schon vorhanden (Dateigroesse bleibt bei 32 MB)"; fi
    else log "      schon vorhanden"; fi
  else
    local sicherung="$BACKUP_BASE/nginx_strom-test-locations_vor184_$(date +%Y%m%d-%H%M%S).conf"
    run_sudo cp -a "$NGINX_SNIPPET" "$sicherung" || fail "184 nginx-Sicherung fehlgeschlagen; Stage und Testseite unveraendert"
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
      fail "184 nginx-Einstellung abgelehnt und zurueckgesetzt; Stage und Testseite unveraendert"
    fi
    log "      eingetragen, Sicherung: $sicherung"
  fi
  sleep 1
  if curl -fsS --noproxy '*' --max-time 8 -k --resolve home.moja.de:443:127.0.0.1 "https://home.moja.de/strom-test/ifc-api/gesund" 2>/dev/null | grep -q '"184"'; then log "PASS: Dienst ist ueber /strom-test/ifc-api/ erreichbar."; else log "HINWEIS: Die Adresse https://home.moja.de/strom-test/ifc-api/gesund liess sich vom Pi aus nicht pruefen. Bitte im Browser oeffnen; dort muss \"ok\": true stehen."; fi
}
if [ "${PATCH_ONLY:-0}" != "1" ]; then
  log "7) IFC-Dienst einrichten ..."
  ifc_dienst182
fi
log "8) Synchronize verified source into Stage ..."
rsync -a --delete --exclude='frontend/node_modules' --exclude='frontend/dist' --exclude='.git' \
  "$WORK_DIR/" "$STAGE_DIR/" >>"$DIAG_LOG" 2>&1 || fail "184 Stage transfer failed; backup: $BACKUP_DIR"
if [ "${PATCH_ONLY:-0}" = "1" ]; then
  log "PASS PATCH_ONLY: no web deployment"
  exit 0
fi
log "9) Build Stage and deploy ONLY /strom-test/ ..."
( cd "$STAGE_DIR/frontend" && VITE_BASE=/strom-test/ npm run build ) >>"$DIAG_LOG" 2>&1 || \
  fail "184 Stage build failed; backup: $BACKUP_DIR"
[ -d "$STAGE_DIR/frontend/dist" ] || fail "184 frontend/dist missing"
check_bundle182 "$STAGE_DIR/frontend/dist" "Testseite unveraendert; Stage-Backup: $BACKUP_DIR."
run_sudo rsync -a --delete "$STAGE_DIR/frontend/dist/" "$WEB_TEST_DIR/" >>"$DIAG_LOG" 2>&1 || \
  fail "184 test deployment failed; backup: $BACKUP_DIR"
log "SUCCESS: 184 deployed at https://home.moja.de/strom-test/"
log "Production /strom/ unchanged. Stage backup: $BACKUP_DIR"
log "IFC-Dienst: strom-ifc.service, Daten $IFC_DATEN. Bitte die Seite im Browser neu laden."
