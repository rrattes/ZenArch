#!/usr/bin/env bash
#
# ZenArch Build Script
# Builds the ZenArch ISO using archiso, then replaces the bootloader with Limine
#
set -e

PROFILE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="/tmp/zenarch-work"
OUT_DIR="${PROFILE_DIR}/out"
ISO_MOUNT="/tmp/zenarch-iso-mount"

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()    { echo -e "${BLUE}[BUILD]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

check_deps() {
    info "Checking dependencies..."
    local deps=(archiso limine xorriso mksquashfs)
    for dep in "${deps[@]}"; do
        command -v "$dep" &>/dev/null || error "Missing dependency: $dep (install with: pacman -S $dep)"
    done
    success "All dependencies found"
}

clean() {
    info "Cleaning previous build..."
    [[ -d "$WORK_DIR" ]] && rm -rf "$WORK_DIR"
    [[ -d "$OUT_DIR" ]]  && rm -rf "$OUT_DIR"
    mkdir -p "$OUT_DIR"
    success "Clean done"
}

build_iso() {
    info "Building base ISO with archiso..."
    mkarchiso -v -w "$WORK_DIR" -o "$OUT_DIR" "$PROFILE_DIR"
    success "Base ISO built"
}

install_limine_bootloader() {
    info "Replacing bootloader with Limine..."

    local base_iso
    base_iso=$(find "$OUT_DIR" -name "*.iso" | head -1)
    [[ -f "$base_iso" ]] || error "ISO not found in $OUT_DIR"

    local final_iso="${OUT_DIR}/zenarch-$(date +%Y.%m.%d)-x86_64.iso"
    local work_iso="${WORK_DIR}/limine-work"

    mkdir -p "$work_iso"
    mkdir -p "$ISO_MOUNT"

    # Extract ISO contents
    info "Extracting ISO contents..."
    xorriso -osirrox on -indev "$base_iso" -extract / "$work_iso" 2>/dev/null

    # Setup Limine EFI
    info "Setting up Limine EFI..."
    mkdir -p "$work_iso/EFI/BOOT"
    mkdir -p "$work_iso/limine"

    cp /usr/share/limine/BOOTX64.EFI "$work_iso/EFI/BOOT/BOOTX64.EFI"

    # Get kernel cmdline label
    ISO_LABEL="ZENARCH_$(date +%Y%m)"

    # Create Limine config
    cat > "$work_iso/limine/limine.conf" <<EOF
timeout=5
default_entry=1
interface_resolution=1920x1080
term_background=000000

/:ZenArch Linux Live
    comment=ZenArch Linux - Live Environment
    protocol=linux
    kernel_path=boot():/arch/boot/x86_64/vmlinuz-linux
    cmdline=archisobasedir=arch archisolabel=${ISO_LABEL} quiet loglevel=3
    module_path=boot():/arch/boot/x86_64/initramfs-linux.img

/:ZenArch Linux Live (fallback)
    comment=ZenArch Linux - Fallback initramfs
    protocol=linux
    kernel_path=boot():/arch/boot/x86_64/vmlinuz-linux
    cmdline=archisobasedir=arch archisolabel=${ISO_LABEL}
    module_path=boot():/arch/boot/x86_64/initramfs-linux-fallback.img
EOF

    # Repack ISO with Limine
    info "Repacking ISO with Limine..."
    xorriso -as mkisofs \
        -iso-level 3 \
        -full-iso9660-filenames \
        -volid "$ISO_LABEL" \
        -appid "ZenArch Linux" \
        -publisher "ZenArch" \
        -no-emul-boot \
        -eltorito-alt-boot \
        -e EFI/BOOT/BOOTX64.EFI \
        -no-emul-boot \
        -isohybrid-gpt-basdat \
        -o "$final_iso" \
        "$work_iso" 2>/dev/null

    rm -f "$base_iso"
    success "Limine bootloader installed"
    success "ISO ready: $final_iso"
}

main() {
    [[ "$EUID" -ne 0 ]] && error "This script must be run as root"

    check_deps
    clean
    build_iso
    install_limine_bootloader

    echo ""
    success "ZenArch build complete!"
    echo -e "  ISO: ${GREEN}${OUT_DIR}/zenarch-$(date +%Y.%m.%d)-x86_64.iso${NC}"
    echo ""
}

main "$@"
