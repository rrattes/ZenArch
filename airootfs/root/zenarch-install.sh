#!/usr/bin/env bash
#
# ZenArch Installer
# Arch Linux based distribution - Script installer
#
set -e
set -o pipefail

# ─────────────────────────────────────────
#  Colors
# ─────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

info()    { echo -e "${BLUE}  =>${NC} $1"; }
success() { echo -e "${GREEN}  [✓]${NC} $1"; }
warn()    { echo -e "${YELLOW}  [!]${NC} $1"; }
error()   { echo -e "${RED}  [✗]${NC} $1"; exit 1; }
step()    { echo -e "\n${CYAN}${BOLD}[$1]${NC} ${BOLD}$2${NC}"; }

# ─────────────────────────────────────────
#  Banner
# ─────────────────────────────────────────
banner() {
clear
echo -e "${BLUE}${BOLD}"
cat << 'EOF'
  ______          _____                _
 |___  /         |  __ \              | |
    / / ___ _ __ | |__) |_ _ _ __ ___| |__
   / / / _ \ '_ \|  ___/ _` | '__/ __| '_ \
  / /_|  __/ | | | |  | (_| | | | (__| | | |
 /_____\___|_| |_|_|   \__,_|_|  \___|_| |_|
EOF
echo -e "${NC}"
echo -e "  ${BOLD}ZenArch Linux Installer${NC}"
echo -e "  Arch-based · KDE Plasma · BTRFS · Limine\n"
}

# ─────────────────────────────────────────
#  Pre-checks
# ─────────────────────────────────────────
check_uefi() {
    [[ -d /sys/firmware/efi ]] || error "UEFI not detected. ZenArch requires UEFI firmware."
    success "UEFI detected"
}

check_network() {
    ping -c1 -W3 archlinux.org &>/dev/null || error "No internet connection. Please connect and retry."
    success "Network connected"
}

check_root() {
    [[ "$EUID" -eq 0 ]] || error "Installer must be run as root."
}

# ─────────────────────────────────────────
#  User Input
# ─────────────────────────────────────────
choose_disk() {
    step "1/8" "Disk Selection"
    echo ""
    lsblk -d -o NAME,SIZE,MODEL,TYPE | grep disk
    echo ""
    read -rp "  Target disk (e.g. sda, nvme0n1): " input_disk
    DISK="/dev/${input_disk}"
    [[ -b "$DISK" ]] || error "Disk $DISK not found."

    echo ""
    warn "ALL DATA on $DISK will be permanently erased."
    read -rp "  Type 'yes' to confirm: " confirm
    [[ "$confirm" == "yes" ]] || { info "Installation cancelled."; exit 0; }

    # Determine partition suffix
    if [[ "$DISK" == *"nvme"* || "$DISK" == *"mmcblk"* ]]; then
        EFI="${DISK}p1"
        ROOT="${DISK}p2"
    else
        EFI="${DISK}1"
        ROOT="${DISK}2"
    fi
}

choose_locale() {
    step "2/8" "Locale & Keyboard"
    echo ""
    read -rp "  Timezone [America/Sao_Paulo]: " TIMEZONE
    TIMEZONE="${TIMEZONE:-America/Sao_Paulo}"

    read -rp "  Locale [en_US.UTF-8]: " LOCALE
    LOCALE="${LOCALE:-en_US.UTF-8}"

    read -rp "  Keymap [us]: " KEYMAP
    KEYMAP="${KEYMAP:-us}"
}

choose_hostname() {
    step "3/8" "Hostname"
    echo ""
    read -rp "  Hostname [zenarch]: " HOSTNAME
    HOSTNAME="${HOSTNAME:-zenarch}"
}

choose_user() {
    step "4/8" "User Account"
    echo ""
    read -rp "  Username: " USERNAME
    [[ -z "$USERNAME" ]] && error "Username cannot be empty."
    [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] || error "Invalid username. Use lowercase letters, numbers, _ or -"

    read -rsp "  Password: " PASSWORD; echo
    [[ -z "$PASSWORD" ]] && error "Password cannot be empty."
    read -rsp "  Confirm password: " PASSWORD2; echo
    [[ "$PASSWORD" == "$PASSWORD2" ]] || error "Passwords do not match."

    read -rsp "  Root password [same as user]: " ROOT_PASSWORD; echo
    ROOT_PASSWORD="${ROOT_PASSWORD:-$PASSWORD}"
}

