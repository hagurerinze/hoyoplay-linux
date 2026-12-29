#!/usr/bin/env bash
# uninstall.sh — hapus integrasi desktop HoYoPlay (prefix & game tidak disentuh).
set -uo pipefail

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hoyoplay-wine"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hoyoplay"
BIN="$HOME/.local/bin/hoyoplay"
C_R=$'\e[0m'; C_G=$'\e[32m'; C_Y=$'\e[33m'; C_D=$'\e[2m'
ok()   { printf '%s✓%s %s\n' "$C_G" "$C_R" "$*"; }
warn() { printf '%s!%s %s\n' "$C_Y" "$C_R" "$*"; }

PURGE=0
[ "${1:-}" = "--purge" ] && PURGE=1

printf 'Menghapus integrasi HoYoPlay (prefix Wine & file game tetap aman).\n'

rm -f "$BIN" && ok "command ${C_D}$BIN${C_R} dihapus"
for f in "$DATA_HOME/applications"/hoyoplay*.desktop; do
    [ -e "$f" ] || continue
    rm -f "$f" && ok "entri menu ${C_D}$(basename "$f")${C_R} dihapus"
done
for f in "$DATA_HOME/icons/hicolor"/*/apps/hoyoplay*.png; do
    [ -e "$f" ] || continue
    rm -f "$f"
done
ok "ikon dihapus"
command -v update-desktop-database >/dev/null && update-desktop-database "$DATA_HOME/applications" 2>/dev/null
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -q -t -f "$DATA_HOME/icons/hicolor" 2>/dev/null

if [ "$PURGE" -eq 1 ]; then
    rm -rf "$CONFIG_DIR" "$STATE_DIR"
    ok "config & log dihapus"
else
    warn "config tetap di ${C_D}$CONFIG_DIR${C_R} (pakai --purge untuk menghapusnya juga)"
fi
