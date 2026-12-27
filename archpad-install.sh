#!/usr/bin/env bash
# ============================================================
#  ARCHPAD — Full Arch Linux Installer
#  Run from Arch Linux live ISO:
#    curl -L -o archpad-install.sh https://raw.githubusercontent.com/abdullahhassanjalil/archpad/master/archpad-install.sh
#    bash archpad-install.sh
# ============================================================

set -Eeuo pipefail

# Say where it stopped, and never leave passwordless sudo behind.
trap 'echo "Stopped at line $LINENO" >&2' ERR
trap 'rm -f /mnt/etc/sudoers.d/zz-installer' EXIT

RED='\033[0;31m';  GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m';  BOLD='\033[1m'; NC='\033[0m'

log()    { echo -e "${GREEN}[✓]${NC} $*"; }
info()   { echo -e "${BLUE}[i]${NC} $*"; }
warn()   { echo -e "${YELLOW}[!]${NC} $*"; }
error()  { echo -e "${RED}[✗]${NC} $*"; exit 1; }
header() { echo -e "\n${BOLD}${CYAN}══ $* ══${NC}\n"; }
ask()    { echo -e "${BOLD}  → $*${NC}"; }

# ── Banner ────────────────────────────────────────────────────
print_banner() {
    clear
    echo -e "${CYAN}"
    cat << 'EOF'
    _    ____   ____ _   _ ____   _    ____
   / \  |  _ \ / ___| | | |  _ \ / \  |  _ \
  / _ \ | |_) | |   | |_| | |_) / _ \ | | | |
 / ___ \|  _ <| |___|  _  |  __/ ___ \| |_| |
/_/   \_\_| \_\\____|_| |_|_| /_/   \_\____/

  Full Arch Linux Installer
  Hyprland · Waybar · Neovim · SDDM · Auto-theming
EOF
    echo -e "${NC}"
    echo -e "  ${YELLOW}WARNING: This will format your selected drive!${NC}"
    echo ""
}

# ── Pre-flight ────────────────────────────────────────────────
preflight() {
    header "Pre-flight Checks"
    [[ "$EUID" -ne 0 ]] && error "Run as root from Arch ISO"
    log "Running as root"
    ping -c1 archlinux.org &>/dev/null || error "No internet connection"
    log "Internet connected"
    [[ -d /sys/firmware/efi ]] || error "Not booted in UEFI mode"
    log "UEFI mode confirmed"
    timedatectl set-ntp true
    log "System clock synced"
}

