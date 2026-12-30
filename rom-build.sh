#!/usr/bin/env bash
# rom-build.sh: make, configure, build and publish OkCore ROMs.
# https://github.com/droidcore/okcore-rom   Apache-2.0
set -euo pipefail

BASE=${OKC_BASE:-droidcore/okcore-rom}      # repository new devices are made from
FORGE=${OKC_FORGE:-github}                  # github, or local:FOLDER for tests
KEYS=${OKC_KEYS:-$HOME/.config/okcore/keys}
YES=${OKC_YES:-0}
VERSIONS=(1 2 3 4 5 6 7 limitless8)
CONF_KEYS=(ROM_NAME EDITION DEVICE ABI MAINTAINER APPS_EXTRA HOST_TARGET)
# SHA-256 of the public AOSP test certificate. Anyone can sign with that key.
TESTKEY=A40DA80A59D170CAA950CF15C18C454D47A39B26989D8B640ECD745BA71BF5DC
TMP=''

say() { printf '%s\n' "$*"; }
warn() { printf 'Warning: %s\n' "$*" >&2; }
die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null || die "$1 is missing. Run: rom-build.sh setup"; }
tmpdir() { TMP=$(mktemp -d); trap 'rm -rf -- "$TMP"' EXIT; }
confirm() {
  [ "$YES" = 1 ] && return 0
  local a=''
  read -r -p "$1 [y/N] " a || true
  case $a in y|Y|yes) return 0 ;; esac
  return 1
}

usage() {
  cat <<'TXT'
Usage: rom-build.sh [COMMAND]        (no command opens a menu)

  setup                      check this computer and your GitHub login
  create CODENAME            make your own okcore-rom-CODENAME repository
  config                     show settings
  config KEY=VALUE...        change settings on the current branch
  config source PATH REPOSITORY BRANCH
                             add a device, kernel or vendor source
  update                     bring in newer OkCore changes for the current branch
  keys                       make your ROM signing keys
  build [--dry-run] [--force]
                             download the source and compile
  sign                       sign the last build with your keys
  publish [FILE]             upload a signed ROM to GitHub releases
  status [USER/REPOSITORY]   show available versions and the support level

Add --yes to skip questions. Run every command except setup, create and
status USER/REPOSITORY inside your device repository.

Settings from the environment:
  OKC_TREE         folder for the Android source (needs hundreds of GB)
  OKC_JOBS         parallel compile jobs
  OKC_MIN_DISK_GB, OKC_MIN_RAM_GB   change the resource check
  OKC_KEYS         folder with your signing keys
TXT
}

# --- Settings file. Read as text; never sourced. ---
conf_get() {
  awk -v k="$2" 'index($0, k "=") == 1 { sub(/\r$/, ""); print substr($0, length(k) + 2); exit }' "$1"
}
conf_set() {
  local t; t=$(mktemp)
  K=$2 V=$3 awk 'BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"] }
    index($0, k "=") == 1 && !d { print k "=" v; d = 1; next } { print }
    END { if (!d) print k "=" v }' "$1" > "$t"
  cat "$t" > "$1"; rm -f "$t"
}
conf_check() { # FILE BRANCH
  local bad=0 line k v
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line%$'\r'}
    case $line in ''|'#'*) continue ;; esac
    k=${line%%=*}
    [[ $line == *=* && " ${CONF_KEYS[*]} " == *" $k "* ]] || { say "Unknown setting: $line" >&2; bad=1; }
  done < "$1"
  chk() {
    v=$(conf_get "$1" "$2")
    [[ $v =~ ^($3)$ ]] || { printf '%s=%s is not valid. Use %s\n' "$2" "$v" "$4" >&2; bad=1; }
  }
  chk "$1" ROM_NAME '[A-Za-z0-9][A-Za-z0-9 .-]{0,39}' 'up to 40 letters, digits, spaces, dots or dashes.'
  chk "$1" EDITION 'EMB|STND|MX' 'EMB, STND or MX.'
  chk "$1" DEVICE '[A-Za-z0-9][A-Za-z0-9_.-]*' 'the device codename.'
  chk "$1" ABI 'arm64-v8a|x86_64' 'arm64-v8a or x86_64.'
  chk "$1" MAINTAINER '[A-Za-z0-9][A-Za-z0-9-]{0,38}' 'your GitHub name.'
  chk "$1" APPS_EXTRA '[A-Za-z0-9_. +-]*' 'module names separated by spaces.'
  chk "$1" HOST_TARGET '[A-Za-z0-9-]+/[A-Za-z0-9_.-]+' 'user/repository.'
  if [ "$(conf_get "$1" EDITION)" = MX ] && [ "$2" != limitless8 ]; then
    say "MX is only built for limitless8." >&2; bad=1
  fi
  return $bad
}

