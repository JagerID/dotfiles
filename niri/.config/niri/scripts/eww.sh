#!/bin/bash

focused_output () {
	niri msg --json focused-output 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("model") or "")' 2>/dev/null
}

open_notifs () {
	local out
	out=$(focused_output)
	[ -z "$out" ] && out=0
	eww close notifications 2>/dev/null
	eww open notifications --id "notifications" --arg mon="$out"
}

watch_focus () {
	local cur new
	cur=$(focused_output)
	while sleep 0.3; do
		new=$(focused_output)
		if [ -n "$new" ] && [ "$new" != "$cur" ]; then
			cur=$new
			open_notifs
		fi
	done
}

load_eww () {
	echo "Запуск eww виджетов"
	eww close-all 2>/dev/null

	readarray -t outputs < <(niri msg --json outputs 2>/dev/null | python3 -c '
import json,sys
data=json.load(sys.stdin)
for k,v in data.items():
    if v.get("current_mode") is not None:
        print(k)
' 2>/dev/null)

	strut_top=32
	margin_y=2
	h=28

	pad_x=4
	item_gap_left=11
	item_gap_right=2
	metric_icon=12
	metric_gap_cpu=10
	metric_gap_bat=6
	metric_val=20
	metric_cpu=$((metric_icon + metric_gap_cpu + metric_val))
	metric_bat=$((metric_icon + metric_gap_bat + metric_val))
	lw=$((pad_x + 2 * metric_cpu + metric_bat + 2 * item_gap_left + pad_x))

	btn_w=22
	btns=3
	rw=$((pad_x + btns * btn_w + (btns - 1) * item_gap_right + pad_x))

	clock_digit=18
	clock_colon=8
	cw=$((pad_x + clock_digit + clock_colon + clock_digit + pad_x))

	if [ ${#outputs[@]} -eq 0 ]; then
		outputs=("0")
	fi

	for mon in "${!outputs[@]}"; do
		echo "Запуск виджетов для монитора $mon"

		eww open island \
		    --id "island-left-$mon" \
		    --arg x="6" \
		    --arg y="$margin_y" \
		    --arg w="$lw" \
		    --arg h="$h" \
		    --arg anch="top left" \
		    --arg mon="$mon" \
		    --arg content="(system-chip)"

		eww open island \
		    --id "island-center-$mon" \
		    --arg x="0" \
		    --arg y="$margin_y" \
		    --arg w="$cw" \
		    --arg h="$h" \
		    --arg anch="top center" \
		    --arg mon="$mon" \
		    --arg content="(clock)"

		eww open island \
		    --id "island-right-$mon" \
		    --arg x="6" \
		    --arg y="$margin_y" \
		    --arg w="$rw" \
		    --arg h="$h" \
		    --arg anch="top right" \
		    --arg mon="$mon" \
		    --arg content="(tray)"

		eww open tray-hover \
		    --id "tray-hover-$mon" \
		    --arg mon="$mon"

		eww open layout-toast \
		    --id "layout-toast-$mon" \
		    --arg mon="$mon"

		eww open bg-centered \
		    --id "bg-centered-$mon" \
		    --arg mon="$mon"
	done

	open_notifs
}

if ! pgrep -x "eww" > /dev/null; then
    eww daemon & sleep 1
fi

load_eww

if [ "$1" = "--daemon" ]; then
    watch_focus &
    echo "Запущен режим демона. Ожидание событий изменения мониторов..."
    niri msg --json event-stream | grep --line-buffered -i "output" | while read -r line; do
        load_eww
    done
fi
