#!/usr/bin/env bash
# Verify the Windows data pack on a fresh disposable profile, outside the project.
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || (${2:-} != "" && ${2:-} != "--require-art") ]]; then
  printf 'Usage: %s path/to/EchoesOfTheVeil.pck [--require-art]\n' "$0" >&2
  exit 2
fi

pack="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
[[ -f "$pack" ]] || { printf 'Missing package: %s\n' "$pack" >&2; exit 2; }
probe="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/export_package_probe.gd"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp"/{outside,data,cache,config}
cd "$tmp/outside"
export XDG_DATA_HOME="$tmp/data" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config"
export APPDATA="$tmp/data" LOCALAPPDATA="$tmp/data"

for mode in seed resume legacy; do
  args=("$mode")
  [[ ${2:-} != "--require-art" ]] || args+=(require-art)
  "${GODOT:-godot}" --headless --fixed-fps 60 --main-pack "$pack" --script "$probe" -- "${args[@]}" 2>&1 | tee "$tmp/$mode.log"
  grep -Fxq 'PACKAGE: 0 failed' "$tmp/$mode.log"
  if grep -Eq 'SCRIPT ERROR|PACKAGE FAIL|^ERROR: (DataFiles:|Cannot open|Failed loading)' "$tmp/$mode.log"; then
    exit 1
  fi
done