# --- Hosting. local: is a folder of bare repositories, used by the tests. ---
forge_user() { case $FORGE in local:*) echo tester ;; *) gh api user --jq .login ;; esac; }
forge_email() {
  case $FORGE in local:*) echo tester@example.invalid ;;
    *) gh api user --jq '"\(.id)+\(.login)@users.noreply.github.com"' ;; esac
}
forge_exists() {
  case $FORGE in
    local:*) [ -e "${FORGE#local:}/$1.git" ] ;;
    *) local e
       if e=$(gh api "repos/$1" --jq .full_name 2>&1); then return 0; fi
       [[ $e == *"HTTP 404"* ]] || die "Could not check $1 on GitHub: $e"
       return 1 ;;
  esac
}
forge_create() {
  case $FORGE in
    local:*) git init -q --bare -b main "${FORGE#local:}/$1.git" ;;
    *) gh repo create "$1" --public --description "$2" >/dev/null ;;
  esac
}
forge_url() { case $FORGE in local:*) echo "${FORGE#local:}/$1.git" ;; *) echo "https://github.com/$1.git" ;; esac; }
forge_head() {
  case $FORGE in
    local:*) git -C "${FORGE#local:}/$1.git" rev-parse --verify -q "refs/heads/$2" ;;
    *) gh api "repos/$1/commits/$2" --jq .sha ;;
  esac
}
forge_zip() { # REPO COMMIT FILE
  case $FORGE in
    local:*) git -C "${FORGE#local:}/$1.git" archive --format=zip --prefix=source/ -o "$3" "$2" ;;
    *) gh api "repos/$1/zipball/$2" > "$3" ;;
  esac
}
forge_git() { # git, logged in through gh, without storing a token
  case $FORGE in
    local:*) git "$@" ;;
    *) git -c credential.helper= -c 'credential.helper=!gh auth git-credential' "$@" ;;
  esac
}

