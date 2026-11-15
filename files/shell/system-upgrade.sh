#!/usr/bin/env bash
# =============================================================================
# Full System Upgrade Script
# Supports: Debian/Ubuntu (apt), Fedora/RHEL (dnf), Arch (pacman), openSUSE (zypper)
# =============================================================================

set -euo pipefail

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# --- Config ---
LOG_DIR="/var/log/system-upgrade"
LOG_FILE="${LOG_DIR}/upgrade-$(date +%Y%m%d_%H%M%S).log"
REBOOT_REQUIRED=false
DRY_RUN=false
AUTO_REBOOT=false
SKIP_CONFIRM=false

# =============================================================================
# Helpers
# =============================================================================

log()   { echo -e "${GREEN}[INFO]${RESET}  $*" | tee -a "$LOG_FILE"; }
warn()  { echo -e "${YELLOW}[WARN]${RESET}  $*" | tee -a "$LOG_FILE"; }
error() { echo -e "${RED}[ERROR]${RESET} $*" | tee -a "$LOG_FILE"; }
step()  { echo -e "\n${BOLD}${BLUE}==>${RESET}${BOLD} $*${RESET}" | tee -a "$LOG_FILE"; }
die()   { error "$*"; exit 1; }

run() {
    if [[ "$DRY_RUN" == true ]]; then
        echo -e "${CYAN}[DRY-RUN]${RESET} $*" | tee -a "$LOG_FILE"
    else
        echo "+ $*" >> "$LOG_FILE"
        "$@" 2>&1 | tee -a "$LOG_FILE"
    fi
}

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Full system upgrade script.

Options:
  -y, --yes          Skip confirmation prompts
  -r, --reboot       Auto-reboot if required after upgrade
  -d, --dry-run      Show what would be done without making changes
  -h, --help         Show this help message
EOF
    exit 0
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -y|--yes)       SKIP_CONFIRM=true ;;
            -r|--reboot)    AUTO_REBOOT=true ;;
            -d|--dry-run)   DRY_RUN=true ;;
            -h|--help)      usage ;;
            *) die "Unknown option: $1. Use --help for usage." ;;
        esac
        shift
    done
}

require_root() {
    if [[ $EUID -ne 0 ]]; then
        die "This script must be run as root. Try: sudo $0 $*"
    fi
}

setup_logging() {
    mkdir -p "$LOG_DIR"
    touch "$LOG_FILE"
    chmod 640 "$LOG_FILE"
    log "Log file: $LOG_FILE"
}

confirm() {
    [[ "$SKIP_CONFIRM" == true ]] && return 0
    local prompt="${1:-Continue?}"
    echo -e "${YELLOW}${prompt} [y/N]${RESET} " >&2
    read -r -n 1 reply
    echo >&2
    [[ "$reply" =~ ^[Yy]$ ]]
}

detect_distro() {
    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        DISTRO_ID="${ID:-unknown}"
        DISTRO_NAME="${NAME:-Unknown}"
        DISTRO_VERSION="${VERSION_ID:-}"
    else
        die "Cannot detect distribution: /etc/os-release not found."
    fi

    case "$DISTRO_ID" in
        ubuntu|debian|linuxmint|pop|elementary|kali|raspbian)
            PKG_MANAGER="apt" ;;
        fedora|rhel|centos|rocky|almalinux|ol)
            PKG_MANAGER="dnf" ;;
        arch|manjaro|endeavouros|garuda)
            PKG_MANAGER="pacman" ;;
        opensuse*|sles)
            PKG_MANAGER="zypper" ;;
        *)
            die "Unsupported distribution: $DISTRO_ID" ;;
    esac

    log "Detected: ${DISTRO_NAME} ${DISTRO_VERSION} (package manager: ${PKG_MANAGER})"
}

# =============================================================================
# Pre-upgrade checks
# =============================================================================

check_internet() {
    step "Checking internet connectivity"
    if ! ping -c 1 -W 5 8.8.8.8 &>/dev/null && ! ping -c 1 -W 5 1.1.1.1 &>/dev/null; then
        die "No internet connectivity. Cannot proceed."
    fi
    log "Internet connectivity: OK"
}

check_disk_space() {
    step "Checking available disk space"
    local root_avail
    root_avail=$(df -BG / | awk 'NR==2 {print $4}' | tr -d 'G')
    log "Available space on /: ${root_avail}G"
    if [[ "$root_avail" -lt 2 ]]; then
        die "Less than 2GB free on /. Aborting to prevent broken upgrade."
    fi
    log "Disk space check: OK"
}

show_system_info() {
    step "System information"
    log "Hostname:  $(hostname)"
    log "Kernel:    $(uname -r)"
    log "Uptime:    $(uptime -p)"
    log "Date:      $(date)"
}

# =============================================================================
# Package manager upgrade routines
# =============================================================================