# ── Configuration ─────────────────────────────────────────────
configure() {
    header "System Configuration"

    echo -e "${BOLD}Available disks:${NC}"
    lsblk -d -o NAME,SIZE,MODEL | grep -v "loop\|sr"
    echo ""
    ask "Install disk (e.g. sda, nvme0n1, sdb):"
    read -r DISK_NAME
    DISK="/dev/$DISK_NAME"
    [[ -b "$DISK" ]] || error "Disk $DISK not found"

    echo ""
    echo -e "${RED}${BOLD}WARNING: All data on $DISK will be erased!${NC}"
    ask "Type 'yes' to confirm:"
    read -r CONFIRM_DISK
    [[ "$CONFIRM_DISK" == "yes" ]] || { echo "Aborted."; exit 0; }

    echo ""
    echo -e "${BOLD}Filesystem:${NC}"
    echo "  1) btrfs (recommended — supports snapshots)"
    echo "  2) ext4"
    ask "Choice [1]:"
    read -r FS_CHOICE
    FS_CHOICE="${FS_CHOICE:-1}"
    [[ "$FS_CHOICE" == "2" ]] && FILESYSTEM="ext4" || FILESYSTEM="btrfs"

    echo ""
    ask "Swap size in GB (0 to skip) [8]:"
    read -r SWAP_SIZE
    SWAP_SIZE="${SWAP_SIZE:-8}"

    header "System Settings"
    ask "Hostname [archpad]:"
    read -r HOSTNAME
    HOSTNAME="${HOSTNAME:-archpad}"

    ask "Username:"
    read -r USERNAME
    [[ -n "$USERNAME" ]] || error "Username cannot be empty"

    ask "Password:"
    read -rs PASSWORD
    echo ""
    ask "Confirm password:"
    read -rs PASSWORD2
    echo ""
    [[ "$PASSWORD" == "$PASSWORD2" ]] || error "Passwords don't match"

    ask "Root password (blank = same as user):"
    read -rs ROOT_PASSWORD
    echo ""
    [[ -z "$ROOT_PASSWORD" ]] && ROOT_PASSWORD="$PASSWORD"

    ask "Timezone (e.g. Europe/London) [UTC]:"
    read -r TIMEZONE
    TIMEZONE="${TIMEZONE:-UTC}"

    ask "Locale (e.g. en_GB.UTF-8) [en_US.UTF-8]:"
    read -r LOCALE
    LOCALE="${LOCALE:-en_US.UTF-8}"

    ask "Keyboard layout (e.g. gb, us) [us]:"
    read -r KB_LAYOUT
    KB_LAYOUT="${KB_LAYOUT:-us}"

    header "Desktop Settings"
    echo "  Leave blank for auto-detect"
    ask "Monitor resolution (e.g. 2560x1440) [preferred]:"
    read -r MONITOR_RES
    MONITOR_RES="${MONITOR_RES:-preferred}"

    ask "Refresh rate (e.g. 165, 144, 60) [60]:"
    read -r MONITOR_HZ
    MONITOR_HZ="${MONITOR_HZ:-60}"

    ask "Monitor scale (1, 1.25, 1.5) [1]:"
    read -r MONITOR_SCALE
    MONITOR_SCALE="${MONITOR_SCALE:-1}"

    echo ""
    ask "Git name (optional) [skip]:"
    read -r GIT_NAME
    ask "Git email (optional) [skip]:"
    read -r GIT_EMAIL

    echo ""
    echo -e "${BOLD}GPU Driver:${NC}"
    echo "  1) Intel"
    echo "  2) AMD"
    echo "  3) NVIDIA"
    echo "  4) Auto-detect"
    ask "Choice [4]:"
    read -r GPU_CHOICE
    GPU_CHOICE="${GPU_CHOICE:-4}"

    echo ""
    echo -e "${BOLD}${CYAN}Summary:${NC}"
    echo -e "  Disk     : $DISK ($FILESYSTEM)"
    echo -e "  Swap     : ${SWAP_SIZE}GB"
    echo -e "  Hostname : $HOSTNAME"
    echo -e "  Username : $USERNAME"
    echo -e "  Timezone : $TIMEZONE"
    echo -e "  Keyboard : $KB_LAYOUT"
    echo -e "  Monitor  : $MONITOR_RES @ ${MONITOR_HZ}Hz scale $MONITOR_SCALE"
    echo ""
    ask "Start installation? [Y/n]:"
    read -r START
    [[ "${START:-Y}" =~ ^[Yy]$ ]] || { echo "Aborted."; exit 0; }

    export DISK DISK_NAME FILESYSTEM SWAP_SIZE HOSTNAME USERNAME
    export PASSWORD ROOT_PASSWORD TIMEZONE LOCALE KB_LAYOUT
    export MONITOR_RES MONITOR_HZ MONITOR_SCALE GIT_NAME GIT_EMAIL GPU_CHOICE
}

# ── Partition prefix ──────────────────────────────────────────
part() {
    if [[ "$DISK" == *"nvme"* ]] || [[ "$DISK" == *"mmcblk"* ]]; then
        echo "${DISK}p${1}"
    else
        echo "${DISK}${1}"
    fi
}

