#!/bin/bash
set -euo pipefail

code_from_idx() {
	python3 - "$1" <<'PY'
import json, subprocess, sys
idx = int(sys.argv[1])
raw = subprocess.check_output(["niri", "msg", "--json", "keyboard-layouts"], text=True)
data = json.loads(raw)
names = data["names"]
name = names[idx] if 0 <= idx < len(names) else names[data["current_idx"]]
low = name.lower()
if "russian" in low or "рус" in low:
    print("RU")
elif "english" in low or "eng" in low:
    print("EN")
else:
    print(name[:2].upper())
PY
}

current_idx() {
	python3 - <<'PY'
import json, subprocess
raw = subprocess.check_output(["niri", "msg", "--json", "keyboard-layouts"], text=True)
print(json.loads(raw)["current_idx"])
PY
}

flash() {
	local code=$1
	eww update layout_flash=true >/dev/null 2>&1 || true
	(
		sleep 1.4
		eww update layout_flash=false >/dev/null 2>&1 || true
	) &
	echo "$code"
}

echo "$(code_from_idx "$(current_idx)")"

niri msg --json event-stream 2>/dev/null | while IFS= read -r line; do
	case "$line" in
		*KeyboardLayoutSwitched*)
			idx=$(printf '%s' "$line" | python3 -c 'import json,sys; print(json.load(sys.stdin)["KeyboardLayoutSwitched"]["idx"])')
			flash "$(code_from_idx "$idx")"
			;;
	esac
done
