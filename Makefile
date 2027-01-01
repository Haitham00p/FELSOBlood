NASM ?= nasm
CC ?= gcc
LD ?= ld
OBJCOPY ?= objcopy

BUILD := build
BOOT_DIR := boot/bios
KERNEL_DIR := kernel
MBR := $(BUILD)/mbr.bin
STAGE2 := $(BUILD)/stage2.bin
KERNEL_ELF := $(BUILD)/kernel.elf
KERNEL_BIN := $(BUILD)/kernel.bin
IMAGE := $(BUILD)/felsoblood.img

CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pie -fno-stack-protector -fno-builtin -m64 -mno-red-zone -mgeneral-regs-only -Ikernel/include -Ikernel/drivers/video
LDFLAGS := -m elf_x86_64 -nostdlib -z max-page-size=0x1000 -T kernel/linker.ld

KERNEL_OBJECTS := \
	$(BUILD)/kernel/arch/x86_64/entry.o \
	$(BUILD)/kernel/arch/x86_64/interrupts.o \
	$(BUILD)/kernel/arch/x86_64/interrupts_c.o \
	$(BUILD)/kernel/arch/x86_64/pit.o \
	$(BUILD)/kernel/core/main.o \
	$(BUILD)/kernel/drivers/video/framebuffer.o \
	$(BUILD)/kernel/drivers/video/font.o \
	$(BUILD)/kernel/drivers/terminal/terminal.o

.PHONY: all run check clean
all: $(IMAGE)

$(BUILD):
	mkdir -p $(BUILD)

$(MBR): $(BOOT_DIR)/mbr.asm | $(BUILD)
	$(NASM) -f bin $< -o $@
	test "$$(wc -c < $@)" -eq 512

$(STAGE2): $(BOOT_DIR)/stage2.asm | $(BUILD)
	$(NASM) -f bin $< -o $@
	test "$$(wc -c < $@)" -le 4096
	truncate -s 4096 $@

$(BUILD)/kernel/arch/x86_64/entry.o: $(KERNEL_DIR)/arch/x86_64/entry.asm
	mkdir -p $(@D)
	$(NASM) -f elf64 $< -o $@

$(BUILD)/kernel/arch/x86_64/interrupts.o: $(KERNEL_DIR)/arch/x86_64/interrupts.asm
	mkdir -p $(@D)
	$(NASM) -f elf64 $< -o $@

$(BUILD)/kernel/arch/x86_64/interrupts_c.o: $(KERNEL_DIR)/arch/x86_64/interrupts.c
	mkdir -p $(@D)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/kernel/%.o: $(KERNEL_DIR)/%.c
	mkdir -p $(@D)
	$(CC) $(CFLAGS) -c $< -o $@

$(KERNEL_ELF): $(KERNEL_OBJECTS) kernel/linker.ld
	$(LD) $(LDFLAGS) -o $@ $(KERNEL_OBJECTS)

$(KERNEL_BIN): $(KERNEL_ELF)
	$(OBJCOPY) -O binary $< $@
	test "$$(wc -c < $@)" -le 65024

$(IMAGE): $(MBR) $(STAGE2) $(KERNEL_BIN)
	dd if=/dev/zero of=$@ bs=512 count=136 status=none
	dd if=$(MBR) of=$@ conv=notrunc status=none
	dd if=$(STAGE2) of=$@ bs=512 seek=1 conv=notrunc status=none
	dd if=$(KERNEL_BIN) of=$@ bs=512 seek=9 conv=notrunc status=none

run: $(IMAGE)
	qemu-system-x86_64 -m 128M -drive file=$(IMAGE),format=raw,if=ide -boot c -vga std

check: $(IMAGE)
	file $(MBR) $(STAGE2) $(KERNEL_ELF) $(KERNEL_BIN) $(IMAGE)
	readelf -h $(KERNEL_ELF)
	readelf -S $(KERNEL_ELF)
	od -An -tx1 -j510 -N2 $(MBR)

clean:
	rm -rf $(BUILD)
