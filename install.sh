#!/usr/bin/env bash
# Adds the archpad desktop to an Arch system that is already installed.
# (From the Arch ISO, use archpad-install.sh instead.)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
[[ $EUID -ne 0 ]] || { echo "Run as your normal user, not root." >&2; exit 1; }

host=$(cat /etc/hostname 2>/dev/null || uname -n)
read -rp "Keyboard layout [gb]: " KB_LAYOUT;  export KB_LAYOUT="${KB_LAYOUT:-gb}"
if [[ ! -f "dotfiles/hosts/$host/hypr/host.lua" ]]; then
    read -rp "Resolution, e.g. 2560x1440 [preferred]: " MONITOR_RES
    read -rp "Refresh rate [60]: " MONITOR_HZ
    read -rp "Scale [1]: " MONITOR_SCALE
    export MONITOR_RES="${MONITOR_RES:-preferred}" MONITOR_HZ="${MONITOR_HZ:-60}" MONITOR_SCALE="${MONITOR_SCALE:-1}"
fi
exec bash desktop-setup.sh
