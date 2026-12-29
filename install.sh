#!/usr/bin/env bash
# install.sh — pasang integrasi HoYoPlay (Wine) ke desktop Linux.
#
# Mode normal: memakai instalasi HoYoPlay + prefix Wine yang sudah ada,
# lalu memasang command `hoyoplay`, ikon, dan entri menu aplikasi.
#
# Mode --fresh: bikin prefix Wine baru, siapkan dependensi, lalu jalankan
# installer HoYoPlay resmi (dicari otomatis di installers/*.exe; kalau tidak
# ada, unduh dari https://hoyoplay.hoyoverse.com/).
set -euo pipefail

PROJECT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BIN_SRC="$PROJECT_DIR/bin/hoyoplay"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/hoyoplay-wine"
CONFIG="$CONFIG_DIR/config.conf"
BIN_DIR="$HOME/.local/bin"

C_R=$'\e[0m'; C_B=$'\e[1m'; C_G=$'\e[32m'; C_Y=$'\e[33m'; C_E=$'\e[31m'; C_D=$'\e[2m'
say()  { printf '%s\n' "$*"; }
ok()   { printf '%s✓%s %s\n' "$C_G" "$C_R" "$*"; }
warn() { printf '%s!%s %s\n' "$C_Y" "$C_R" "$*"; }
die()  { printf '%s✗%s %s\n' "$C_E" "$C_R" "$*" >&2; exit 1; }
step() { printf '\n%s%s%s\n' "$C_B" "$*" "$C_R"; }

