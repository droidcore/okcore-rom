#!/usr/bin/env bash
# Offline tests. Usage: tests/test.sh BASE_REPOSITORY_FOLDER
# Everything happens in a temporary folder; no website or account is used.
set -uo pipefail
here=$(cd -- "$(dirname -- "$0")/.." && pwd)
base=$(cd -- "${1:?Give the folder of an okcore-rom clone}" && pwd)
top=$(mktemp -d); trap 'rm -rf "$top"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
rb() { "$here/rom-build.sh" "$@"; }
ok() { local m=$1; shift; if "$@" >"$W/log" 2>&1; then echo "ok   $m"; else echo "FAIL $m"; sed 's/^/     /' "$W/log" | tail -5; fi; }
no() { local m=$1; shift; if "$@" >"$W/log" 2>&1; then echo "FAIL $m"; else echo "ok   $m"; fi; }
has() { grep -qF -- "$1" "$W/log" && echo "ok   says: $1" || { echo "FAIL should say: $1"; tail -5 "$W/log"; }; }
forge() { # a workspace with a space in its path, and a stand-in for GitHub
  W="$top/$1/my roms"; F="$top/$1/forge"; mkdir -p "$W" "$F/droidcore"
  git clone -q --bare "$base" "$F/droidcore/okcore-rom.git"
  export OKC_FORGE=local:$F OKC_KEYS=$top/$1/keys; cd "$W" || exit 1
}
device() { forge "$1"; rb --yes create onclite >/dev/null 2>&1 || echo "FAIL create for $1"; cd "$W/okcore-rom-onclite" || exit 1; git switch -q "$2"; }

