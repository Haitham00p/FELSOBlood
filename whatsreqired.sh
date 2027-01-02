#!/usr/bin/env bash
# FELSOBlood: install build dependencies and build/validate the BIOS ISO.
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

die() {
    printf '[FELSOBlood] ERROR: %s\\n' "$*" >&2
    exit 1
}

info() {
    printf '\\n[FELSOBlood] %s\\n' "$*"
}

need_sudo() {
    if [[ "${EUID}" -eq 0 ]]; then
        SUDO=()
    elif command -v sudo >/dev/null 2>&1; then
        SUDO=(sudo)
    else
        die "sudo is required to install packages. Install dependencies manually or run as root."
    fi
}

install_debian_dependencies() {
    command -v apt-get >/dev/null 2>&1 || die "this installer supports Debian/Ubuntu systems using apt-get."
    need_sudo

    info "Updating APT package indexes..."
    "${SUDO[@]}" apt-get update

    info "Installing required packages..."
    "${SUDO[@]}" apt-get install -y \\
        build-essential \\
        gcc \\
        binutils \\
        clang \\
        lld \\
        llvm \\
        make \\
        nasm \\
        git \\
        ca-certificates \\
        xorriso \\
        autoconf \\
        automake \\
        m4 \\
        patch \\
        file \\
        qemu-system-x86 \\
        coreutils
}

check_commands() {
    local commands=(
        bash make gcc ld nm readelf nasm git xorriso
        clang ld.lld llvm-objcopy llvm-objdump llvm-readelf
        autoconf automake m4 patch file
        qemu-system-x86_64 timeout
    )
    local missing=()
    local command_name

    for command_name in "${commands[@]}"; do
        command -v "$command_name" >/dev/null 2>&1 || missing+=("$command_name")
    done

    if (("${#missing[@]}" > 0)); then
        printf '[FELSOBlood] Missing commands: %s\\n' "${missing[*]}" >&2
        die "dependency installation did not provide every required command."
    fi
}

main() {
    info "Installing Debian/Ubuntu build dependencies..."
    install_debian_dependencies

    info "Checking required commands..."
    check_commands

    info "Cleaning previous build artifacts..."
    make clean

    info "Building the Limine legacy-BIOS ISO..."
    make all

    info "Running ELF/ISO structural checks..."
    make check

    info "Running the headless QEMU boot smoke test..."
    make smoke

    info "All requested build and validation steps completed."
    printf 'ISO: %s/build/felsoblood.iso\\n' "$ROOT_DIR"

    if [[ "${1:-}" == "--run" ]]; then
        info "Launching the ISO in QEMU..."
        make run
    else
        printf '\\nTo launch the OS in QEMU, run: make run\\n'
        printf 'To install dependencies/build/check/smoke-test again, run: ./whatsreqired.sh\\n'
    fi
}

main "$@"