# ─────────────────────────────────────────
#  Partitioning
# ─────────────────────────────────────────
partition_disk() {
    step "5/8" "Partitioning"
    info "Creating GPT partition table on $DISK..."

    sgdisk --zap-all "$DISK" &>/dev/null
    sgdisk -n 1:0:+512M -t 1:ef00 -c 1:"EFI"  "$DISK" &>/dev/null
    sgdisk -n 2:0:0     -t 2:8300 -c 2:"ROOT" "$DISK" &>/dev/null
    partprobe "$DISK" 2>/dev/null || true; sleep 2

    success "Partitioned: EFI(512M) + ROOT(remaining)"
}

format_partitions() {
    info "Formatting partitions..."
    mkfs.fat -F32 -n EFI "$EFI" &>/dev/null
    mkfs.btrfs -f -L ZenArch "$ROOT" &>/dev/null
    success "Formatted: EFI(FAT32) ROOT(BTRFS)"
}

create_subvolumes() {
    info "Creating BTRFS subvolumes..."
    mount "$ROOT" /mnt

    btrfs subvolume create /mnt/@           &>/dev/null
    btrfs subvolume create /mnt/@home       &>/dev/null
    btrfs subvolume create /mnt/@snapshots  &>/dev/null
    btrfs subvolume create /mnt/@var_log    &>/dev/null
    btrfs subvolume create /mnt/@var_cache  &>/dev/null

    umount /mnt
    success "Subvolumes: @ @home @snapshots @var_log @var_cache"
}

mount_partitions() {
    info "Mounting filesystems..."
    local OPTS="noatime,compress=zstd:1,space_cache=v2,autodefrag"

    mount -o "${OPTS},subvol=@"          "$ROOT" /mnt
    mkdir -p /mnt/{home,.snapshots,var/log,var/cache/pacman/pkg,boot}

    mount -o "${OPTS},subvol=@home"      "$ROOT" /mnt/home
    mount -o "${OPTS},subvol=@snapshots" "$ROOT" /mnt/.snapshots
    mount -o "${OPTS},subvol=@var_log"   "$ROOT" /mnt/var/log
    mount -o "${OPTS},subvol=@var_cache" "$ROOT" /mnt/var/cache/pacman/pkg
    # EFI montada em /boot — kernel (vmlinuz, initramfs) vai direto para FAT32
    # assim o Limine encontra tudo via boot():/vmlinuz-linux
    mount "$EFI" /mnt/boot

    success "Filesystems mounted"
}

# ─────────────────────────────────────────
#  Installation
# ─────────────────────────────────────────
install_base() {
    step "6/8" "Installing System"
    info "Installing base packages (this may take a while)..."

    pacstrap -K /mnt \
        base base-devel \
        linux linux-headers linux-firmware \
        intel-ucode amd-ucode \
        btrfs-progs \
        networkmanager \
        nano vim \
        sudo \
        limine \
        bash-completion \
        man-db man-pages \
        reflector \
        htop \
        curl wget git 2>&1 | grep -v "^$" | tail -10 || true

    success "Base system installed"
}

install_kde() {
    info "Installing KDE Plasma + Plasma Login Manager..."

    arch-chroot /mnt pacman -S --noconfirm --needed \
        plasma-meta \
        pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber \
        xdg-user-dirs xdg-desktop-portal xdg-desktop-portal-kde \
        dolphin konsole kate ark gwenview \
        firefox \
        noto-fonts noto-fonts-emoji 2>&1 | grep -v "^$" | tail -10 || true

    # Plasma Login Manager — verificar disponibilidade
    # Pode estar em AUR dependendo da versão do Arch
    if arch-chroot /mnt pacman -Si plasma-login-manager &>/dev/null; then
        arch-chroot /mnt pacman -S --noconfirm --needed plasma-login-manager
        DISPLAY_MANAGER="plasma-login-manager"
    else
        warn "plasma-login-manager not found in repos, falling back to sddm"
        arch-chroot /mnt pacman -S --noconfirm --needed sddm
        DISPLAY_MANAGER="sddm"
    fi

    success "KDE Plasma installed"
}

generate_fstab() {
    info "Generating fstab..."
    genfstab -U /mnt >> /mnt/etc/fstab
    success "fstab generated"
}

