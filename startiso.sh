#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$ROOT_DIR"

ISO=build/felsoblood.iso
QEMU=qemu-system-x86_64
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

# Detect display backends compiled into this QEMU build.
DISPLAY_BACKENDS="$("$QEMU" -display help 2>&1 || true)"

if [[ -n "${QEMU_DISPLAY:-}" ]]; then
    SELECTED_DISPLAY="$QEMU_DISPLAY"
    if ! grep -Eq "(^|[[:space:],])${SELECTED_DISPLAY}([[:space:],]|$)" <<<"$DISPLAY_BACKENDS"; then
        die "QEMU display backend '$SELECTED_DISPLAY' is unavailable. Available backends: $(printf '%s' "$DISPLAY_BACKENDS" | tr '\n' ' ')"
    fi
elif grep -Eq '(^|[[:space:],])gtk([[:space:],]|$)' <<<"$DISPLAY_BACKENDS"; then
    SELECTED_DISPLAY=gtk
elif grep -Eq '(^|[[:space:],])sdl([[:space:],]|$)' <<<"$DISPLAY_BACKENDS"; then
    SELECTED_DISPLAY=sdl
else
    die "QEMU has no GTK or SDL display backend. Install a QEMU build with a graphical display backend, or use QEMU_DISPLAY to select an available backend. Detected: $(printf '%s' "$DISPLAY_BACKENDS" | tr '\n' ' ')"
fi

printf '\n[FELSOBlood] Building Limine BIOS ISO...\n'
make ISO="$ISO" all

[[ -s "$ISO" ]] || die "build completed but ISO is missing or empty: $ISO"

printf '\n[FELSOBlood] Running structural checks...\n'
make ISO="$ISO" check

printf '\n[FELSOBlood] Starting QEMU (legacy BIOS)\n'
printf '  ISO:     %s\n' "$ISO"
printf '  Memory:  %s\n' "$QEMU_MEMORY"
printf '  Display: %s (auto-detected)\n\n' "$SELECTED_DISPLAY"

exec "$QEMU" \
    -machine pc \
    -m "$QEMU_MEMORY" \
    -cdrom "$ISO" \
    -boot d \
    -vga std \
    -display "$SELECTED_DISPLAY" \
    -no-shutdown
