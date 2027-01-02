# FELSOBlood

FELSOBlood is a freestanding x86-64 operating-system bring-up project. The current boot path is **legacy BIOS + MBR only**; it does not use UEFI, GPT, GRUB, or Limine.

## Boot and graphics path

`BIOS → MBR (LBA 0) → Stage 2 (LBA 1–8) → Bochs/QEMU BGA linear framebuffer → x86-64 long mode → kernel`

Stage 2 uses BIOS EDD reads to load the kernel, detects the Bochs/QEMU BGA device through PCI, enables its DISPI linear-framebuffer mode at 1024×768×32, reads the framebuffer physical address from PCI BAR0, and writes the address, dimensions, pitch, and RGB channel layout into the boot-info structure at physical address `0x6000`. It then enables paging and long mode. The bootstrap page tables identity-map the first 4 GiB with 2 MiB pages so a typical 32-bit linear framebuffer physical address is accessible.

The kernel entry clears `.bss`, passes the framebuffer handoff structure to `kernel_main`, and initializes the graphics and terminal layers.

## Terminal and framebuffer

The framebuffer layer provides pixel, rectangle, line, glyph, scaled-glyph, and string drawing. The first graphics backend targets the Bochs/QEMU BGA device; it does not use BIOS INT 10h video services or UEFI GOP. It writes 32-bit RGB pixels directly to the BGA linear framebuffer using the pitch and RGB channel layout supplied by Stage 2.

The NullOS-inspired terminal API is in `kernel/drivers/terminal/terminal.h` and `kernel/drivers/terminal/terminal.c`. It includes character/string output, batching, integer and hexadecimal output, clear, cursor positioning, backspace, newline, scrolling, input-line redraw, split panes, and cursor refresh. The built-in 8×16 bitmap font (128 ASCII glyphs) is in `kernel/drivers/video/font.c`, declared by `font.h` and linked into the kernel by the Makefile.

The framebuffer uses a statically reserved 1920×1080 back buffer and dirty-rectangle presentation, so terminal and drawing operations are composed off-screen and only the changed bounding region is copied to the BGA linear framebuffer. The public terminal header also exposes a lightweight screen-state snapshot and 64-bit signed, unsigned, hexadecimal, and pointer formatting helpers. The terminal is currently output-only; keyboard input and a timer-driven cursor tick can be wired after the interrupt subsystem exists.

## Source layout

- `boot/bios/`: BIOS MBR and second-stage loader.
- `kernel/arch/x86_64/`: CPU entry and architecture-specific assembly.
- `kernel/core/`: kernel initialization and top-level orchestration.
- `kernel/drivers/video/`: linear framebuffer renderer and bitmap font.
- `kernel/drivers/terminal/`: terminal state, text rendering, and console operations.
- `kernel/include/`: public interfaces grouped by subsystem (`boot/`, `video/`, and `terminal/`).
- `kernel/linker.ld`: kernel ELF memory layout.
- `Makefile`: root build orchestration.

## Build

Requirements: NASM, GCC/binutils with x86-64 support, Make, and QEMU with a standard VGA device.

```sh
make
make check
make run
```

The raw image layout is:

| LBA | Contents |
|---:|---|
| 0 | 512-byte MBR boot sector |
| 1–8 | 4096-byte Stage 2 |
| 9–135 | Kernel payload area (127 sectors maximum) |

The kernel must fit in 65,024 bytes because the current Stage 2 reads 127 sectors in one EDD request. The MBR has an empty partition table: this image is a BIOS-bootable raw disk layout, not yet a partitioned disk with a filesystem.

## Important limitations

- Graphics use legacy BGA linear framebuffer (320×200×8). No VBE calls or mode enumeration are used.
- The bootstrap maps physical addresses only in the first 4 GiB. This is sufficient for the current 32-bit VGA physical framebuffer handoff, but is not a general physical-memory manager.
- The terminal is currently output-only. Keyboard input and a shell are not wired into this kernel yet.
- Blood compiler/runtime integration is still separate work; the current kernel is C bring-up code.

NullOS-derived terminal/font material is adapted under the repository's GPL-3.0 license.