configure_system() {
    step "7/8" "System Configuration"
    info "Configuring timezone, locale, hostname..."

    # Timezone
    arch-chroot /mnt ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
    arch-chroot /mnt hwclock --systohc

    # Locale
    echo "${LOCALE} UTF-8" >> /mnt/etc/locale.gen
    arch-chroot /mnt locale-gen &>/dev/null
    echo "LANG=${LOCALE}" > /mnt/etc/locale.conf
    echo "KEYMAP=${KEYMAP}" > /mnt/etc/vconsole.conf

    # Hostname
    echo "$HOSTNAME" > /mnt/etc/hostname
    cat > /mnt/etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${HOSTNAME}.localdomain ${HOSTNAME}
EOF

    # mkinitcpio - add btrfs hook
    sed -i 's/^HOOKS=.*/HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block filesystems btrfs fsck)/' \
        /mnt/etc/mkinitcpio.conf
    arch-chroot /mnt mkinitcpio -P &>/dev/null

    success "System configured"
}

configure_limine() {
    step "8/8" "Bootloader (Limine)"
    info "Installing Limine EFI bootloader..."

    local ROOT_UUID
    ROOT_UUID=$(blkid -s UUID -o value "$ROOT")

    # EFI está montada em /mnt/boot (FAT32)
    # Kernel/initramfs são instalados em /mnt/boot pelo pacstrap
    # Limine busca via boot():/ que aponta para a partição EFI
    mkdir -p /mnt/boot/EFI/BOOT
    mkdir -p /mnt/boot/limine

    cp /mnt/usr/share/limine/BOOTX64.EFI /mnt/boot/EFI/BOOT/BOOTX64.EFI

    cat > /mnt/boot/limine/limine.conf <<EOF
timeout=5
default_entry=1

/:ZenArch Linux
    comment=ZenArch Linux
    protocol=linux
    kernel_path=boot():/vmlinuz-linux
    cmdline=root=UUID=${ROOT_UUID} rootflags=subvol=@ rw quiet loglevel=3 splash
    module_path=boot():/intel-ucode.img
    module_path=boot():/amd-ucode.img
    module_path=boot():/initramfs-linux.img

/:ZenArch Linux (fallback)
    comment=ZenArch Linux - Fallback initramfs
    protocol=linux
    kernel_path=boot():/vmlinuz-linux
    cmdline=root=UUID=${ROOT_UUID} rootflags=subvol=@ rw
    module_path=boot():/intel-ucode.img
    module_path=boot():/amd-ucode.img
    module_path=boot():/initramfs-linux-fallback.img
EOF

    success "Limine configured"
}

create_user() {
    info "Creating user account..."

    arch-chroot /mnt useradd -m -G wheel,audio,video,network,storage -s /bin/bash "$USERNAME"
    echo "${USERNAME}:${PASSWORD}" | arch-chroot /mnt chpasswd
    echo "root:${ROOT_PASSWORD}" | arch-chroot /mnt chpasswd
    sed -i 's/^# %wheel ALL=(ALL:ALL) ALL$/%wheel ALL=(ALL:ALL) ALL/' /mnt/etc/sudoers

    success "User $USERNAME created"
}

enable_services() {
    info "Enabling system services..."

    arch-chroot /mnt systemctl enable NetworkManager &>/dev/null
    arch-chroot /mnt systemctl enable "${DISPLAY_MANAGER}" &>/dev/null

    success "Services enabled: NetworkManager, ${DISPLAY_MANAGER}"
}

finish() {
    umount -R /mnt 2>/dev/null || true

    echo ""
    echo -e "${GREEN}${BOLD}  ══════════════════════════════════════${NC}"
    echo -e "${GREEN}${BOLD}   ZenArch installation complete!${NC}"
    echo -e "${GREEN}${BOLD}  ══════════════════════════════════════${NC}"
    echo ""
    echo -e "  User:     ${BOLD}${USERNAME}${NC}"
    echo -e "  Hostname: ${BOLD}${HOSTNAME}${NC}"
    echo -e "  Disk:     ${BOLD}${DISK}${NC}"
    echo ""
    read -rp "  Reboot now? [Y/n]: " reboot_now
    [[ "${reboot_now,,}" != "n" ]] && reboot
}

# ─────────────────────────────────────────
#  Main
# ─────────────────────────────────────────
main() {
    banner
    check_root
    check_uefi
    check_network

    choose_disk
    choose_locale
    choose_hostname
    choose_user

    partition_disk
    format_partitions
    create_subvolumes
    mount_partitions

    install_base
    install_kde
    generate_fstab
    configure_system
    configure_limine
    create_user
    enable_services
    finish
}

main "$@"
