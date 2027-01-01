#!/usr/bin/env bash
set -Eeuo pipefail

# FELSOBlood BIOS/MBR launcher.
# Despite the historical filename, this project produces a raw disk image,
# not an ISO-9660 image.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

BUILD_DIR="${BUILD_DIR:-build}"
IMAGE="${IMAGE:-$BUILD_DIR/felsoblood.img}"
QEMU="${QEMU:-qemu-system-x86_64}"
QEMU_MEMORY="${QEMU_MEMORY:-128M}"

die() {
    printf 'startiso: error: %s\n' "$*" >&2
    exit 1
}

need_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

need_command make
need_command nasm
need_command gcc
need_command ld
need_command objcopy
need_command dd
need_command wc
need_command "$QEMU"

printf '\n[FELSOBlood] Building BIOS/MBR disk image...\n'
make IMAGE="$IMAGE" all

[[ -s "$IMAGE" ]] || die "build completed but image is missing or empty: $IMAGE"

printf '\n[FELSOBlood] Checking boot image and kernel...\n'
make IMAGE="$IMAGE" check

printf '\n[FELSOBlood] Starting QEMU\n'
printf '  Image:  %s\n' "$IMAGE"
printf '  Memory: %s\n\n' "$QEMU_MEMORY"

exec "$QEMU" \
    -machine pc \
    -m "$QEMU_MEMORY" \
    -drive "file=$IMAGE,format=raw,if=ide" \
    -boot c \
    -vga std \
    -no-reboot \
    -no-shutdown
