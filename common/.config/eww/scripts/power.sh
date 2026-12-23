#!/bin/bash
set -euo pipefail
choice=$(printf 'Lock\nLogout\nReboot\nShutdown' | fuzzel -d --prompt 'Power ' --lines 4) || exit 0
case "$choice" in
	Lock) veila lock ;;
	Logout) niri msg action quit ;;
	Reboot) systemctl reboot ;;
	Shutdown) systemctl poweroff ;;
esac
