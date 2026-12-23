#!/bin/bash
set -euo pipefail
if timeout 0.4 busctl get-property org.bluez /org/bluez/hci0 org.bluez.Adapter1 Powered 2>/dev/null | grep -q "true"; then
	timeout 0.8 bluetoothctl power off >/dev/null 2>&1 || rfkill block bluetooth
else
	rfkill unblock bluetooth 2>/dev/null || true
	timeout 0.8 bluetoothctl power on >/dev/null 2>&1 || true
fi