usage() {
    cat <<EOF
${C_B}install.sh${C_R} — integrasi HoYoPlay (Wine) ke desktop

  ./install.sh                        deteksi otomatis, pasang launcher + ikon + menu
  ./install.sh --prefix DIR           paksa prefix Wine tertentu
  ./install.sh --game-dir DIR         paksa folder instalasi HoYoPlay
  ./install.sh --wine BIN             binary Wine (default: wine)
  ./install.sh --no-desktop           jangan bikin entri menu, hanya command
  ./install.sh --fresh [--installer FILE]
                                      bikin prefix baru + jalankan installer resmi
                                      (installer dicari otomatis di installers/*.exe)

Setelah terpasang: ${C_B}hoyoplay${C_R}, atau klik ikon HoYoPlay di menu.
EOF
}

PREFIX_ARG=""; DIR_ARG=""; WINE_ARG=""; FRESH=0; INSTALLER=""; INSTALLER_GIVEN=0; MAKE_DESKTOP=1
while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --prefix) PREFIX_ARG=${2:?}; shift ;;
        --game-dir) DIR_ARG=${2:?}; shift ;;
        --wine) WINE_ARG=${2:?}; shift ;;
        --installer) INSTALLER=${2:?}; INSTALLER_GIVEN=1; shift ;;
        --fresh) FRESH=1 ;;
        --no-desktop) MAKE_DESKTOP=0 ;;
        *) die "argumen tidak dikenal: $1" ;;
    esac
    shift
done

WINE_BIN=${WINE_ARG:-wine}
command -v "$WINE_BIN" >/dev/null || die "wine tidak ditemukan. Arch/CachyOS: sudo pacman -S wine wine-mono wine-gecko"
command -v python3 >/dev/null || die "python3 dibutuhkan"

HAVE_MAGICK=0
if command -v magick >/dev/null 2>&1 || command -v convert >/dev/null 2>&1; then
    HAVE_MAGICK=1
fi
IM() { if command -v magick >/dev/null 2>&1; then magick "$@"; else convert "$@"; fi; }

real() { realpath -m -- "$1"; }

# ---------------------------------------------------------------- deteksi
# win path dari sebuah direktori untuk prefix tertentu ("" kalau tidak ke-map)
drive_rel() {
    local prefix=$1 path=$2 base letter tgt
    path=$(real "$path"); base=$(real "$prefix")
    if [[ $path == "$base/drive_c" || $path == "$base/drive_c/"* ]]; then
        printf 'C:/%s' "${path#"$base/drive_c/"}"
        return 0
    fi
    for letter in "$base"/dosdevices/*:; do
        [ -L "$letter" ] || continue
        tgt=$(real "$letter")
        if [[ $path == "$tgt" || $path == "$tgt/"* ]]; then
            printf '%s:/%s' "$(basename "$letter" | tr -d ':' | tr '[:lower:]' '[:upper:]')" \
                   "${path#"$tgt/"}"
            return 0
        fi
    done
    return 1
}

# Prefix yang mendaftarkan folder HoYoPlay ini (dari registry user.reg).
detect_prefix_for() {
    local dir=$1 p rel
    local -a cands=(
        "$HOME/.wine"
        "$HOME/Games"
        "$HOME/.local/share/lutris/prefixes"/*
        "$HOME/.local/share/Steam/steamapps/compatdata"/*/pfx
        "$HOME/Games"/*pfx*
    )
    for p in "${cands[@]}"; do
        [ -f "$p/system.reg" ] && [ -f "$p/user.reg" ] || continue
        rel=$(drive_rel "$p" "$dir") || continue
        # grep tanpa -q: -q menutup pipe lebih awal -> SIGPIPE + pipefail = false alarm
        if tr 'A-Z' 'a-z' <"$p/user.reg" 2>/dev/null | tr -d ' ' \
            | grep -aF "\"installpath\"=\"${rel,,}\"" >/dev/null 2>&1; then
            printf '%s' "$(real "$p")"; return 0
        fi
    done
    return 1
}

detect_dir() {
    local d p l t
    for d in /mnt/data/HoYoPlay "$HOME/Games/HoYoPlay"; do
        if [ -f "$d/launcher.exe" ] || compgen -G "$d/[0-9]*/HYP.exe" >/dev/null; then
            printf '%s' "$(real "$d")"; return 0
        fi
    done
    # cari di dalam prefix yang umum (termasuk hasil --fresh)
    local -a prefixes=(
        "$HOME/.wine" "$HOME/Games/HoYoPlay-wine"
        "$HOME/.local/share/lutris/prefixes"/*
        "$HOME/.local/share/Steam/steamapps/compatdata"/*/pfx
    )
    for p in "${prefixes[@]}"; do
        [ -d "$p" ] || continue
        for d in "$p/drive_c/Program Files/HoYoPlay" \
                 "$p/drive_c/Program Files (x86)/HoYoPlay"; do
            [ -f "$d/launcher.exe" ] && { printf '%s' "$(real "$d")"; return 0; }
        done
        # drive lain yang di-map (mis. D: -> ~/Games)
        for l in "$p"/dosdevices/*:; do
            [ -L "$l" ] || continue
            t=$(real "$l")
            [ "$t" = "/" ] && continue
            for d in "$t/HoYoPlay" "$t/Games/HoYoPlay"; do
                [ -f "$d/launcher.exe" ] && { printf '%s' "$(real "$d")"; return 0; }
            done
        done
    done
    return 1
}

# Installer HoYoPlay bawaan (installers/*.exe) atau yang ada di ~/Downloads.
find_installer() {
    local f
    for f in "$PROJECT_DIR"/installers/*.exe "$PROJECT_DIR"/*.exe \
             "$HOME/Downloads"/HoYoPlay_install*.exe \
             "$HOME/Downloads"/hyp_global_setup_*.exe \
             "$HOME/Downloads"/hyp_setup_*.exe \
             "$HOME/Downloads"/HoYoPlay*.exe; do
        [ -f "$f" ] && { printf '%s' "$f"; return 0; }
    done
    return 1
}

# ---------------------------------------------------------------- mode fresh
do_fresh() {
    PREFIX_ARG=${PREFIX_ARG:-"$HOME/Games/HoYoPlay-wine"}
    local prefix=$PREFIX_ARG
    step "Menyiapkan prefix Wine baru: $prefix"
    mkdir -p "$prefix"
    WINEPREFIX="$prefix" "$WINE_BIN" wineboot -u >/dev/null 2>&1 || true

    # D: -> ~/Games supaya game & launcher ada di folder yang sama
    mkdir -p "$prefix/dosdevices" "$HOME/Games"
    [ -e "$prefix/dosdevices/d:" ] || ln -s "$HOME/Games" "$prefix/dosdevices/d:"

    if command -v winetricks >/dev/null; then
        step "Memasang runtime Visual C++ (vcrun2022)"
        WINEPREFIX="$prefix" winetricks -q vcrun2022 || warn "winetricks gagal; installer HoYoPlay mungkin tetap jalan"
    else
        warn "winetricks tidak ada — lewati vcrun2022"
    fi

    if [ -z "$INSTALLER" ]; then
        INSTALLER=$(find_installer || true)
        [ -n "$INSTALLER" ] && ok "installer lokal ditemukan: $INSTALLER"
    fi

    if [ -n "$INSTALLER" ]; then
        [ -f "$INSTALLER" ] || die "installer tidak ditemukan: $INSTALLER"
        local idir; idir=$(dirname "$INSTALLER")
        if [ -f "$idir/SHA256SUMS" ] && command -v sha256sum >/dev/null 2>&1; then
            if ( cd "$idir" && sha256sum -c --ignore-missing SHA256SUMS >/dev/null 2>&1 ); then
                ok "checksum installer cocok (SHA256SUMS)"
            else
                warn "checksum installer TIDAK cocok dengan $idir/SHA256SUMS — lanjut hati-hati"
            fi
        fi
        step "Menjalankan installer HoYoPlay"
        say "  Disarankan pilih ${C_B}Custom Installation${C_R} lalu folder ${C_B}D:\\HoYoPlay${C_R}."
        say "  (Quick Installation juga boleh; path-nya dideteksi otomatis setelah selesai.)"
        say "  Launcher akan self-update ke versi terbaru saat pertama dibuka."
        ( cd "$idir" && WINEPREFIX="$prefix" "$WINE_BIN" "$(basename "$INSTALLER")" ) || true
        if [ -z "$INSTALLER_GIVEN" ]; then
            # instalasi mungkin baru selesai: deteksi ulang folder + prefix
            DIR_ARG=$(detect_dir || true)
            PREFIX_ARG=$prefix
        fi
    else
        warn "Installer belum ada."
        say "  1. Unduh installer dari https://hoyoplay.hoyoverse.com/"
        say "     (atau taruh file .exe-nya di $PROJECT_DIR/installers/)"
        say "  2. Jalankan: WINEPREFIX=\"$prefix\" wine hyp_global_setup_xxx.exe"
        say "     (pilih Custom Installation -> D:\\HoYoPlay)"
        say "  3. Setelah selesai: ./install.sh --prefix \"$prefix\" --game-dir \"$HOME/Games/HoYoPlay\""
        say ""
        ok "Prefix siap dipakai. Berhenti di sini karena installer belum ada."
        exit 0
    fi
}

if [ "$FRESH" -eq 1 ]; then
    do_fresh
fi

# ---------------------------------------------------------------- resolve
step "Mendeteksi instalasi HoYoPlay"
DIR=${DIR_ARG:-$(detect_dir || true)}
[ -n "$DIR" ] && [ -d "$DIR" ] || die "Folder HoYoPlay tidak ketemu. Pakai --game-dir /path/ke/HoYoPlay"
ok "folder instalasi : $DIR"

if [ -n "$PREFIX_ARG" ]; then
    PREFIX=$(real "$PREFIX_ARG")
else
    PREFIX=$(detect_prefix_for "$DIR" || true)
    if [ -z "$PREFIX" ]; then
        PREFIX="$HOME/.wine"
        warn "tidak bisa memastikan prefix pemilik instalasi ini; memakai $PREFIX"
    fi
fi
[ -f "$PREFIX/system.reg" ] || die "$PREFIX bukan prefix Wine (system.reg tidak ada). Pakai --prefix DIR"
ok "prefix Wine      : $PREFIX"

REL=$(drive_rel "$PREFIX" "$DIR" || true)
[ -n "$REL" ] || warn "folder instalasi tidak ke-map ke drive mana pun di prefix — jalankan lewat 'hoyoplay' agar mapping dibuat otomatis"

# ---------------------------------------------------------------- config
step "Menulis konfigurasi"
mkdir -p "$CONFIG_DIR"
DRIVE_LETTER=""; DRIVE_TARGET=""
if [ -n "$REL" ]; then
    DRIVE_LETTER=$(printf '%s' "${REL%%:*}" | tr '[:upper:]' '[:lower:]')
    rest=${REL#*:}; rest=${rest#/}
    WINE_PATH="/${rest}"
    DRIVE_TARGET=$(real "${DIR%$WINE_PATH}" 2>/dev/null || true)
    [ -d "$DRIVE_TARGET" ] || DRIVE_TARGET=""
fi
{
    echo "# dibuat oleh install.sh $(date '+%F %T') — boleh diedit manual"
    echo ": \"\${HYP_PREFIX:=$PREFIX}\""
    echo ": \"\${HYP_DIR:=$DIR}\""
    echo ": \"\${HYP_WINE:=$WINE_BIN}\""
    [ -n "$DRIVE_LETTER" ] && echo ": \"\${HYP_DRIVE:=$DRIVE_LETTER}\""
    [ -n "$DRIVE_TARGET" ] && echo ": \"\${HYP_DRIVE_TARGET:=$DRIVE_TARGET}\""
} >"$CONFIG"
ok "config           : $CONFIG"

# ---------------------------------------------------------------- command
step "Memasang command"
mkdir -p "$BIN_DIR"
chmod +x "$BIN_SRC" "$PROJECT_DIR/uninstall.sh" 2>/dev/null || true
ln -sfn "$BIN_SRC" "$BIN_DIR/hoyoplay"
ok "command          : $BIN_DIR/hoyoplay -> $BIN_SRC"
case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) warn "$BIN_DIR belum ada di PATH; tambahkan ke ~/.config/fish/config.fish atau ~/.bashrc" ;;
esac

# ---------------------------------------------------------------- ikon
ICON_NAME="hoyoplay"
if [ "$HAVE_MAGICK" -eq 1 ]; then
    step "Memasang ikon"
    TMP=$(mktemp -d)
    trap 'rm -rf "$TMP"' EXIT
    SRC_EXE=""
    for f in "$DIR/launcher.exe" "$DIR"/*/HYP.exe; do
        [ -f "$f" ] && { SRC_EXE=$f; break; }
    done
    if [ -n "$SRC_EXE" ] && python3 "$PROJECT_DIR/tools/extract-pe-icon.py" "$SRC_EXE" "$TMP/hoyoplay.ico" 2>/dev/null \
        && [ -s "$TMP/hoyoplay.ico" ]; then
        for s in 16 24 32 48 64 128 256; do
            d="$DATA_HOME/icons/hicolor/${s}x${s}/apps"
            mkdir -p "$d"
            IM "$TMP/hoyoplay.ico[0]" -background none -resize "${s}x${s}" "$d/hoyoplay.png" 2>/dev/null || true
        done
        ok "ikon HoYoPlay dari $(basename "$SRC_EXE")"
    else
        warn "gagal mengekstrak ikon dari exe; menu akan pakai ikon generik"
    fi

    # ikon game yang terdaftar di prefix (hk4e/Genshin, hkrpg/HSR, nap/ZZZ, bh3)
    for ico in "$DIR"/*/ico/*.ico; do
        [ -f "$ico" ] || continue
        gid=$(basename "$ico" .ico)
        grep -aq "$gid" "$PREFIX/user.reg" 2>/dev/null || continue
        for s in 32 48 64 128 256; do
            d="$DATA_HOME/icons/hicolor/${s}x${s}/apps"
            mkdir -p "$d"
            IM "$ico[0]" -background none -resize "${s}x${s}" "$d/hoyoplay-$gid.png" 2>/dev/null || true
        done
    done
    command -v gtk-update-icon-cache >/dev/null && \
        gtk-update-icon-cache -q -t -f "$DATA_HOME/icons/hicolor" 2>/dev/null || true
else
    warn "ImageMagick tidak ada (sudo pacman -S imagemagick) — ikon dilewati"
fi

# ---------------------------------------------------------------- .desktop
if [ "$MAKE_DESKTOP" -eq 1 ]; then
    step "Membuat entri menu"
    APPS="$DATA_HOME/applications"
    mkdir -p "$APPS"
    cat >"$APPS/hoyoplay.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=HoYoPlay
GenericName=HoYoverse Game Launcher
Comment=Launcher Genshin Impact, Honkai: Star Rail, Zenless Zone Zero (Wine)
Exec="$BIN_DIR/hoyoplay"
Icon=$ICON_NAME
Terminal=false
Categories=Game;
Keywords=hoyoverse;genshin;honkai;star rail;zenless;zzz;
StartupNotify=true
StartupWMClass=hyp.exe
EOF
    ok "menu             : HoYoPlay"

    declare -A GAMES=(
        [hk4e_global]="Genshin Impact"
        [hkrpg_global]="Honkai: Star Rail"
        [nap_global]="Zenless Zone Zero"
        [bh3_global]="Honkai Impact 3rd"
    )
    for gid in "${!GAMES[@]}"; do
        grep -aq "$gid" "$PREFIX/user.reg" 2>/dev/null || continue
        name=${GAMES[$gid]}
        slug=${gid%%_*}
        cat >"$APPS/hoyoplay-$slug.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=$name
Comment=Buka $name lewat HoYoPlay (Wine)
Exec="$BIN_DIR/hoyoplay" --game $gid
Icon=hoyoplay-$gid
Terminal=false
Categories=Game;
StartupNotify=true
StartupWMClass=hyp.exe
EOF
        ok "menu             : $name"
    done

    command -v update-desktop-database >/dev/null && \
        update-desktop-database "$APPS" 2>/dev/null || true
fi

# ---------------------------------------------------------------- ringkasan
step "Selesai"
say "  ${C_D}Jalankan:${C_R}  hoyoplay"
say "  ${C_D}Cek:${C_R}      hoyoplay --status"
say "  ${C_D}Matikan:${C_R}   hoyoplay --kill"
say "  ${C_D}Log:${C_R}       ${XDG_STATE_HOME:-$HOME/.local/state}/hoyoplay/hoyoplay.log"
say ""
say "  Catatan: ini tetap Wine, bukan port native. HoYoverse tidak"
say "  mendukung Linux secara resmi — lihat README.md soal anti-cheat."
