#!/bin/bash

WALLPAPER_DIR="$HOME/.config/wallpapers"
INTERVAL=1200

if [ ! -d "$WALLPAPER_DIR" ]; then
	echo "Директория '$WALLPAPER_DIR' не найдена" >&2
	exit 1
fi

if ! pgrep -x "awww-daemon" > /dev/null; then
	awww-daemon -n wallpaper & sleep 1
fi

sync_ui_tone() {
	if command -v eww >/dev/null 2>&1; then
		tone=$("$HOME/.config/eww/scripts/ui-tone.sh" 2>/dev/null || echo dark)
		eww update ui_tone="$tone" 2>/dev/null || true
	fi
}

while true; do
	WALLPAPER=$(find -L "$WALLPAPER_DIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.gif" -o -iname "*.webp" \) | shuf -n 1)

	echo "$WALLPAPER"

	if [ -n "$WALLPAPER" ]; then
		awww img -n wallpaper --transition-type random --transition-step 2 --transition-fps 120 "$WALLPAPER"
		# wait a beat so awww query sees the new image
		sleep 0.4
		sync_ui_tone
	fi

	sleep "$INTERVAL"
done