upgrade_apt() {
    step "Updating package lists"
    run apt-get update

    step "Upgrading packages (full-upgrade)"
    run apt-get full-upgrade -y

    step "Installing any newly required dependencies"
    run apt-get install -f -y

    step "Removing unused packages (autoremove)"
    run apt-get autoremove -y

    step "Cleaning package cache"
    run apt-get autoclean -y

    if [[ -f /var/run/reboot-required ]]; then
        REBOOT_REQUIRED=true
        warn "Reboot required (kernel or core library updated)."
    fi
}

upgrade_dnf() {
    step "Refreshing package metadata"
    run dnf makecache --refresh

    step "Upgrading all packages"
    run dnf upgrade -y

    step "Removing unused packages (autoremove)"
    run dnf autoremove -y

    step "Cleaning DNF cache"
    run dnf clean packages

    # Check for kernel update
    local new_kernel
    new_kernel=$(rpm -q --last kernel | head -1 | awk '{print $1}')
    local running_kernel="kernel-$(uname -r)"
    if [[ "$new_kernel" != "$running_kernel" ]]; then
        REBOOT_REQUIRED=true
        warn "New kernel installed ($new_kernel). Reboot required."
    fi
}

upgrade_pacman() {
    step "Syncing package databases and upgrading"
    run pacman -Syu --noconfirm

    step "Removing orphaned packages"
    local orphans
    orphans=$(pacman -Qdtq 2>/dev/null || true)
    if [[ -n "$orphans" ]]; then
        # shellcheck disable=SC2086
        run pacman -Rns --noconfirm $orphans
    else
        log "No orphaned packages found."
    fi

    step "Cleaning package cache (keep 2 versions)"
    if command -v paccache &>/dev/null; then
        run paccache -r
    else
        run pacman -Sc --noconfirm
    fi

    REBOOT_REQUIRED=true
    warn "On Arch-based systems, a reboot is recommended after upgrades."
}

upgrade_zypper() {
    step "Refreshing repositories"
    run zypper --non-interactive refresh

    step "Upgrading all packages"
    run zypper --non-interactive update

    step "Applying distribution upgrade patches"
    run zypper --non-interactive dist-upgrade --auto-agree-with-licenses

    step "Cleaning zypper cache"
    run zypper clean --all

    if [[ -f /var/run/reboot-required ]] || zypper ps -s 2>/dev/null | grep -q "Reboot"; then
        REBOOT_REQUIRED=true
        warn "Reboot required."
    fi
}

# =============================================================================
# Optional: Flatpak / Snap / Firmware upgrades
# =============================================================================

upgrade_flatpak() {
    if command -v flatpak &>/dev/null; then
        step "Updating Flatpak applications"
        run flatpak update -y
    fi
}

upgrade_snap() {
    if command -v snap &>/dev/null; then
        step "Refreshing Snap packages"
        run snap refresh
    fi
}

upgrade_firmware() {
    if command -v fwupdmgr &>/dev/null; then
        step "Checking for firmware updates"
        run fwupdmgr refresh --force || true
        run fwupdmgr get-updates || true
        if confirm "Apply firmware updates now?"; then
            run fwupdmgr update -y || true
        fi
    fi
}

# =============================================================================
# Post-upgrade
# =============================================================================

post_upgrade() {
    step "Post-upgrade summary"
    log "Upgrade completed at: $(date)"
    log "Log saved to: $LOG_FILE"

    if [[ "$REBOOT_REQUIRED" == true ]]; then
        warn "A system reboot is required to complete the upgrade."
        if [[ "$AUTO_REBOOT" == true ]]; then
            log "Auto-reboot enabled. Rebooting in 10 seconds... (Ctrl+C to cancel)"
            sleep 10
            run reboot
        else
            warn "Please reboot manually: sudo reboot"
        fi
    else
        log "No reboot required."
    fi
}

# =============================================================================
# Main
# =============================================================================

main() {
    parse_args "$@"
    require_root "$@"
    setup_logging

    echo -e "${BOLD}${CYAN}"
    echo "============================================="
    echo "         Full System Upgrade Script          "
    echo "============================================="
    echo -e "${RESET}"

    [[ "$DRY_RUN" == true ]] && warn "DRY-RUN mode enabled. No changes will be made."

    show_system_info
    detect_distro
    check_internet
    check_disk_space

    echo
    log "Ready to upgrade: ${DISTRO_NAME} ${DISTRO_VERSION}"
    confirm "Proceed with system upgrade?" || die "Upgrade cancelled by user."

    case "$PKG_MANAGER" in
        apt)    upgrade_apt ;;
        dnf)    upgrade_dnf ;;
        pacman) upgrade_pacman ;;
        zypper) upgrade_zypper ;;
    esac

    upgrade_flatpak
    upgrade_snap
    upgrade_firmware

    post_upgrade
}

main "$@"
