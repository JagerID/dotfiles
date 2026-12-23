#!/bin/bash
set -euo pipefail
case "${1:-}" in
	up) wpctl set-volume @DEFAULT_AUDIO_SINK@ 3%+ ;;
	down) wpctl set-volume @DEFAULT_AUDIO_SINK@ 3%- ;;
esac
