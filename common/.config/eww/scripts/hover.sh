#!/bin/bash
set -euo pipefail

case "${1:-}" in
	enter)
		eww update hover_kind="${2:-}"
		;;
	leave)
		kind=${2:-}
		cur=$(eww get hover_kind 2>/dev/null || true)
		if [ "$cur" = "$kind" ]; then
			eww update hover_kind=
		fi
		;;
	*)
		exit 1
		;;
esac
