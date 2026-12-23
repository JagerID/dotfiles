#!/bin/bash
set -euo pipefail

line=$(nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null | awk -F: '
	$2=="wifi" && $3=="connected" {print "wifi\t"$1"\t"$4; exit}
	$2=="ethernet" && $3=="connected" {print "eth\t"$1"\t"$4; exit}
')

if [ -z "${line:-}" ]; then
	printf '%s\n' '{"icon":"󰖪","up":false,"label":"off","signal":0,"ip":"","kind":"none"}'
	exit 0
fi

kind=${line%%$'\t'*}
rest=${line#*$'\t'}
dev=${rest%%$'\t'*}
name=${rest#*$'\t'}

signal=0
ip=""
case "$kind" in
	wifi)
		icon="󰖩"
		signal=$(nmcli -t -f IN-USE,SIGNAL device wifi list 2>/dev/null | awk -F: '$1=="*" || $1=="yes" {print $2; exit}')
		signal=${signal:-0}
		;;
	eth)
		icon="󰈀"
		signal=100
		;;
	*)
		icon="󰌘"
		;;
esac

ip=$(nmcli -g IP4.ADDRESS device show "$dev" 2>/dev/null | head -1 | cut -d/ -f1)
ip=${ip:-}

esc=${name//\\/\\\\}
esc=${esc//\"/\\\"}
ip_esc=${ip//\"/\\\"}

printf '{"icon":"%s","up":true,"label":"%s","signal":%s,"ip":"%s","kind":"%s","dev":"%s"}\n' \
	"$icon" "$esc" "$signal" "$ip_esc" "$kind" "$dev"
