#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$ROOT_DIR"

ISO=build/felsoblood.iso
QEMU=qemu-system-x86_64
QEMU_DISPLAY="${QEMU_DISPLAY:-gtk}"
QEMU_MEMORY=128M

die() {
    printf 'startiso: error: %s\n' "$*" >&2
    exit 1
}

need_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

for command in make git gcc ld nasm xorriso "$QEMU"; do
    need_command "$command"
done

printf '\n[FELSOBlood] Building Limine BIOS ISO...\n'
make ISO="$ISO" all

[[ -s "$ISO" ]] || die "build completed but ISO is missing or empty: $ISO"

printf '\n[FELSOBlood] Running structural checks...\n'
make ISO="$ISO" check

printf '\n[FELSOBlood] Starting QEMU (legacy BIOS)\n'
printf '  ISO:     %s\n' "$ISO"
printf '  Memory:  %s\n' "$QEMU_MEMORY"
printf '  Display: %s\n\n' "$QEMU_DISPLAY"

exec "$QEMU" \
    -machine pc \
    -m "$QEMU_MEMORY" \
    -cdrom "$ISO" \
    -boot d \
    -vga std \
    -display "$QEMU_DISPLAY" \
    -no-shutdown
