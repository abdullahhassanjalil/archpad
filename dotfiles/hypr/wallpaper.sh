#!/usr/bin/env bash
# ============================================================
#  ~/.config/hypr/wallpaper.sh
#
#    wallpaper.sh <image>     set wallpaper and re-theme everything
#    wallpaper.sh --pick      choose with rofi
#    wallpaper.sh --random    random image from the wallpaper folder
#    wallpaper.sh --restore   login: show the last wallpaper only
#                             (colours are already on disk)
#    wallpaper.sh --refresh   re-theme from the current wallpaper
#
#  Works on any machine: uses awww or swww, whichever is installed.
#  Colours come from the templates in ~/.config/matugen.
# ============================================================
set -uo pipefail
shopt -s nullglob

WALLPAPER_DIR="$HOME/Pictures/Wallpapers"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
LAST_WALL="$CACHE/current_wallpaper"
COLORS="$HOME/.config/waybar/colors.css"

warn() { echo "Warning: $*" >&2; }
die()  { echo "Error: $*" >&2; exit 1; }

list_wallpapers() {
    local f
    for f in "$WALLPAPER_DIR"/*.{png,jpg,jpeg,webp,PNG,JPG,JPEG,WEBP}; do
        printf '%s\n' "${f##*/}"
    done
}

# ── What are we doing? ────────────────────────────────────────
MODE=full
case "${1:-}" in
    --pick)
        choice=$(list_wallpapers | while IFS= read -r f; do
            printf '%s\0icon\x1f%s\n' "$f" "$WALLPAPER_DIR/$f"
        done | rofi -dmenu -show-icons -p "Wallpaper" -i) || exit 0
        [[ -n "$choice" ]] || exit 0
        WALLPAPER="$WALLPAPER_DIR/$choice"
        ;;
    --random)
        choice=$(list_wallpapers | shuf -n 1)
        [[ -n "$choice" ]] || die "no images in $WALLPAPER_DIR"
        WALLPAPER="$WALLPAPER_DIR/$choice"
        ;;
    --restore|--refresh|"")
        [[ "${1:-}" == --refresh ]] || MODE=restore
        [[ -f "$LAST_WALL" ]] || die "no saved wallpaper yet — run with --pick"
        WALLPAPER=$(<"$LAST_WALL")
        ;;
    -*) die "unknown option $1" ;;
    *)  WALLPAPER=$(realpath -- "$1") ;;
esac
[[ -f "$WALLPAPER" ]] || die "$WALLPAPER not found"

# Nothing generated yet (fresh install)? Then a restore has to theme too.
[[ -s "$COLORS" ]] || MODE=full

# One run at a time, so two quick SUPER+W presses can't interleave.
mkdir -p "$CACHE"
exec 9>"$CACHE/wallpaper.lock"
flock 9

# ── Wallpaper ─────────────────────────────────────────────────
if   command -v awww >/dev/null; then WWW=awww
elif command -v swww >/dev/null; then WWW=swww
else WWW=""; warn "neither awww nor swww is installed — theming only"
fi

if [[ -n "$WWW" && -n "${WAYLAND_DISPLAY:-}" ]]; then
    if ! "$WWW" query >/dev/null 2>&1; then
        setsid "$WWW-daemon" >/dev/null 2>&1 9>&- &
        for _ in {1..50}; do
            "$WWW" query >/dev/null 2>&1 && break
            sleep 0.1
        done
    fi
    if [[ "$MODE" == restore ]]; then
        transition=(--transition-type none)
    else
        transition=(--transition-type grow --transition-pos center
                    --transition-duration 1.5 --transition-fps 60)
    fi
    "$WWW" img "$WALLPAPER" "${transition[@]}" || warn "$WWW could not set the wallpaper"
fi

# ── GTK settings ──────────────────────────────────────────────
# Also on restore, so a fresh install gets them at first login.
gtk_theme=Adwaita-dark
[[ -d /usr/share/themes/adw-gtk3-dark ]] && gtk_theme=adw-gtk3-dark
gsettings set org.gnome.desktop.interface color-scheme prefer-dark  2>/dev/null
gsettings set org.gnome.desktop.interface gtk-theme    "$gtk_theme" 2>/dev/null

[[ "$MODE" == restore ]] && exit 0

# ── Colours ───────────────────────────────────────────────────
# Waybar, Kitty, GTK, Rofi, Hyprland, Neovim, dunst, hyprlock, wlogout, SDDM
matugen image "$WALLPAPER" --mode dark --source-color-index 0 9>&- \
    || die "matugen failed — colours left as they were"
printf '%s\n' "$WALLPAPER" > "$LAST_WALL"

# The file picker is a long-running service that reads its CSS once.
systemctl --user try-restart xdg-desktop-portal-gtk.service 2>/dev/null

# ── Login screen and boot menu ────────────────────────────────
get_colour() {
    sed -n "s/^@define-color $1 *#\([0-9a-fA-F]\{6\}\);.*/\1/p" "$COLORS" | head -1
}

# SDDM and Limine can't be relied on to read webp, so hand them a png.
BOOT_IMAGE="$WALLPAPER"
if [[ "${WALLPAPER,,}" == *.webp ]]; then
    if command -v magick >/dev/null && magick "$WALLPAPER" "$CACHE/wallpaper-boot.png"; then
        BOOT_IMAGE="$CACHE/wallpaper-boot.png"
    else
        warn "could not convert webp for SDDM and Limine"
    fi
fi

# -n: never stop to ask for a password; say what is wrong instead.
sudo -n /usr/local/bin/sddm-set-wallpaper "$BOOT_IMAGE" \
    || warn "SDDM not updated (is /etc/sudoers.d/sddm-wallpaper in place?)"
sudo -n /usr/local/bin/limine-set-theme "$BOOT_IMAGE" "$(get_colour primary)" "$(get_colour outline)" \
    || warn "Limine not updated (is /etc/sudoers.d/limine-theme in place?)"

echo "Done — theme applied from: ${WALLPAPER##*/}"
