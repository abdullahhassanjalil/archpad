#!/usr/bin/env bash
# ============================================================
#  Installs the archpad desktop for the current user.
#
#    bash desktop-setup.sh                 packages, services, dotfiles
#    bash desktop-setup.sh --deploy-only   dotfiles and theme helpers only
#
#  archpad-install.sh runs this inside the new system. It is also
#  safe to run on a machine that is already set up: anything it
#  replaces in ~/.config is copied to ~/.config-backup-<date> first.
#
#  Optional environment:
#    KB_LAYOUT  MONITOR_RES  MONITOR_HZ  MONITOR_SCALE
#    GIT_NAME   GIT_EMAIL    GPU_PKGS    TARGET_HOST
# ============================================================
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOT="$REPO/dotfiles"
CFG="$HOME/.config"
LOG="$HOME/archpad-desktop.log"
# In the installer's chroot the running hostname is still "archiso".
TARGET_HOST="${TARGET_HOST:-$(cat /etc/hostname 2>/dev/null || uname -n)}"

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
log()    { echo -e "${GREEN}[✓]${NC} $*"; }
warn()   { echo -e "${YELLOW}[!]${NC} $*"; }
die()    { echo -e "${RED}[✗]${NC} $*" >&2; exit 1; }
header() { echo -e "\n${BOLD}${CYAN}══ $* ══${NC}\n"; }
trap 'echo -e "${RED}[✗]${NC} desktop-setup.sh stopped at line $LINENO. Log: $LOG" >&2' ERR

DEPLOY_ONLY=false
[[ "${1:-}" == --deploy-only ]] && DEPLOY_ONLY=true
[[ $EUID -ne 0 ]] || die "Run as your normal user, not root"
[[ -f "$DOT/hypr/hyprland.lua" ]] || die "Dotfiles not found in $DOT"

# ── Packages ──────────────────────────────────────────────────
PACMAN_PKGS=(
    # First, so nothing pulls in jack2, which conflicts with it
    pipewire-jack pipewire pipewire-alsa pipewire-pulse wireplumber pavucontrol
    realtime-privileges
    # Hyprland
    hyprland hyprlock hypridle hyprshot
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-utils xdg-user-dirs
    qt5-wayland qt6-wayland qt5ct qt6ct polkit-gnome
    # Desktop
    waybar kitty rofi dunst libnotify brightnessctl
    yazi ffmpegthumbnailer poppler fd ripgrep fzf zoxide imagemagick
    networkmanager network-manager-applet bluez bluez-utils blueman
    # Look
    ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols noto-fonts noto-fonts-emoji
    papirus-icon-theme adwaita-icon-theme adw-gtk-theme nwg-look
    sddm qt6-svg plymouth
    # Shell and tools
    zsh zsh-autosuggestions zsh-syntax-highlighting eza
    neovim tree-sitter-cli nodejs npm
    git curl wget unzip jq file btop fastfetch
)
AUR_PKGS=(awww-git matugen-bin wlogout papirus-folders-git
          oh-my-zsh-git zsh-theme-powerlevel10k-git)
# Without these there is no usable desktop, so stop rather than carry on.
REQUIRED_CMDS=(Hyprland sddm waybar kitty rofi matugen)

