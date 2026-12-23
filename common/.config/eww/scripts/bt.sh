#!/bin/bash
set -euo pipefail

on=false
if rfkill list bluetooth 2>/dev/null | grep -q "Soft blocked: no"; then
	powered=$(timeout 0.3 busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered 2>/dev/null || true)
	if printf '%s' "$powered" | grep -q "true"; then
		on=true
	elif [ -z "$powered" ] && ! rfkill list bluetooth 2>/dev/null | grep -q "Soft blocked: yes"; then
		on=true
	fi
fi

devices='[]'
if $on; then
	devices=$(timeout 0.8 python3 -c '
import json
try:
    import dbus
    bus = dbus.SystemBus()
    om = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    out = []
    for path, ifaces in om.GetManagedObjects().items():
        dev = ifaces.get("org.bluez.Device1")
        if not dev or not bool(dev.get("Connected", False)):
            continue
        name = str(dev.get("Alias") or dev.get("Name") or dev.get("Address") or "device")
        out.append({"name": name, "mac": str(dev.get("Address", ""))})
    print(json.dumps(out, ensure_ascii=False))
except Exception:
    print("[]")
' 2>/dev/null || echo '[]')
fi

if $on; then
	icon="󰂯"
else
	icon="󰂲"
fi

count=$(python3 -c 'import json,sys; print(len(json.loads(sys.argv[1])))' "$devices" 2>/dev/null || echo 0)
printf '{"icon":"%s","on":%s,"count":%s,"devices":%s}\n' "$icon" "$on" "$count" "$devices"
