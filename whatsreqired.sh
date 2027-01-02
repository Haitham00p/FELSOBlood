#!/usr/bin/env bash
# FELSOBlood: install host build dependencies, build, validate, and optionally run.
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

SUDO=()
DISTRO_ID=""
DISTRO_LIKE=""

die() {
    printf '[FELSOBlood] ERROR: %s\n' "$*" >&2
    exit 1
}

info() {
    printf '\n[FELSOBlood] %s\n' "$*"
}

warn() {
    printf '[FELSOBlood] WARNING: %s\n' "$*" >&2
}

need_sudo() {
    if [[ "$EUID" -eq 0 ]]; then
        SUDO=()
    elif command -v sudo >/dev/null 2>&1; then
        SUDO=(sudo)
    else
        die "sudo is required to install packages. Install dependencies manually or run as root."
    fi
}

detect_distribution() {
    [[ -r /etc/os-release ]] || die "/etc/os-release is missing; cannot identify this Linux distribution."

    # shellcheck disable=SC1091
    source /etc/os-release
    DISTRO_ID="${ID,,}"
    DISTRO_LIKE="${ID_LIKE,,}"

    info "Detected distribution: ${PRETTY_NAME:-$DISTRO_ID}"
}

install_arch_dependencies() {
    command -v pacman >/dev/null 2>&1 || die "Arch-based system detected, but pacman was not found."
    need_sudo

    info "Synchronizing Arch package databases and upgrading installed packages..."
    "${SUDO[@]}" pacman -Syu --needed --noconfirm

    info "Installing FELSOBlood build dependencies from official repositories..."
    "${SUDO[@]}" pacman -S --needed --noconfirm \
        base-devel \
        gcc \
        binutils \
        nasm \
        git \
        ca-certificates \
        xorriso \
        autoconf \
        automake \
        m4 \
        patch \
        file \
        qemu-system-x86 \
        coreutils
}

install_debian_dependencies() {
    command -v apt-get >/dev/null 2>&1 || die "APT was selected but apt-get was not found."
    need_sudo

    info "Updating APT package indexes..."
    "${SUDO[@]}" apt-get update

    info "Installing FELSOBlood build dependencies..."
    "${SUDO[@]}" apt-get install -y \
        build-essential \
        gcc \
        binutils \
        make \
        nasm \
        git \
        ca-certificates \
        xorriso \
        autoconf \
        automake \
        m4 \
        patch \
        file \
        qemu-system-x86 \
        coreutils
}

install_dependencies() {
    detect_distribution

    case "$DISTRO_ID" in
        arch|manjaro|endeavouros|garuda|artix)
            install_arch_dependencies
            ;;
        debian|ubuntu|linuxmint|pop|kali|elementary)
            install_debian_dependencies
            ;;
        *)
            case " $DISTRO_LIKE " in
                *" arch "*) install_arch_dependencies ;;
                *" debian "*) install_debian_dependencies ;;
                *)
                    die "Unsupported distribution '$DISTRO_ID'. Supported families: Arch and Debian/Ubuntu. Install the dependencies listed in README.md manually."
                    ;;
            esac
            ;;
    esac
}

check_commands() {
    local commands=(
        bash make gcc ld nm readelf objcopy objdump nasm git xorriso
        autoconf automake m4 patch file qemu-system-x86_64 timeout
    )
    local missing=()
    local command_name

    for command_name in "${commands[@]}"; do
        command -v "$command_name" >/dev/null 2>&1 || missing+=("$command_name")
    done

    if (("${#missing[@]}" > 0)); then
        printf '[FELSOBlood] Missing commands: %s\n' "${missing[*]}" >&2
        die "dependency installation did not provide every required command."
    fi

    # Limine's build must receive a real host compiler. Do not silently pass
    # a stale CC_FOR_TARGET=clang setting on systems where clang is absent.
    if [[ -n "${CC_FOR_TARGET:-}" ]] && ! command -v "$CC_FOR_TARGET" >/dev/null 2>&1; then
        warn "CC_FOR_TARGET='$CC_FOR_TARGET' is unavailable; using gcc."
        unset CC_FOR_TARGET
    fi
}

main() {
    install_dependencies

    info "Checking required host tools..."
    check_commands

    info "Cleaning previous build artifacts..."
    make clean

    info "Building the Limine legacy-BIOS ISO..."
    make all

    info "Running ELF/ISO structural checks..."
    make check

    info "Running the headless QEMU boot smoke test..."
    make smoke

    info "All build and validation steps completed successfully."
    printf 'ISO: %s/build/felsoblood.iso\n' "$ROOT_DIR"

    if [[ "${1:-}" == "--run" ]]; then
        info "Launching the ISO in QEMU..."
        make run
    else
        printf '\nTo launch the OS in QEMU, run: make run\n'
        printf 'To install dependencies, build, check, and smoke-test again, run: ./whatsreqired.sh\n'
    fi
}

main "$@"