install_packages() {
    header "Installing yay"
    if ! command -v yay >/dev/null; then
        local tmp; tmp=$(mktemp -d)
        git clone https://aur.archlinux.org/yay.git "$tmp/yay" >>"$LOG" 2>&1
        (cd "$tmp/yay" && makepkg -si --noconfirm) >>"$LOG" 2>&1
        rm -rf "$tmp"
    fi
    log "yay ready"

    header "Installing packages"
    local pkg failed=() gpu=()
    read -ra gpu <<< "${GPU_PKGS:-}"
    [[ $(findmnt -no FSTYPE /) == btrfs ]] && PACMAN_PKGS+=(snapper snap-pac)
    for pkg in "${PACMAN_PKGS[@]}" "${gpu[@]}"; do
        printf '\r\033[K  %s' "$pkg"
        sudo pacman -S --needed --noconfirm "$pkg" >>"$LOG" 2>&1 || failed+=("$pkg")
    done
    for pkg in "${AUR_PKGS[@]}"; do
        printf '\r\033[K  %s (AUR)' "$pkg"
        yay -S --needed --noconfirm "$pkg" >>"$LOG" 2>&1 || failed+=("$pkg")
    done
    printf '\r\033[K'
    sudo npm install -g bash-language-server >>"$LOG" 2>&1 || failed+=("bash-language-server")
    [[ ${#failed[@]} -eq 0 ]] || warn "Failed to install: ${failed[*]} (see $LOG)"

    local cmd missing=()
    for cmd in "${REQUIRED_CMDS[@]}"; do
        command -v "$cmd" >/dev/null || missing+=("$cmd")
    done
    [[ ${#missing[@]} -eq 0 ]] || die "Essential programs missing: ${missing[*]}. See $LOG"
    log "Packages installed"
}

# ── Services ──────────────────────────────────────────────────
enable_services() {
    header "Enabling services"
    sudo systemctl enable sddm NetworkManager bluetooth >>"$LOG" 2>&1
    local grp
    for grp in input video audio realtime; do
        getent group "$grp" >/dev/null && sudo usermod -aG "$grp" "$USER"
    done
    log "Services enabled"

    if [[ -d /etc/snapper && $(findmnt -no FSTYPE /) == btrfs ]]; then
        sudo install -Dm640 "$DOT/snapper/root" /etc/snapper/configs/root
        # snapperd only sees configs listed here. Without it, "config root
        # does not exist" and no timeline or pacman snapshots are taken.
        sudo sed -i 's/^SNAPPER_CONFIGS=.*/SNAPPER_CONFIGS="root"/' /etc/conf.d/snapper
        sudo systemctl enable snapper-timeline.timer snapper-cleanup.timer >>"$LOG" 2>&1
        log "Snapshots: timeline, plus before and after every pacman run"
    fi
}

# ── Dotfiles ──────────────────────────────────────────────────
BACKUP="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"

# put <source> <destination> [mode] — back up what's there, then replace.
put() {
    local src="$1" dst="$2" mode="${3:-644}"
    [[ -f "$src" ]] || { warn "not in repo: ${src#"$REPO"/}"; return 0; }
    if [[ -e "$dst" || -L "$dst" ]]; then
        cmp -s "$src" "$dst" && [[ ! -L "$dst" ]] && return 0
        mkdir -p "$BACKUP/$(dirname "${dst#"$HOME"/}")"
        cp -L "$dst" "$BACKUP/${dst#"$HOME"/}" 2>/dev/null || true
        rm -f "$dst"      # a symlink would otherwise be written through
    fi
    install -Dm"$mode" "$src" "$dst"
}

# Same path under hosts/<hostname>/ wins over the shared copy.
put_host() {
    local rel="$1" src="$DOT/$1"
    [[ -f "$DOT/hosts/$TARGET_HOST/$rel" ]] && src="$DOT/hosts/$TARGET_HOST/$rel"
    put "$src" "$CFG/$rel" "${2:-644}"
}

deploy_dotfiles() {
    header "Deploying dotfiles for $TARGET_HOST"
    local f
    for f in hyprland.lua hyprlock.conf; do put_host "hypr/$f"; done
    for f in wallpaper.sh keybinds-popup.sh; do put_host "hypr/$f" 755; done
    for f in hypr/hypridle.conf hypr/monitors.sh; do
        [[ -f "$DOT/hosts/$TARGET_HOST/$f" || -f "$DOT/$f" ]] && put_host "$f"
    done
    for f in waybar/{config.jsonc,style.css} rofi/{config,theme}.rasi \
             kitty/kitty.conf dunst/dunstrc wlogout/layout \
             gtk-3.0/gtk.css gtk-4.0/gtk.css matugen/config.toml \
             nvim/init.lua nvim/lua/core/{options,keymaps,autocmds}.lua \
             nvim/lua/plugins/init.lua nvim/colors/matugen.lua; do
        put_host "$f"
    done
    for f in "$DOT"/matugen/templates/*; do put "$f" "$CFG/matugen/templates/${f##*/}"; done
    while IFS= read -r f; do put_host "${f#"$DOT"/}"; done < <(find "$DOT/fastfetch" -type f)

    # Monitors: this host's file, or one made from the installer's answers.
    # With neither, hyprland.lua falls back to auto-detect.
    if [[ -f "$DOT/hosts/$TARGET_HOST/hypr/host.lua" ]]; then
        put "$DOT/hosts/$TARGET_HOST/hypr/host.lua" "$CFG/hypr/host.lua"
    elif [[ ! -f "$CFG/hypr/host.lua" && -n "${MONITOR_RES:-}" ]]; then
        local mode="$MONITOR_RES"
        [[ "$mode" == preferred || -z "${MONITOR_HZ:-}" ]] || mode+="@$MONITOR_HZ"
        printf -- '-- Monitors for %s\nhl.monitor({ output = "", mode = "%s", position = "auto", scale = %s })\n' \
            "$TARGET_HOST" "$mode" "${MONITOR_SCALE:-1}" > "$CFG/hypr/host.lua"
    fi
    if [[ -n "${KB_LAYOUT:-}" ]]; then
        sed -i "s/^\( *kb_layout *= *\)\"[^\"]*\"/\1\"$KB_LAYOUT\"/" "$CFG/hypr/hyprland.lua"
    fi

    # Your existing shell files are never replaced.
    [[ -f "$HOME/.zshrc" ]]    || put "$DOT/zsh/zshrc" "$HOME/.zshrc"
    [[ -f "$HOME/.p10k.zsh" || ! -f "$DOT/zsh/p10k.zsh" ]] || put "$DOT/zsh/p10k.zsh" "$HOME/.p10k.zsh"

    xdg-user-dirs-update 2>/dev/null || true
    mkdir -p "$HOME/Pictures/Wallpapers" "$HOME/Pictures/Screenshots" "$CFG/xdg-desktop-portal"
    [[ -f "$HOME/Pictures/Wallpapers/default.png" ]] || \
        cp "$DOT/wallpaper/default.png" "$HOME/Pictures/Wallpapers/"
    printf '[preferred]\ndefault=hyprland;gtk\norg.freedesktop.impl.portal.FileChooser=gtk\norg.freedesktop.impl.portal.Settings=gtk\n' \
        > "$CFG/xdg-desktop-portal/hyprland-portals.conf"

    if [[ -n "${GIT_NAME:-}"  ]]; then git config --global user.name  "$GIT_NAME";  fi
    if [[ -n "${GIT_EMAIL:-}" ]]; then git config --global user.email "$GIT_EMAIL"; fi
    if [[ -d "$BACKUP" ]]; then log "Replaced files backed up to $BACKUP"; fi
    log "Dotfiles deployed"
}

# ── Login screen, boot splash, theme helpers ──────────────────
install_theme_files() {
    header "Installing theme helpers"
    local theme=/usr/share/sddm/themes/retro-warm f
    for f in Main.qml metadata.desktop theme.conf; do
        sudo install -Dm644 "$DOT/sddm-retro/$f" "$theme/$f"
    done
    [[ -f "$theme/background.png" ]] || \
        sudo install -m644 "$DOT/wallpaper/default.png" "$theme/background.png"
    sudo mkdir -p /etc/sddm.conf.d
    printf '[Theme]\nCurrent=retro-warm\n' | sudo tee /etc/sddm.conf.d/theme.conf >/dev/null

    local cmd rule tmp
    for cmd in sddm-set-wallpaper:sddm-wallpaper limine-set-theme:limine-theme; do
        rule="${cmd#*:}"; cmd="${cmd%%:*}"
        sudo install -m755 "$DOT/bin/$cmd" "/usr/local/bin/$cmd"
        tmp=$(mktemp)
        echo "$USER ALL=(root) NOPASSWD: /usr/local/bin/$cmd" > "$tmp"
        sudo visudo -cqf "$tmp" || die "bad sudoers rule for $cmd"
        sudo install -m440 "$tmp" "/etc/sudoers.d/$rule"
        rm -f "$tmp"
    done

    if [[ "$DEPLOY_ONLY" == false ]]; then
        sudo mkdir -p /usr/share/plymouth/themes/retro-warm
        sudo cp "$DOT"/plymouth/* /usr/share/plymouth/themes/retro-warm/
        sudo plymouth-set-default-theme retro-warm >>"$LOG" 2>&1 || warn "Plymouth theme not set"
        papirus-folders -C orange --theme Papirus-Dark >>"$LOG" 2>&1 || true
    fi
    log "Theme helpers installed"
}

# ── Generate the first set of colours ─────────────────────────
first_theme() {
    header "Generating colours"
    # Waybar refuses to start if this import is missing altogether
    [[ -e "$CFG/waybar/colors.css" ]] || touch "$CFG/waybar/colors.css"
    local wall=""
    [[ -f "$HOME/.cache/current_wallpaper" ]] && wall=$(<"$HOME/.cache/current_wallpaper")
    [[ -f "$wall" ]] || wall="$HOME/Pictures/Wallpapers/default.png"
    "$CFG/hypr/wallpaper.sh" "$wall" || warn "Theming failed — run wallpaper.sh after login"
}

# ── Go ────────────────────────────────────────────────────────
if [[ "$DEPLOY_ONLY" == false ]]; then
    install_packages
    enable_services
fi
deploy_dotfiles
install_theme_files
first_theme
if [[ "$DEPLOY_ONLY" == false ]]; then
    header "Neovim plugins"
    nvim --headless "+Lazy! sync" +qa >>"$LOG" 2>&1 || warn "Open nvim after login to finish its plugins"
fi
echo ""
log "Desktop setup complete"
