#!/usr/bin/env bash
# Sample top strip of wallpaper luminance → dark|light for eww text contrast.

set -euo pipefail

img=""
if command -v awww >/dev/null 2>&1; then
	img=$(awww query --namespace wallpaper 2>/dev/null \
		| grep -oP 'image:\s*\K\S+' \
		| head -n1 \
		| tr -d '\r\n')
fi

if [[ -z "${img}" || ! -f "${img}" ]]; then
	echo dark
	exit 0
fi

# Crop to the top band where islands sit, then downsample.
tone=$(ffmpeg -nostdin -hide_banner -loglevel error -i "${img}" \
	-vf "crop=iw:ih*0.18:0:0,scale=32:8:flags=area" -frames:v 1 \
	-f rawvideo -pix_fmt rgb24 - \
	| python3 -c '
import sys
b = sys.stdin.buffer.read()
if len(b) < 3:
    print("dark")
    raise SystemExit
n = len(b) // 3
acc = 0.0
for i in range(0, n * 3, 3):
    r, g, bl = b[i], b[i + 1], b[i + 2]
    acc += 0.2126 * r + 0.7152 * g + 0.0722 * bl
avg = acc / n
print("light" if avg >= 138 else "dark")
' 2>/dev/null | tr -d '\r\n') || tone=dark

case "${tone}" in
	light|dark) printf '%s\n' "${tone}" ;;
	*) printf 'dark\n' ;;
esac