# ── GPU detection ─────────────────────────────────────────────
detect_gpu() {
    case "$GPU_CHOICE" in
        1) GPU_PKGS="mesa intel-media-driver libva-intel-driver"
           GPU_MODULES="i915" ;;
        2) GPU_PKGS="mesa vulkan-radeon libva-mesa-driver vulkan-icd-loader"
           GPU_MODULES="amdgpu" ;;
        3) GPU_PKGS="nvidia-open nvidia-utils nvidia-settings"
           GPU_MODULES="nvidia nvidia_modeset nvidia_uvm nvidia_drm" ;;
        *) if lspci | grep -Ei "vga|3d|display" | grep -qi nvidia; then
               GPU_PKGS="nvidia-open nvidia-utils nvidia-settings"
               GPU_MODULES="nvidia nvidia_modeset nvidia_uvm nvidia_drm"
               info "NVIDIA GPU detected"
           elif lspci | grep -Ei "vga|3d|display" | grep -qi "amd\|radeon"; then
               GPU_PKGS="mesa vulkan-radeon libva-mesa-driver vulkan-icd-loader"
               GPU_MODULES="amdgpu"
               info "AMD GPU detected"
           else
               GPU_PKGS="mesa intel-media-driver libva-intel-driver"
               GPU_MODULES="i915"
               info "Intel GPU detected"
           fi ;;
    esac
    export GPU_PKGS GPU_MODULES
}

# ── Partition & format ────────────────────────────────────────
partition_disk() {
    header "Partitioning $DISK"

    wipefs -af "$DISK" &>/dev/null
    sgdisk -Z "$DISK" &>/dev/null

    if [[ "$SWAP_SIZE" -gt 0 ]]; then
        sgdisk -n 1:0:+1G   -t 1:ef00 -c 1:"EFI"  \
               -n 2:0:+${SWAP_SIZE}G -t 2:8200 -c 2:"swap" \
               -n 3:0:0     -t 3:8300 -c 3:"root" \
               "$DISK"
        EFI_PART=$(part 1); SWAP_PART=$(part 2); ROOT_PART=$(part 3)
    else
        sgdisk -n 1:0:+1G   -t 1:ef00 -c 1:"EFI"  \
               -n 2:0:0     -t 2:8300 -c 2:"root" \
               "$DISK"
        EFI_PART=$(part 1); ROOT_PART=$(part 2); SWAP_PART=""
    fi

    log "Partitions created"

    mkfs.fat -F32 "$EFI_PART"
    log "EFI formatted"

    if [[ -n "${SWAP_PART:-}" ]]; then
        mkswap "$SWAP_PART"
        swapon "$SWAP_PART"
        log "Swap formatted"
    fi

    if [[ "$FILESYSTEM" == "btrfs" ]]; then
        mkfs.btrfs -f -L root "$ROOT_PART"
        mount "$ROOT_PART" /mnt
        btrfs subvolume create /mnt/@
        btrfs subvolume create /mnt/@home
        btrfs subvolume create /mnt/@snapshots
        btrfs subvolume create /mnt/@var_log
        umount /mnt

        BTRFS_OPTS="noatime,compress=zstd,discard=async,space_cache=v2"
        mount -o "$BTRFS_OPTS,subvol=@"          "$ROOT_PART" /mnt
        mkdir -p /mnt/{home,.snapshots,var/log,boot/efi}
        mount -o "$BTRFS_OPTS,subvol=@home"      "$ROOT_PART" /mnt/home
        mount -o "$BTRFS_OPTS,subvol=@snapshots" "$ROOT_PART" /mnt/.snapshots
        mount -o "$BTRFS_OPTS,subvol=@var_log"   "$ROOT_PART" /mnt/var/log
        export BTRFS_OPTS
    else
        mkfs.ext4 -F -L root "$ROOT_PART"
        mount "$ROOT_PART" /mnt
        mkdir -p /mnt/{home,boot/efi}
    fi

    mount "$EFI_PART" /mnt/boot/efi
    log "Filesystems mounted"
    export EFI_PART ROOT_PART SWAP_PART
}

