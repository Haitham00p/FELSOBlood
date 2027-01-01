# FELSOBlood

A BIOS Legacy / MBR-only x86-64 boot experiment. UEFI, GPT and GRUB are out of scope.

## Raw disk layout

| LBA | Contents | Physical destination |
|---:|---|---|
| 0 | 512-byte MBR boot sector | 0x7C00 (BIOS) |
| 1-4 | Stage 2, 2048 bytes | 0x8000 |
| 5-68 | Kernel payload, maximum 32 KiB | 0x10000 |

The MBR checks BIOS INT 13h Extensions (EDD), loads Stage 2 and jumps to it.
Stage 2 loads the kernel, enables A20, installs a GDT, builds an identity map
for the first GiB using 2 MiB pages, enables PAE and long mode, then jumps to
0x10000. The 64-bit entry establishes a stack and calls the freestanding C kernel.

## Requirements

- NASM
- GCC with x86-64 code generation
- GNU binutils (ld, objcopy, readelf)
- make, dd, truncate
- QEMU x86 system emulator

## Build and run

    make
    make check
    make run

## Current limits

- This is a flat raw-disk layout, not a partitioned disk. The 64-byte MBR
  partition-table area is zeroed; BIOS booting itself does not require partitions.
- The loader requires BIOS EDD support.
- The kernel payload is capped at 32 KiB and loaded at physical 0x10000.
- The C kernel is only a bring-up proof, not a finished operating system.
- Blood has not yet been integrated into the freestanding target. Do not claim
  that the kernel is compiled from Blood until a bare-metal x86-64 compiler
  backend and runtime strategy are verified.

This project intentionally uses BIOS + MBR only. No UEFI boot path is provided.