# Downloads one commit as a ZIP and unpacks it into an empty folder.
fetch_source() { # REPO COMMIT FOLDER
  local z="$3.zip" id
  forge_zip "$1" "$2" "$z" || die "Could not download $1 at $2."
  id=$(unzip -z "$z" | tail -n 1)
  [ "$id" = "$2" ] || die "The ZIP says it is commit '$id', but $2 was expected."
  if unzip -Z1 "$z" | grep -qE '(^/|(^|/)\.\.(/|$))'; then die "The ZIP has unsafe file paths."; fi
  mkdir -p "$3.un" "$3"
  unzip -q "$z" -d "$3.un"
  local top=("$3.un"/*)
  [ ${#top[@]} = 1 ] && [ -d "${top[0]}" ] || die "The ZIP doesn't have the expected layout."
  cp -a "${top[0]}/." "$3/"
  rm -rf "$3.un" "$z"
}
write_base() { printf 'REPO=%s\nBRANCH=%s\nCOMMIT=%s\n' "$2" "$3" "$4" > "$1/.okcore-base"; }

in_repo() {
  ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "Run this inside your device repository."
  BRANCH=$(git -C "$ROOT" symbolic-ref --short -q HEAD) || die "Switch to a version branch first, for example: git switch 5"
  [ -f "$ROOT/okcore.version" ] || die "Branch '$BRANCH' isn't a version branch. Try: git switch 5"
  CONF=$ROOT/okcore.conf
  LINEAGE=$(conf_get "$ROOT/okcore.version" LINEAGE)
}
clean_repo() { [ -z "$(git -C "$ROOT" status --porcelain)" ] || die "You have uncommitted changes. Commit them first."; }

cmd_setup() {
  local t missing=()
  for t in git gh jq zip unzip curl openssl python3 awk sha256sum; do
    if command -v "$t" >/dev/null; then say "ok       $t"; else say "missing  $t"; missing+=("$t"); fi
  done
  if command -v repo >/dev/null; then say "ok       repo"; else
    say "missing  repo (only needed to build: https://source.android.com/docs/setup/download)"; fi
  [ ${#missing[@]} = 0 ] || die "Install these with your system's package manager: ${missing[*]}"
  if gh auth status >/dev/null 2>&1; then say "ok       GitHub login: $(forge_user)"; else
    die "You aren't logged in to GitHub. Run: gh auth login"; fi
  resources "$PWD"
  say "Ready. Next: rom-build.sh create CODENAME"
}

cmd_create() {
  local dev=${1:-} user email repo dir b sha
  [[ $dev =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "Give your device's codename, for example: rom-build.sh create onclite"
  need git; need unzip
  user=$(forge_user); email=$(forge_email)
  repo=$user/okcore-rom-$dev; dir=$PWD/okcore-rom-$dev
  if forge_exists "$repo"; then die "$repo already exists. Nothing was changed."; fi
  [ ! -e "$dir" ] || die "$dir already exists. Nothing was changed. If a previous upload failed, see 'Upload failed' in the guide."
  tmpdir
  git init -q -b main "$TMP/new"
  git -C "$TMP/new" config user.name "$user"
  git -C "$TMP/new" config user.email "$email"
  cat > "$TMP/new/README.md" <<TXT
# OkCore for $dev

[OkCore](https://github.com/$BASE) for \`$dev\`, maintained by [$user](https://github.com/$user).

Each Android version has its own branch: ${VERSIONS[*]}. Finished ROMs are under Releases.

Installing a ROM can erase your phone. Back it up first.
TXT
  git -C "$TMP/new" add -A; git -C "$TMP/new" commit -qm "Start OkCore for $dev"
  for b in "${VERSIONS[@]}"; do
    say "Preparing $b"
    sha=$(forge_head "$BASE" "$b") || die "$BASE has no branch $b."
    fetch_source "$BASE" "$sha" "$TMP/src-$b"
    bash "$TMP/src-$b/cleanse.sh" --yes >/dev/null
    conf_set "$TMP/src-$b/okcore.conf" DEVICE "$dev"
    conf_set "$TMP/src-$b/okcore.conf" ABI arm64-v8a
    conf_set "$TMP/src-$b/okcore.conf" MAINTAINER "$user"
    conf_set "$TMP/src-$b/okcore.conf" HOST_TARGET "$repo"
    conf_check "$TMP/src-$b/okcore.conf" "$b" || die "The settings for $b are not valid."
    write_base "$TMP/src-$b" "$BASE" "$b" "$sha"
    git -C "$TMP/new" switch -q --orphan "$b"
    cp -a "$TMP/src-$b/." "$TMP/new/"
    git -C "$TMP/new" add -A
    git -C "$TMP/new" commit -qm "Start $b from $BASE"
  done
  git -C "$TMP/new" switch -q main
  say; say "Account:     $user"; say "Repository:  $repo (public)"; say "Branches:    main ${VERSIONS[*]}"; say "Local copy:  $dir"
  confirm "Create it?" || { say "Nothing was created."; return 1; }
  mv "$TMP/new" "$dir"
  git -C "$dir" remote add origin "$(forge_url "$repo")"
  forge_create "$repo" "OkCore for $dev" || die "Could not create $repo. Your local copy is in $dir."
  # --atomic: either every branch arrives or none does.
  forge_git -C "$dir" push -q --atomic origin main "${VERSIONS[@]}" ||
    die "$repo was created, but the upload failed and no branch was added. Your local copy is in $dir. To retry: cd there and run: git push --atomic origin --all"
  case $FORGE in local:*) ;; *) gh repo edit "$repo" --default-branch main >/dev/null ;; esac
  say "Done. Next: cd okcore-rom-$dev && git switch 5 && rom-build.sh config"
}

xml_escape() { local s=$1; s=${s//&/'&amp;'}; s=${s//</'&lt;'}; s=${s//>/'&gt;'}; printf %s "${s//\"/'&quot;'}"; }
cmd_config() {
  in_repo
  local t kv k v
  if [ "${1:-}" = source ]; then
    [ $# = 4 ] || die "Usage: rom-build.sh config source PATH REPOSITORY BRANCH"
    [[ $2 =~ ^[A-Za-z0-9_.+/-]+$ && $2 != /* && /$2/ != */../* ]] || die "PATH must be a folder inside the Android source."
    t=$(mktemp)
    # One project per line, so an existing entry for the path can be replaced.
    P="path=\"$(xml_escape "$2")\"" L="  <project path=\"$(xml_escape "$2")\" name=\"$(xml_escape "$3")\" remote=\"github\" revision=\"$(xml_escape "$4")\" />" \
      awk '/<project / && index($0, ENVIRON["P"]) { next } /<\/manifest>/ { print ENVIRON["L"] } { print }' "$ROOT/manifests/device.xml" > "$t"
    cat "$t" > "$ROOT/manifests/device.xml"; rm -f "$t"
    say "Saved in manifests/device.xml. Commit it when you're done."
    return
  fi
  if [ $# = 0 ]; then
    say "Branch $BRANCH, based on $LINEAGE"
    for k in "${CONF_KEYS[@]}"; do say "  $k=$(conf_get "$CONF" "$k")"; done
    [ -t 0 ] && [ "$YES" != 1 ] || return 0
    say "Press Enter to keep a value."
    local new=()
    for k in "${CONF_KEYS[@]}"; do
      read -r -p "$k [$(conf_get "$CONF" "$k")]: " v || break
      [ -z "$v" ] || new+=("$k=$v")
    done
    [ ${#new[@]} -gt 0 ] || { say "Nothing changed."; return 0; }
    set -- "${new[@]}"
  fi
  t=$(mktemp); cp "$CONF" "$t"
  for kv in "$@"; do
    k=${kv%%=*}; v=${kv#*=}
    [[ $kv == *=* && $kv != *$'\n'* && " ${CONF_KEYS[*]} " == *" $k "* ]] || { rm -f "$t"; die "Unknown setting: $kv"; }
    conf_set "$t" "$k" "$v"
  done
  conf_check "$t" "$BRANCH" || { rm -f "$t"; die "Nothing was changed."; }
  cat "$t" > "$CONF"; rm -f "$t"
  say "Saved in okcore.conf. Commit it when you're done."
}

cmd_update() {
  in_repo; clean_repo; tmpdir
  local repo b old new side tree out
  [ -f "$ROOT/.okcore-base" ] || die "This branch has no .okcore-base file, so it can't be updated."
  repo=$(conf_get "$ROOT/.okcore-base" REPO); b=$(conf_get "$ROOT/.okcore-base" BRANCH); old=$(conf_get "$ROOT/.okcore-base" COMMIT)
  new=$(forge_head "$repo" "$b") || die "Could not find $repo branch $b."
  if [ "$old" = "$new" ]; then say "$BRANCH is already up to date."; return; fi
  # Rebuild the old and new base as plain trees, then merge them with this branch.
  local ids=()
  for side in "$old" "$new"; do
    fetch_source "$repo" "$side" "$TMP/$side"
    bash "$TMP/$side/cleanse.sh" --yes >/dev/null
    write_base "$TMP/$side" "$repo" "$b" "$side"
    export GIT_INDEX_FILE=$TMP/index-$side
    (cd "$TMP/$side" && git --git-dir="$(git -C "$ROOT" rev-parse --absolute-git-dir)" --work-tree=. add -A -f .)
    ids+=("$(git -C "$ROOT" write-tree)")
    unset GIT_INDEX_FILE
  done
  local base theirs
  base=$(git -C "$ROOT" commit-tree -m base "${ids[0]}")
  theirs=$(git -C "$ROOT" commit-tree -m new -p "$base" "${ids[1]}")
  if ! out=$(git -C "$ROOT" merge-tree --write-tree --name-only --merge-base="$base" HEAD "$theirs"); then
    tree=${out%%$'\n'*}
    local where=$ROOT/okcore-conflicts/$BRANCH f
    rm -rf "$where"; mkdir -p "$where"
    say "You and OkCore changed the same lines in:" >&2
    while IFS= read -r f; do
      [ -n "$f" ] || break
      say "  $f" >&2; mkdir -p "$where/$(dirname "$f")"
      git -C "$ROOT" show "$tree:$f" > "$where/$f" 2>/dev/null || true
    done < <(tail -n +2 <<< "$out")
    die "Your branch wasn't changed. Marked copies are in okcore-conflicts/$BRANCH."
  fi
  tree=${out%%$'\n'*}
  git -C "$ROOT" merge -q --ff-only "$(git -C "$ROOT" commit-tree -p HEAD -m "Update OkCore base to ${new:0:12}" "$tree")"
  say "Updated $BRANCH to ${new:0:12}. Check it, then run: git push"
}

# Smallest sensible machine per version. Estimates until real builds are measured.
minimums() {
  case $1 in
    1|2|3) MIN_DISK=200 MIN_RAM=16 ;;
    4|5) MIN_DISK=230 MIN_RAM=32 ;;
    6|7) MIN_DISK=270 MIN_RAM=48 ;;
    *) MIN_DISK=300 MIN_RAM=60 ;;
  esac
  MIN_DISK=${OKC_MIN_DISK_GB:-$MIN_DISK} MIN_RAM=${OKC_MIN_RAM_GB:-$MIN_RAM}
}
resources() { # FOLDER; compressed zram isn't counted as swap
  DISK=$(df -Pk "$1" | awk 'NR==2 { print int($4 / 1048576) }')
  RAM=$(awk '/^MemTotal:/ { print int($2 / 1048576 + 0.5) }' /proc/meminfo)
  SWAP=$(awk 'NR>1 && $1 !~ /zram/ { s += $3 } END { print int(s / 1048576 + 0.5) }' /proc/swaps)
  say "Free disk: $DISK GB. Memory: $RAM GB, plus $SWAP GB of disk swap."
}

fetch_apps() { # OKCORE_FOLDER EDITION ABI
  local apps=$1/apps ed abi mod type url sum f n=0
  rm -rf "$apps"; mkdir -p "$apps"
  : > "$apps/apps.mk"; : > "$apps/Android.bp"
  while IFS=$'\t' read -r ed abi mod type url sum; do
    case $ed in ''|'#'*) continue ;; esac
    if [[ ",$ed," != *",$2,"* ]] || [[ $abi != any && $abi != "$3" ]]; then continue; fi
    [[ $url == https://* || ( $FORGE == local:* && $url == file://* ) ]] || die "$mod must be downloaded over https."
    f=$apps/$mod.$type
    curl -fsSL --retry 3 -o "$f" "$url" || die "Could not download $mod."
    [ "$(sha256sum < "$f" | cut -d' ' -f1)" = "$sum" ] || { rm -rf "$apps"; die "$mod doesn't match its checksum. The download was deleted."; }
    case $type in
      bundle) # DroidCore's own package for ROM builders
        mkdir "$apps/$mod"
        unzip -q "$f" DroidCoreServices.apk additional_repos.json Android.bp droidcore.mk -d "$apps/$mod"; rm -f "$f"
        # shellcheck disable=SC2016
        printf '$(call inherit-product, vendor/okcore/apps/%s/droidcore.mk)\n' "$mod" >> "$apps/apps.mk" ;;
      apk) # presigned keeps the app's own signature
        printf 'android_app_import {\n    name: "%s",\n    apk: "%s.apk",\n    presigned: true,\n    dex_preopt: { enabled: false },\n}\n' "$mod" "$mod" >> "$apps/Android.bp"
        printf 'PRODUCT_PACKAGES += %s\n' "$mod" >> "$apps/apps.mk" ;;
      *) die "Unknown app type: $type" ;;
    esac
    say "Included $mod"; n=$((n + 1))
  done < "$1/apps.tsv"
  [ $n -gt 0 ] || say "No DroidCore apps in this edition."
}

cmd_build() {
  local dry=0 force=0 a
  for a in "$@"; do case $a in --dry-run) dry=1 ;; --force) force=1 ;; *) die "Unknown option: $a" ;; esac; done
  in_repo
  conf_check "$CONF" "$BRANCH" || die "Fix okcore.conf first."
  local dev abi ed name tree out target jobs p proj ok=1
  dev=$(conf_get "$CONF" DEVICE); abi=$(conf_get "$CONF" ABI); ed=$(conf_get "$CONF" EDITION); name=$(conf_get "$CONF" ROM_NAME)
  tree=$(realpath -m "${OKC_TREE:-$(dirname "$ROOT")/okcore-source-$LINEAGE}"); out=$ROOT/out
  jobs=${OKC_JOBS:-$(nproc)}; [[ $jobs =~ ^[0-9]+$ ]] || die "OKC_JOBS must be a number."
  if [ -e "$tree/.repo" ] && [ "$(cat "$tree/.okcore-tree" 2>/dev/null)" != "$LINEAGE" ]; then
    die "$tree belongs to another project or version. Set OKC_TREE to a different folder."
  fi
  target='target-files-package'; [ ! -d "$ROOT/emulator" ] || target='emulator-image'
  say "$(conf_get "$ROOT/okcore.version" NAME) $ed for $dev, from $LINEAGE"
  say "Android source: $tree"
  if [ $dry = 1 ]; then
    say "Steps:"
    say "  1. check disk and memory"
    say "  2. repo init, branch $LINEAGE, without old history"
    say "  3. repo sync"
    say "  4. add OkCore and its apps"
    say "  5. apply patches"
    say "  6. compile $target with $jobs jobs"
    say "  7. copy the result to out/"
    return
  fi
  minimums "$BRANCH"
  p=$tree; while [ ! -d "$p" ]; do p=$(dirname "$p"); done
  resources "$p"
  # Sources that are already here have used part of the space.
  [ ! -e "$tree/.repo" ] || MIN_DISK=$((MIN_DISK / 2))
  [ "$DISK" -ge "$MIN_DISK" ] || { say "At least $MIN_DISK GB of free disk is recommended." >&2; ok=0; }
  [ $((RAM + SWAP)) -ge "$MIN_RAM" ] || { say "At least $MIN_RAM GB of memory plus swap is recommended." >&2; ok=0; }
  if [ $ok = 0 ]; then [ $force = 1 ] || die "Nothing was downloaded. To try anyway, add --force."; warn "Continuing anyway."; fi
  need repo; need curl; need unzip; need python3
  mkdir -p "$tree" "$out"
  printf '%s\n' "$LINEAGE" > "$tree/.okcore-tree"
  cd "$tree"
  repo init -u https://github.com/LineageOS/android.git -b "$LINEAGE" --depth=1 --git-lfs --no-clone-bundle < /dev/null
  mkdir -p .repo/local_manifests
  cp "$ROOT"/manifests/*.xml .repo/local_manifests/
  # Undo the last build's patches, so they aren't applied twice.
  if [ -f .okcore-patched ]; then
    while IFS= read -r proj; do [ ! -d "$proj" ] || git -C "$proj" am --abort 2>/dev/null || true; done < .okcore-patched
  fi
  repo sync -c -j4 --no-tags --no-clone-bundle --optimized-fetch --force-sync -d
  rm -f .okcore-patched
  [ ! -e vendor/extra ] || [ -e vendor/extra/.okcore ] || die "vendor/extra is used by something else in this source."
  rm -rf vendor/okcore vendor/extra; mkdir -p vendor/extra
  cp -a "$ROOT/vendor/okcore" vendor/okcore
  [ ! -d "$ROOT/emulator" ] || cp -a "$ROOT/emulator" vendor/okcore/emulator
  touch vendor/extra/.okcore
  # shellcheck disable=SC2016
  printf '$(call inherit-product, vendor/okcore/okcore.mk)\n' > vendor/extra/product.mk
  { printf 'PRODUCT_PRODUCT_PROPERTIES += \\\n    ro.okcore.edition=%s \\\n    ro.okcore.maintainer=%s\n' "$ed" "$(conf_get "$CONF" MAINTAINER)"
    printf '# ROM name: %s\n' "$name"
    a=$(conf_get "$CONF" APPS_EXTRA); [ -z "$a" ] || printf 'PRODUCT_PACKAGES += %s\n' "$a"
  } > vendor/okcore/config.mk
  fetch_apps "$tree/vendor/okcore" "$ed" "$abi"
  while IFS= read -r p; do
    proj=$(dirname "${p#"$ROOT/patches/"}")
    [ -d "$proj" ] || die "Patch ${p#"$ROOT/"} is for $proj, which isn't in the source."
    printf '%s\n' "$proj" >> .okcore-patched
    git -C "$proj" -c user.name=OkCore -c user.email=okcore@example.invalid am -q "$p" ||
      { git -C "$proj" am --abort || true; die "Patch ${p#"$ROOT/"} doesn't fit this source."; }
  done < <(find "$ROOT/patches" -name '*.patch' | sort)
  # LineageOS's build scripts don't work with this script's strict settings.
  DEV=$dev JOBS=$jobs EMU=$([ -d "$ROOT/emulator" ] && echo 1 || echo 0) bash -c '
    source build/envsetup.sh && breakfast "$DEV" || exit 1
    if [ "$EMU" = 1 ]; then mka -j"$JOBS"; else mka -j"$JOBS" target-files-package otatools; fi' ||
    die "The build failed. Look for the first error above. Logs: $tree/out/error.log"
  if [ -d "$ROOT/emulator" ]; then
    say "Emulator build finished. To start it: cd $tree, source build/envsetup.sh, breakfast $dev, emulator"
    return
  fi
  a=$(find "out/target/product/$dev/obj/PACKAGING/target_files_intermediates" -maxdepth 1 -name '*.zip' -printf '%T@ %p\n' | sort -n | tail -1 | cut -d' ' -f2-)
  [ -n "$a" ] || die "The build finished, but its target-files ZIP wasn't found."
  cp "$a" "$out/OkCore-$BRANCH-$ed-$dev-unsigned-target_files.zip"
  say "Built. Next: rom-build.sh sign"
}

cmd_keys() {
  need openssl
  [ ! -e "$KEYS" ] || die "$KEYS already exists. Nothing was changed."
  say "This makes your ROM signing keys in $KEYS."
  say "Back them up somewhere safe. Without them, users can't update to your later ROMs."
  confirm "Continue?" || return 1
  local k
  (
    umask 077; mkdir -p "$KEYS"
    for k in releasekey platform shared media networkstack testkey bluetooth sdk_sandbox nfc verity cyngn-app; do
      openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 10000 -subj "/CN=OkCore $k" \
        -keyout "$KEYS/$k.pem" -out "$KEYS/$k.x509.pem" 2>/dev/null
      openssl pkcs8 -topk8 -nocrypt -outform DER -in "$KEYS/$k.pem" -out "$KEYS/$k.pk8"
      rm -f "$KEYS/$k.pem"
    done
  )
  say "Done. These keys have no password, so keep the folder private."
}

cmd_sign() {
  in_repo
  local dev ed tree in out tool date
  dev=$(conf_get "$CONF" DEVICE); ed=$(conf_get "$CONF" EDITION)
  tree=$(realpath -m "${OKC_TREE:-$(dirname "$ROOT")/okcore-source-$LINEAGE}")
  in=$ROOT/out/OkCore-$BRANCH-$ed-$dev-unsigned-target_files.zip
  [ -f "$in" ] || die "There is no finished build to sign. Run: rom-build.sh build"
  [ -f "$KEYS/releasekey.pk8" ] || die "You have no signing keys. Run: rom-build.sh keys"
  date=$(date -u +%Y%m%d); out=$ROOT/out/OkCore-$BRANCH-$ed-$dev-$date.zip
  find_tool() {
    for tool in "$tree/out/host/linux-x86/bin/$1" "$tree/build/make/tools/releasetools/$1" "$tree/build/make/tools/releasetools/$1.py"; do
      [ ! -x "$tool" ] || { printf %s "$tool"; return; }
    done; die "$1 wasn't found in $tree."
  }
  case $BRANCH in 1|2) ;; *) warn "APEX modules keep their test payload keys for now. See the Signing keys page." ;; esac
  local signer maker; signer=$(find_tool sign_target_files_apks); maker=$(find_tool ota_from_target_files)
  (cd "$tree" && PATH=$tree/out/host/linux-x86/bin:$PATH "$signer" -o -d "$KEYS" "$in" "$ROOT/out/signed-target_files.zip" &&
    PATH=$tree/out/host/linux-x86/bin:$PATH "$maker" -k "$KEYS/releasekey" "$ROOT/out/signed-target_files.zip" "$out") || die "Signing failed."
  (cd "$ROOT/out" && sha256sum "$(basename "$out")" > "$(basename "$out").sha256")
  say "Signed: $out"; say "Test it on your phone before you publish it."
}

cmd_publish() {
  in_repo; need jq; need openssl
  local zip=${1:-} ed dev repo base cert tag size secret
  ed=$(conf_get "$CONF" EDITION); dev=$(conf_get "$CONF" DEVICE); repo=$(conf_get "$CONF" HOST_TARGET)
  conf_check "$CONF" "$BRANCH" || die "Fix okcore.conf first."
  [ "$ed" != EMB ] || die "EMB builds are never published. Each organization builds its own."
  if [ -z "$zip" ]; then zip=$(find "$ROOT/out" -maxdepth 1 -name "OkCore-$BRANCH-$ed-$dev-[0-9]*.zip" 2>/dev/null | sort | tail -1); fi
  [ -n "$zip" ] && [ -f "$zip" ] || die "There is no signed ROM to publish. Run: rom-build.sh sign"
  base=$(basename "$zip")
  [[ $base =~ ^OkCore-$BRANCH-$ed-$dev-([0-9]{8})\.zip$ ]] || die "$base doesn't match this branch's settings (expected OkCore-$BRANCH-$ed-$dev-DATE.zip)."
  tag=okc$BRANCH-$ed-${BASH_REMATCH[1]}
  secret=$(git -C "$ROOT" ls-files | grep -E '\.(pk8|p12|jks|keystore)$' || true)
  [ -n "$secret" ] || secret=$(git -C "$ROOT" grep -lE 'BEGIN ([A-Z]+ )*PRIVATE KEY' -- . || true)
  [ -z "$secret" ] || die "Your repository contains a private key: $secret. Remove it and make new keys."
  [ -f "$zip.sha256" ] && [ "$(cut -d' ' -f1 "$zip.sha256")" = "$(sha256sum < "$zip" | cut -d' ' -f1)" ] || die "$base doesn't match its .sha256 file."
  cert=$(unzip -p "$zip" META-INF/com/android/otacert 2>/dev/null | openssl x509 -noout -fingerprint -sha256 2>/dev/null | sed 's/.*=//; s/://g' || true)
  [ -n "$cert" ] || die "$base isn't a signed ROM."
  [ "$cert" != "$TESTKEY" ] || die "$base is signed with Android's public test key. Sign it with your own keys."
  size=$(stat -c %s "$zip")
  [ "$size" -lt "${OKC_MAX_BYTES:-2147483648}" ] || die "$base is 2 GB or larger, which GitHub doesn't accept. Host it elsewhere."
  tmpdir
  jq -n --arg f "$base" --arg id "$(cut -d' ' -f1 "$zip.sha256")" --arg v "${LINEAGE#lineage-}" --arg t "$ed" \
    --arg u "https://github.com/$repo/releases/download/$tag/$base" --argjson s "$size" --argjson d "$(date -u -d "${BASH_REMATCH[1]}" +%s)" \
    '{response:[{datetime:$d,filename:$f,id:$id,romtype:$t,size:$s,url:$u,version:$v}]}' > "$TMP/update.json"
  say "Repository:  $repo"; say "Release:     $tag"; say "Files:       $base, $base.sha256, update.json"
  confirm "Have you started this ROM on a real $dev, and do you want to publish it?" || { say "Nothing was published."; return 1; }
  case $FORGE in
    local:*) mkdir "${FORGE#local:}/$tag"; cp "$zip" "$zip.sha256" "$TMP/update.json" "${FORGE#local:}/$tag/" ;;
    *) gh release create "$tag" -R "$repo" --target "$BRANCH" --title "$(conf_get "$CONF" ROM_NAME) $BRANCH $ed for $dev" \
         --notes "Installing a ROM can erase your phone. Back it up first." "$zip" "$zip.sha256" "$TMP/update.json" ;;
  esac
  say "Published $tag."
}

support_level() { # TOTAL ON_TIME: late versions count only up to Stable
  local n=$2; [ "$n" -ge 6 ] || { n=$1; [ "$n" -le 5 ] || n=5; }
  case $n in
    8|7) echo "Supported and Mainstream" ;; 6) echo Supported ;; 5) echo Stable ;;
    4|3|2) echo "Early progress" ;; 1) echo Newborn ;; *) echo Unsupported ;;
  esac
}
cmd_status() {
  local repo=${1:-} b tags opened day total=0 ontime=0 note
  if [ -z "$repo" ]; then in_repo; repo=$(conf_get "$CONF" HOST_TARGET); fi
  case $FORGE in
    local:*) tags=$(cd "${FORGE#local:}" && find . -maxdepth 1 -name 'okc*' -printf '%f\n') ;;
    *) tags=$(gh api --paginate "repos/$repo/releases" --jq '.[] | select(.draft | not) | .tag_name') || die "Could not read $repo." ;;
  esac
  say "$repo"
  opened=$(date -u -d "${OKC_OPENED:-2026-12-30} + 21 days" +%Y%m%d)
  for b in "${VERSIONS[@]}"; do
    day=$(sed -n "s/^okc$b-STND-\([0-9]\{8\}\)$/\1/p" <<< "$tags" | sort | head -1)
    if [ -z "$day" ]; then note="none"; else
      total=$((total + 1)); note="first published $day"
      if [ "$day" -le "$opened" ]; then ontime=$((ontime + 1)); else note+=" (late)"; fi
    fi
    printf '  %-11s %s\n' "$b" "$note"
  done
  say "Standard versions: $total of 8. Level: $(support_level "$total" "$ontime")"
}

menu() {
  local c d
  PS3='Choose a number: '
  select c in setup create config update keys build sign publish status quit; do
    case $c in
      '') continue ;;
      quit) return ;;
      create) read -r -p "Device codename: " d; (cmd_create "$d") || true ;;
      *) ("cmd_$c") || true ;;
    esac
    say
  done
}

main() {
  local args=() a cmd
  for a in "$@"; do if [ "$a" = --yes ]; then YES=1; else args+=("$a"); fi; done
  set -- ${args[@]+"${args[@]}"}
  if [ $# = 0 ]; then
    [ -t 0 ] || { usage >&2; exit 2; }
    menu; return
  fi
  cmd=$1; shift
  case $cmd in
    -h|--help|help) usage ;;
    setup|create|config|update|keys|build|sign|publish|status) "cmd_$cmd" "$@" ;;
    *) printf 'Unknown command: %s\n\n' "$cmd" >&2; usage >&2; exit 2 ;;
  esac
}
if [ "${BASH_SOURCE[0]}" = "$0" ]; then main "$@"; fi
