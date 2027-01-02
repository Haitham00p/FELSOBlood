# FELSOBlood

FELSOBlood is a freestanding x86-64 operating-system bring-up project. It uses **Limine** as its bootloader and the Limine boot protocol for kernel handoff. The initial target is **legacy BIOS boot**; this repository's ISO build does not currently include UEFI boot files.

## Boot path

BIOS → Limine BIOS loader → Limine protocol handoff → x86-64 ELF kernel → kernel_main

The project does not use its own MBR boot sector, BIOS disk reader, Stage 2 loader, PCI VGA probing, or Bochs DISPI mode setup. Limine loads the ELF kernel and supplies boot responses. The kernel requests:

- Framebuffer information (address, dimensions, pitch, BPP, RGB masks).
- Physical memory map.
- Bootloader name and version.
- Firmware type.
- Higher-half direct-map (HHDM) offset.

The kernel validates the protocol base revision and every required framebuffer field before touching video memory. It rejects unsupported pixel formats, invalid dimensions, misaligned or undersized pitch, overflowing surface sizes, invalid RGB masks, missing responses, and malformed memory-map entries.

## Kernel entry and framebuffer

The x86-64 entry point uses the stack provided by Limine and calls kernel_main using the x86-64 System V ABI. Limine loads ELF PT_LOAD segments, so the old fixed physical entry address, fixed stack address, custom page tables, and hand-written long-mode transition are not used.

The framebuffer renderer keeps a 1920×1080 maximum software back buffer and dirty-rectangle presentation. It consumes the framebuffer address and pitch supplied by Limine and converts the kernel's 0xRRGGBB colours into the reported RGB channel positions. The built-in 8×16 bitmap font remains in kernel/drivers/video/font.c.

## Source layout

- kernel/arch/x86_64/entry.asm: Limine x86-64 entry point.
- kernel/arch/x86_64/limine_requests.c: protocol revision and boot-information requests.
- kernel/include/limine.h: official Limine protocol header (0BSD).
- kernel/core/main.c: validates handoff data and initializes the kernel.
- kernel/drivers/video/: framebuffer renderer and bitmap font.
- kernel/drivers/terminal/: terminal state and text rendering.
- kernel/include/boot/bootinfo.h: normalized framebuffer metadata passed to the renderer.
- kernel/linker.ld: ELF layout, load segments, and retained Limine request sections.
- limine.conf: boot menu entry.
- Makefile: Limine build, BIOS ISO creation, and structural checks.
- whatsreqired.sh: distribution-aware dependency installer and build/validation helper.

## Build requirements

The project supports **Arch Linux and Debian/Ubuntu** hosts. The build uses the host GCC/binutils toolchain; Clang and LLVM are not required.

### Arch Linux

Install dependencies manually:

    sudo pacman -Syu --needed base-devel gcc binutils nasm git ca-certificates xorriso autoconf automake m4 patch file qemu-system-x86 coreutils

Or let the helper install them and build the project:

    chmod +x whatsreqired.sh
    ./whatsreqired.sh

### Debian / Ubuntu

Install dependencies manually:

    sudo apt-get update
    sudo apt-get install -y build-essential gcc binutils make nasm git ca-certificates xorriso autoconf automake m4 patch file qemu-system-x86 coreutils

Or use the same helper:

    chmod +x whatsreqired.sh
    ./whatsreqired.sh

The helper detects the host using /etc/os-release, selects pacman or apt-get, checks the required host commands, builds the ISO, runs structural checks, and performs a headless QEMU smoke test. Pass --run to launch QEMU after successful validation:

    ./whatsreqired.sh --run

### Build manually

    make
    make check
    make smoke
    make run

The Makefile fetches the upstream Limine v12.x source at pinned commit 083179e9b9dea064a9551242e113393f06c7c30b into build/limine, builds its BIOS components and installer, creates build/felsoblood.iso, and installs the Limine BIOS boot code into the ISO. It uses the host compiler and binutils by default; tool names can be overridden through Make variables such as CC, LD, CC_FOR_TARGET, and QEMU.

To boot manually:

    qemu-system-x86_64 -machine pc -m 128M -cdrom build/felsoblood.iso -boot d -vga std

## Validation

make check checks that:

- The kernel is a 64-bit x86 ELF executable.
- The ELF has loadable program headers.
- Limine request delimiter sections survived linking.
- The kernel entry point and expected request symbols exist.
- The ISO contains the kernel, Limine configuration, and BIOS support file.
- xorriso can inspect the generated ISO.

The CI pipeline also runs a headless QEMU smoke boot and requires debug-port markers for successful Limine handoff, framebuffer validation, and kernel initialization. This still does not replace testing on real hardware.

## Current limitations

- The ISO target is legacy BIOS only; UEFI support is not enabled in this build yet.
- The framebuffer backend currently supports 32-bit RGB with three non-overlapping 8-bit channels.
- The physical memory map is validated and reported, but a physical page allocator is not implemented yet.
- The terminal is currently output-only.
- Blood compiler/runtime integration remains separate work.

NullOS-derived terminal/font material is adapted under the repository's GPL-3.0 license. The Limine protocol header retains its upstream 0BSD notice.
