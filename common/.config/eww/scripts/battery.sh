#!/bin/bash
set -euo pipefail

cap=$(cat /sys/class/power_supply/BAT1/capacity 2>/dev/null || echo null)
status=$(cat /sys/class/power_supply/BAT1/status 2>/dev/null || echo null)

if [ "$cap" = "null" ]; then
	printf '{"pct":null,"status":null,"icon":"","hot":false}\n'
	exit 0
fi

charging=false
case "$status" in
	Charging|Full|Not\ charging) charging=true ;;
esac

# ~15% steps; charging glyphs when plugged in
if $charging; then
	if [ "$cap" -ge 90 ]; then icon="󰂅"
	elif [ "$cap" -ge 75 ]; then icon="󰂋"
	elif [ "$cap" -ge 60 ]; then icon="󰂊"
	elif [ "$cap" -ge 45 ]; then icon="󰂉"
	elif [ "$cap" -ge 30 ]; then icon="󰂈"
	elif [ "$cap" -ge 15 ]; then icon="󰂇"
	else icon="󰢜"
	fi
else
	if [ "$cap" -ge 90 ]; then icon="󰁹"
	elif [ "$cap" -ge 75 ]; then icon="󰂁"
	elif [ "$cap" -ge 60 ]; then icon="󰂀"
	elif [ "$cap" -ge 45 ]; then icon="󰁾"
	elif [ "$cap" -ge 30 ]; then icon="󰁼"
	elif [ "$cap" -ge 15 ]; then icon="󰁻"
	else icon="󰁺"
	fi
fi

hot=false
[ "$cap" -le 20 ] && ! $charging && hot=true

printf '{"pct":%s,"status":"%s","icon":"%s","hot":%s}\n' "$cap" "$status" "$icon" "$hot"