# ── Base system ───────────────────────────────────────────────
install_base() {
    header "Installing Base System"

    step() { echo -e "${BOLD}  → $*${NC}"; }

    step "Updating mirrors..."
    reflector --country GB,US --age 12 --protocol https \
              --sort rate --save /etc/pacman.d/mirrorlist 2>/dev/null || \
        warn "reflector failed — using default mirrors"

    local base_pkgs=(
        base base-devel linux linux-firmware linux-headers
        btrfs-progs efibootmgr networkmanager
        git curl wget sudo zsh nano vim
    )

    step "Installing base packages..."
    pacstrap -K /mnt "${base_pkgs[@]}"
    log "Base system installed"

    step "Generating fstab..."
    genfstab -U /mnt >> /mnt/etc/fstab
    log "fstab generated"
}

# ── System configuration ──────────────────────────────────────
configure_system() {
    header "Configuring System"

    cp /etc/pacman.d/mirrorlist /mnt/etc/pacman.d/mirrorlist

    # The console calls the British layout "uk"; Hyprland calls it "gb".
    local keymap="$KB_LAYOUT"
    [[ "$keymap" == gb ]] && keymap=uk

    arch-chroot /mnt bash << CHROOT
set -e

ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc

echo "$LOCALE UTF-8" >> /etc/locale.gen
locale-gen
echo "LANG=$LOCALE" > /etc/locale.conf
echo "KEYMAP=$keymap" > /etc/vconsole.conf

echo "$HOSTNAME" > /etc/hostname
cat > /etc/hosts << EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
EOF

sed -i 's/^#Color/Color/' /etc/pacman.conf
sed -i 's/^#ParallelDownloads/ParallelDownloads/' /etc/pacman.conf
sed -i '/\[multilib\]/,/Include/s/^#//' /etc/pacman.conf
pacman -Syu --noconfirm

useradd -m -G wheel,audio,video,input,storage -s /bin/zsh "$USERNAME"
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/wheel
chmod 440 /etc/sudoers.d/wheel

systemctl enable NetworkManager
systemctl enable systemd-timesyncd
CHROOT

    # Piped rather than put in the script above, so any character is safe.
    printf 'root:%s\n%s:%s\n' "$ROOT_PASSWORD" "$USERNAME" "$PASSWORD" | arch-chroot /mnt chpasswd
    log "System configured"
}

# ── Limine bootloader ─────────────────────────────────────────
install_limine() {
    header "Installing Limine Bootloader"

    arch-chroot /mnt bash << CHROOT
set -e

pacman -S --noconfirm limine

mkdir -p /boot/efi/EFI/limine
cp /usr/share/limine/BOOTX64.EFI /boot/efi/EFI/limine/
# Fallback path, for firmware that ignores or loses the boot entry
mkdir -p /boot/efi/EFI/BOOT
cp /usr/share/limine/BOOTX64.EFI /boot/efi/EFI/BOOT/
mkdir -p /boot/efi/limine

# Create kernel cmdline
ROOT_UUID=\$(blkid -s UUID -o value $ROOT_PART)
if [[ "$FILESYSTEM" == "btrfs" ]]; then
    CMDLINE="root=UUID=\$ROOT_UUID rootflags=subvol=@ rw rootfstype=btrfs quiet splash"
else
    CMDLINE="root=UUID=\$ROOT_UUID rw quiet splash"
fi

# Write cmdline file for UKI
mkdir -p /etc/kernel
echo -n "\$CMDLINE" > /etc/kernel/cmdline

# Configure mkinitcpio for UKI output
mkdir -p /boot/efi/EFI/Linux
cat > /etc/mkinitcpio.d/linux.preset << 'EOF'
ALL_kver="/boot/vmlinuz-linux"
PRESETS=('default')
default_uki="/boot/efi/EFI/Linux/arch-linux.efi"
default_options=""
EOF

# Rebuild as UKI
mkinitcpio -P

# Write Limine config
cat > /boot/efi/limine/limine.conf << EOF
timeout: 5
remember_last_entry: yes
interface_branding: $HOSTNAME
interface_branding_color: c94a1a
interface_help_color: 7a3010
wallpaper: boot():/limine/wallpaper.png
wallpaper_style: stretched
backdrop: e8dcc8

/$HOSTNAME (linux)
    protocol: efi
    path: boot():/EFI/Linux/arch-linux.efi
    cmdline: \$CMDLINE
EOF

# Register with UEFI
efibootmgr --create --disk $DISK --part 1 \
    --label "Limine" \
    --loader "\\EFI\\limine\\BOOTX64.EFI" 2>/dev/null || true

CHROOT
    log "Limine installed"
}

