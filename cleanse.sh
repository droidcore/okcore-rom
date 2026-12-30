#!/usr/bin/env bash
# Removes emulator support from this folder. Usage: cleanse.sh [--list] [--yes]
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
yes=0 list=0
for a in "$@"; do
  case $a in
    --yes) yes=1 ;;
    --list) list=1 ;;
    *) echo "Usage: cleanse.sh [--list] [--yes]" >&2; exit 2 ;;
  esac
done

marked=()
for f in okcore.conf manifests/*.xml vendor/okcore/*.mk; do
  [ -f "$f" ] || continue
  grep -q 'okcore-emulator \(begin\|end\)' "$f" || continue
  # Every begin needs its end before anything is changed.
  awk '/okcore-emulator begin/{if(o)exit 1;o=1} /okcore-emulator end/{if(!o)exit 1;o=0} END{if(o)exit 1}' "$f" ||
    { echo "The okcore-emulator markers in $f don't match up. Nothing was changed." >&2; exit 2; }
  marked+=("$f")
done
if [ ! -e emulator ] && [ ${#marked[@]} = 0 ]; then echo "No emulator support here. Nothing to do."; exit 0; fi

echo "This removes:"
if [ -e emulator ]; then echo "  emulator/"; fi
for f in "${marked[@]}"; do echo "  the emulator lines in $f"; done
if [ $list = 1 ]; then exit 0; fi
if [ -e .git ] && [ -n "$(git status --porcelain)" ]; then
  echo "You have uncommitted changes. Commit them first. Nothing was changed." >&2; exit 2
fi
if [ $yes = 0 ]; then
  read -r -p "Continue? [y/N] " answer || answer=n
  case $answer in y|Y|yes) ;; *) echo "Nothing was changed."; exit 1 ;; esac
fi
for f in "${marked[@]}"; do
  t=$(mktemp)
  sed '/okcore-emulator begin/,/okcore-emulator end/d' "$f" > "$t"
  cat "$t" > "$f"; rm -f "$t"
done
rm -rf ./emulator
echo "Emulator support removed."