t_create() {
  forge create
  no "answering no creates nothing" bash -c "echo n | '$here/rom-build.sh' create onclite"
  ok "nothing on the server" test ! -e "$F/tester"
  ok "create" rb --yes create onclite
  local r="$F/tester/okcore-rom-onclite.git" b
  ok "nine branches" test "$(git -C "$r" for-each-ref refs/heads | wc -l)" = 9
  for b in 1 2 3 4 5 6 7 limitless8; do
    git -C "$r" grep -q okcore-emulator "$b" -- okcore.conf manifests vendor/okcore/okcore.mk && echo "FAIL $b has emulator lines"
    git -C "$r" cat-file -e "$b:emulator" 2>/dev/null && echo "FAIL $b has emulator/"
    [ "$(git -C "$r" show "$b:.okcore-base" | sed -n 's/COMMIT=//p')" = "$(git -C "$base" rev-parse "$b" 2>/dev/null || git -C "$base" rev-parse "origin/$b")" ] || echo "FAIL $b base commit"
    git -C "$r" show "$b:okcore.conf" | grep -qx DEVICE=onclite || echo "FAIL $b device"
  done
  ok "cleanse.sh stays executable" bash -c "git -C '$r' ls-tree 5 cleanse.sh | grep -q ^100755"
  no "an existing repository is refused" rb --yes create onclite; has "already exists"
  no "a bad codename is refused" rb --yes create '../x'
  mkdir "$top/create/bin"; printf '#!/bin/sh\nfor a; do [ "$a" = push ] && exit 1; done\nexec %s "$@"\n' "$(command -v git)" > "$top/create/bin/git"; chmod +x "$top/create/bin/git"
  no "a failed upload is reported" env PATH="$top/create/bin:$PATH" "$here/rom-build.sh" --yes create other; has "no branch was added"
  ok "the local copy is kept" test -d "$W/okcore-rom-other/.git"
}
t_config() {
  device config 5
  ok "save a value" rb config ROM_NAME="My ROM" HOST_TARGET=me/x
  ok "value is there" grep -qx 'ROM_NAME=My ROM' okcore.conf
  ok "comments are kept" grep -q '^# Your ROM settings' okcore.conf
  cp okcore.conf before
  # shellcheck disable=SC2016
  no "shell code is refused" rb config 'ROM_NAME=$(touch PWNED)'
  no "MX is refused on 5" rb config EDITION=MX
  no "unknown setting is refused" rb config NOPE=1
  ok "refused values change nothing" cmp okcore.conf before
  # shellcheck disable=SC2016
  printf 'ROM_NAME=$(touch PWNED)\n' > evil; cat okcore.conf >> evil; cp evil okcore.conf
  no "shell code in the file is refused" rb build --dry-run
  ok "and never runs" test ! -e PWNED
  sed 's/$/\r/' before > okcore.conf
  ok "Windows line endings work" rb build --dry-run
  cp before okcore.conf
  ok "add a source" rb config source device/xiaomi/onclite LineageOS/android_device_xiaomi_onclite lineage-21
  ok "add it again" rb config source device/xiaomi/onclite 'LineageOS/a&b' lineage-21
  ok "one entry, valid XML" python3 -c "import xml.etree.ElementTree as e; p=e.parse('manifests/device.xml').findall('project'); assert len(p)==1 and p[0].get('name')=='LineageOS/a&b'"
  no "a path outside the source is refused" rb config source ../../x a b
  git switch -qf limitless8; ok "MX is allowed on limitless8" rb config EDITION=MX
}
t_update() {
  device update 5
  ok "up to date" rb update; has "already up to date"
  git clone -q "$F/droidcore/okcore-rom.git" "$top/update/up"
  up() { git -C "$top/update/up" "$@"; }
  up switch -q 5; echo '# new' >> "$top/update/up/vendor/okcore/okcore.mk"; echo x >> "$top/update/up/emulator/emulator.mk"; up commit -qam up; up push -q
  sed -i 's/^ROM_NAME=.*/ROM_NAME=Mine/' okcore.conf
  no "uncommitted changes are refused" rb update; has "uncommitted"
  git commit -qam mine
  ok "update" rb update
  ok "upstream change arrived" grep -qx '# new' vendor/okcore/okcore.mk
  ok "own change kept" grep -qx ROM_NAME=Mine okcore.conf
  ok "no emulator came back" test ! -e emulator
  ok "nothing left uncommitted" test -z "$(git status --porcelain)"
  ok "second update has nothing to do" rb update; has "already up to date"
  sed -i 's/^ROM_NAME=.*/ROM_NAME=Theirs/' "$top/update/up/okcore.conf"; up commit -qam clash; up push -q
  local h; h=$(git rev-parse HEAD)
  no "a conflict stops" rb update; has "okcore.conf"
  ok "branch unchanged" test "$h" = "$(git rev-parse HEAD)" -a -z "$(git status --porcelain)"
  ok "marked copy is there" grep -q '<<<<<<<' okcore-conflicts/5/okcore.conf
}
t_cleanse() {
  forge cleanse; git clone -q -b 3 "$F/droidcore/okcore-rom.git" "$W/a"; cp -a "$W/a" "$W/b"; cd "$W/a" || exit 1
  ok "--list" ./cleanse.sh --list; ok "changes nothing" test -z "$(git status --porcelain)"
  echo x > dirty; no "uncommitted changes are refused" ./cleanse.sh --yes; ok "still there" test -d emulator; rm dirty
  ok "--yes" ./cleanse.sh --yes; ok "folder is gone" test ! -e emulator
  ok "only marked lines went" bash -c "! git diff -- vendor manifests | grep -E '^\+[^+]'"
  ok "again does nothing" ./cleanse.sh --yes; has "Nothing to do"
  sed -i '/okcore-emulator end/d' "$W/b/vendor/okcore/okcore.mk"; git -C "$W/b" commit -qam x
  no "broken markers are refused" "$W/b/cleanse.sh" --yes; ok "and nothing changed" test -d "$W/b/emulator"
  if command -v pwsh >/dev/null; then
    git clone -q -b 3 "$F/droidcore/okcore-rom.git" "$W/c"
    ok "Windows script" env OKC_BAT="$W/c/cleanse.bat" OKC_ARGS=/yes pwsh -NoProfile -Command "iex ((Get-Content -Raw -LiteralPath \$env:OKC_BAT) -split '#PS'+'#')[-1]"
    ok "gives the same result" diff -r -x .git "$W/a" "$W/c"
  else echo "skip Windows script (PowerShell isn't installed)"; fi
}
t_build() {
  device build 5; export OKC_TREE="$top/build/src"
  ok "--dry-run" rb build --dry-run; ok "downloads nothing" test ! -e "$OKC_TREE"
  no "too little disk stops" env OKC_MIN_DISK_GB=9999999 "$here/rom-build.sh" build; has "Nothing was downloaded"
  no "too little memory stops" env OKC_MIN_DISK_GB=0 OKC_MIN_RAM_GB=99999 "$here/rom-build.sh" build
  mkdir -p "$OKC_TREE/.repo"; no "another project's source is refused" rb build; has "belongs to another project"
  rm -r "$OKC_TREE"; mkdir -p "$top/build/bin" "$top/build/web"
  # A stand-in for repo, LineageOS and its build.
  cat > "$top/build/bin/repo" <<'R'
#!/bin/sh
[ "$1" = init ] && mkdir -p .repo && exit 0
mkdir -p build frameworks/base; [ -d frameworks/base/.git ] || { git init -q frameworks/base; echo a > frameworks/base/f; git -C frameworks/base add f; git -C frameworks/base commit -qm a; }
cat > build/envsetup.sh <<'E'
breakfast() { echo "breakfast $1" >> calls; D=$1; }
mka() { echo "mka $*" >> calls; p=out/target/product/$D/obj/PACKAGING/target_files_intermediates; mkdir -p "$p"; echo tf > "$p/x-target_files.zip"; }
E
R
  chmod +x "$top/build/bin/repo"
  printf 'svc' > "$top/build/web/DroidCoreServices.apk"; echo '{}' > "$top/build/web/additional_repos.json"; echo bp > "$top/build/web/Android.bp"; echo mk > "$top/build/web/droidcore.mk"; echo fd > "$top/build/web/fd.apk"
  (cd "$top/build/web" && zip -q b.zip DroidCoreServices.apk additional_repos.json Android.bp droidcore.mk)
  h() { sha256sum < "$1" | cut -d' ' -f1; }
  printf 'STND,MX\tany\tDroidCoreServices\tbundle\tfile://%s\t%s\nSTND,MX\tany\tOkCoreFDroid\tapk\tfile://%s\t%s\nMX\tany\tOnlyMax\tapk\tfile:///none\t0\n' "$top/build/web/b.zip" "$(h "$top/build/web/b.zip")" "$top/build/web/fd.apk" "$(h "$top/build/web/fd.apk")" > vendor/okcore/apps.tsv
  export PATH="$top/build/bin:$PATH" OKC_MIN_DISK_GB=0 OKC_MIN_RAM_GB=0 OKC_JOBS=2
  ok "build with stand-ins" rb build
  ok "unsigned result" test -f out/OkCore-5-STND-onclite-unsigned-target_files.zip
  ok "right commands" bash -c "grep -qx 'breakfast onclite' '$OKC_TREE/calls' && grep -qx 'mka -j2 target-files-package otatools' '$OKC_TREE/calls'"
  ok "OkCore is hooked in" grep -q vendor/okcore/okcore.mk "$OKC_TREE/vendor/extra/product.mk"
  ok "F-Droid is included, Max apps aren't" bash -c "grep -q OkCoreFDroid '$OKC_TREE/vendor/okcore/apps/apps.mk' && ! grep -q OnlyMax '$OKC_TREE/vendor/okcore/apps/apps.mk'"
  mkdir -p patches/frameworks/base; echo nonsense > patches/frameworks/base/1.patch
  no "a bad patch stops" rb build; has "doesn't fit"; rm patches/frameworks/base/1.patch
  echo tampered >> "$top/build/web/fd.apk"; no "a changed app stops" rb build; has "checksum"
  ok "and is deleted" test ! -e "$OKC_TREE/vendor/okcore/apps"
  rb config EDITION=EMB >/dev/null; ok "EMB has no apps" rb build; has "No DroidCore apps"
  no "sign without keys stops" rb sign
}
t_publish() {
  device publish 5; mkdir -p out z/META-INF/com/android
  ok "make keys" rb --yes keys; ok "keys are private" test "$(stat -c %a "$OKC_KEYS")" = 700
  no "keys aren't overwritten" rb --yes keys
  local n=OkCore-5-STND-onclite-20270101.zip
  mk() { cp "$1" z/META-INF/com/android/otacert; rm -f "out/$n"; (cd z && zip -qr "../out/$n" .); (cd out && sha256sum "$n" > "$n.sha256"); }
  mk "$OKC_KEYS/releasekey.x509.pem"
  no "a private key in the repository stops" bash -c "cp '$OKC_KEYS/releasekey.pk8' k.pk8; git add -f k.pk8; '$here/rom-build.sh' --yes publish"; has "private key"; git rm -qf --cached k.pk8; rm k.pk8
  no "2 GB limit" env OKC_MAX_BYTES=10 "$here/rom-build.sh" --yes publish
  no "answering no publishes nothing" bash -c "echo n | '$here/rom-build.sh' publish"; ok "nothing uploaded" test ! -e "$F/okc5-STND-20270101"
  ok "publish" rb --yes publish
  ok "update.json" jq -e --arg f "$n" '.response[0] | .filename==$f and .version=="21.0"' "$F/okc5-STND-20270101/update.json"
  echo bad > "out/$n.sha256"; no "a wrong checksum stops" rb --yes publish
  printf x > z/META-INF/com/android/otacert; mk z/META-INF/com/android/otacert 2>/dev/null; no "an unsigned ROM stops" rb --yes publish
  rb config EDITION=EMB >/dev/null; no "EMB is never published" rb --yes publish; has "never published"
  ok "status" rb status tester/x; has "Standard versions: 1 of 8. Level: Newborn"
  # shellcheck source=/dev/null
  source "$here/rom-build.sh"; set +e
  local i got=''; for i in 0 1 2 3 4 5 6 7 8; do got+="$(support_level $i $i)|"; done
  ok "levels" test "$got" = "Unsupported|Newborn|Early progress|Early progress|Early progress|Stable|Supported|Supported and Mainstream|Supported and Mainstream|"
  ok "late versions stop at Stable" test "$(support_level 8 5)" = Stable
}
t_cli() {
  forge cli
  ok "--help" rb --help; no "unknown command" rb nope
  ok "no terminal doesn't hang" bash -c "timeout 5 '$here/rom-build.sh' </dev/null; [ \$? = 2 ]"
  no "outside a repository" rb build; has "inside your device repository"
}
for t in create config update cleanse build publish cli; do ( W=$top; "t_$t" ) > "$top/$t.out" 2>&1 & done; wait
for t in create config update cleanse build publish cli; do echo "== $t"; cat "$top/$t.out"; done | tee "$top/all"
echo; echo "$(grep -c '^ok' "$top/all") passed, $(grep -c '^FAIL' "$top/all") failed, $(grep -c '^skip' "$top/all") skipped"
! grep -q '^FAIL' "$top/all"