# ── Desktop environment ───────────────────────────────────────
install_desktop() {
    header "Installing Desktop Environment"

    local repo="/home/$USERNAME/archpad"
    arch-chroot /mnt runuser -u "$USERNAME" -- \
        git clone https://github.com/abdullahhassanjalil/archpad.git "$repo"

    # No password prompts while packages build. Removed again below, and by
    # the EXIT trap if anything fails.
    echo "$USERNAME ALL=(ALL) NOPASSWD: ALL" > /mnt/etc/sudoers.d/zz-installer
    chmod 440 /mnt/etc/sudoers.d/zz-installer

    arch-chroot /mnt runuser -u "$USERNAME" -- env \
        HOME="/home/$USERNAME" USER="$USERNAME" TARGET_HOST="$HOSTNAME" \
        KB_LAYOUT="$KB_LAYOUT" MONITOR_RES="$MONITOR_RES" \
        MONITOR_HZ="$MONITOR_HZ" MONITOR_SCALE="$MONITOR_SCALE" \
        GIT_NAME="$GIT_NAME" GIT_EMAIL="$GIT_EMAIL" GPU_PKGS="$GPU_PKGS" \
        bash "$repo/desktop-setup.sh"

    rm -f /mnt/etc/sudoers.d/zz-installer
    log "Desktop installed"
}

# ── Final boot image ──────────────────────────────────────────
finalise() {
    header "Finalising"

    # Now that the GPU driver and Plymouth are installed. Plymouth has to
    # come after udev or systemd in HOOKS.
    arch-chroot /mnt bash << CHROOT
set -e
sed -i 's/^MODULES=(/MODULES=($GPU_MODULES /' /etc/mkinitcpio.conf
if ! grep -q '^HOOKS=.*plymouth' /etc/mkinitcpio.conf; then
    sed -i -E '/^HOOKS=/s/\b(udev|systemd)\b/\1 plymouth/' /etc/mkinitcpio.conf
fi
grep -q '^HOOKS=.*plymouth' /etc/mkinitcpio.conf
mkinitcpio -P
test -s /boot/efi/EFI/Linux/arch-linux.efi
systemctl is-enabled sddm
CHROOT
    log "Boot image rebuilt, SDDM enabled"
}

# ── Cleanup ───────────────────────────────────────────────────
cleanup() {
    header "Cleaning Up"
    sync
    umount -R /mnt 2>/dev/null || true
    swapoff -a 2>/dev/null || true
    log "Unmounted"
}

# ── Summary ───────────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}${GREEN}╔══════════════════════════════════════╗${NC}"
    echo -e "${BOLD}${GREEN}║   ARCHPAD Installation Complete! 🎉   ║${NC}"
    echo -e "${BOLD}${GREEN}╚══════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}System:${NC}  $HOSTNAME / $USERNAME / $FILESYSTEM"
    echo -e "  ${BOLD}Desktop:${NC} Hyprland · Waybar · Kitty · Neovim"
    echo -e "            Rofi · yazi · SDDM · Plymouth · matugen"
    echo ""
    echo -e "  ${BOLD}First login:${NC}"
    echo -e "  • Change wallpaper: SUPER+W"
    echo -e "  • Configure prompt: p10k configure"
    echo -e "  • Keybind help:     SUPER+/"
    echo ""
    echo -e "  ${YELLOW}Remove USB before rebooting!${NC}"
    echo ""
    read -rp "  Reboot now? [Y/n]: " REBOOT
    [[ "${REBOOT:-Y}" =~ ^[Yy]$ ]] && reboot
}

# ── Main ──────────────────────────────────────────────────────
main() {
    print_banner
    preflight
    configure
    detect_gpu
    partition_disk
    install_base
    configure_system
    install_limine
    install_desktop
    finalise
    cleanup
    print_summary
}

main "$@"
