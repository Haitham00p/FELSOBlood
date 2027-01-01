NASM ?= nasm
CC ?= gcc
LD ?= ld
OBJCOPY ?= objcopy
BUILD := build
MBR := $(BUILD)/mbr.bin
STAGE2 := $(BUILD)/stage2.bin
KERNEL_ELF := $(BUILD)/kernel.elf
KERNEL_BIN := $(BUILD)/kernel.bin
IMAGE := $(BUILD)/felsoblood.img
CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pie -fno-stack-protector -fno-builtin -m64 -mno-red-zone -mgeneral-regs-only
LDFLAGS := -m elf_x86_64 -nostdlib -z max-page-size=0x1000 -T linker.ld
KERNEL_OBJECTS := $(BUILD)/entry.o $(BUILD)/main.o $(BUILD)/framebuffer.o $(BUILD)/terminal.o $(BUILD)/font.o
.PHONY: all run check clean
all: $(IMAGE)
$(BUILD):
	mkdir -p $(BUILD)
$(MBR): boot/mbr.asm | $(BUILD)
	$(NASM) -f bin $< -o $@
	test "$$(wc -c < $@)" -eq 512
$(STAGE2): boot/stage2.asm | $(BUILD)
	$(NASM) -f bin $< -o $@
	test "$$(wc -c < $@)" -le 4096
	truncate -s 4096 $@
$(BUILD)/entry.o: kernel/entry.asm | $(BUILD)
	$(NASM) -f elf64 $< -o $@
$(BUILD)/%.o: kernel/%.c | $(BUILD)
	$(CC) $(CFLAGS) -Ikernel -c $< -o $@
$(KERNEL_ELF): $(KERNEL_OBJECTS) linker.ld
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
