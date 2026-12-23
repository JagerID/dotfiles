#!/bin/bash
set -euo pipefail

raw=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || echo "Volume: 0")
pct=$(printf '%s' "$raw" | awk '{printf "%d", $2 * 100}')
mute=false
printf '%s' "$raw" | grep -q MUTED && mute=true

sink=$(pactl get-default-sink 2>/dev/null || true)
desc=""
if [ -n "${sink:-}" ]; then
	desc=$(pactl list sinks 2>/dev/null | awk -v s="$sink" '
		$1=="Name:" && $2==s {found=1}
		found && $1=="Description:" {$1=""; sub(/^ /,""); print; exit}
	')
fi
[ -z "$desc" ] && desc=${sink:-"Audio"}

if $mute; then
	icon="󰝟"
elif [ "$pct" -ge 66 ]; then
	icon="󰕾"
elif [ "$pct" -ge 33 ]; then
	icon="󰖀"
else
	icon="󰕿"
fi

esc=${desc//\\/\\\\}
esc=${esc//\"/\\\"}

printf '{"icon":"%s","pct":%s,"mute":%s,"sink":"%s"}\n' "$icon" "$pct" "$mute" "$esc"
