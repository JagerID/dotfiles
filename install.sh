#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
target="${HOME}"
pkgs=(common)

usage() {
  echo "Usage: $0 [niri|hypr] [--restow|-R] [--ly]"
  echo "  default compositor packages: none (pass niri or hypr)"
  echo "  --ly  also sudo-stow ly into /"
}

restow=()
do_ly=0
comp=""

for arg in "$@"; do
  case "$arg" in
    niri|hypr) comp="$arg" ;;
    -R|--restow) restow=(-R) ;;
    --ly) do_ly=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown arg: $arg"; usage; exit 1 ;;
  esac
done

[[ -n "$comp" ]] && pkgs+=("$comp")

echo "stow ${restow[*]:-} -> $target : ${pkgs[*]}"
stow "${restow[@]}" -v -t "$target" "${pkgs[@]}"

if (( do_ly )); then
  echo "sudo stow ly -> /"
  sudo stow "${restow[@]}" -v -t / ly
fi
