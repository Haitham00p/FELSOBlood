CC ?= gcc
LD ?= ld
NASM ?= nasm
QEMU ?= qemu-system-x86_64
QEMU_DISPLAY ?= sdl
GIT ?= git
XORRISO ?= xorriso
# Limine's configure supports the host toolchain too. This avoids requiring
# clang/LLD on ordinary Debian/Ubuntu systems; override these if desired.
CC_FOR_TARGET ?= $(CC)
LD_FOR_TARGET ?= $(LD)
OBJCOPY_FOR_TARGET ?= objcopy
OBJDUMP_FOR_TARGET ?= objdump
READELF_FOR_TARGET ?= readelf

BUILD := build
LIMINE_BRANCH ?= v12.x
LIMINE_COMMIT ?= 083179e9b9dea064a9551242e113393f06c7c30b
LIMINE_DIR := $(BUILD)/limine
LIMINE_PREFIX := $(BUILD)/limine-install
LIMINE_SHARE := $(LIMINE_PREFIX)/share/limine
ISO_ROOT := $(BUILD)/iso-root
KERNEL_ELF := $(BUILD)/kernel.elf
ISO := $(BUILD)/felsoblood.iso

CFLAGS := -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-pie -fno-stack-protector -fno-builtin -m64 -mcmodel=kernel -mno-red-zone -mgeneral-regs-only -Ikernel/include -Ikernel/drivers/video
LDFLAGS := -m elf_x86_64 -nostdlib -z max-page-size=0x1000 -T kernel/linker.ld

KERNEL_OBJECTS := \
	$(BUILD)/kernel/arch/x86_64/entry.o \
	$(BUILD)/kernel/arch/x86_64/interrupts.o \
	$(BUILD)/kernel/arch/x86_64/interrupts_c.o \
	$(BUILD)/kernel/arch/x86_64/limine_requests.o \
	$(BUILD)/kernel/arch/x86_64/pit.o \
	$(BUILD)/kernel/core/main.o \
	$(BUILD)/kernel/drivers/video/framebuffer.o \
	$(BUILD)/kernel/drivers/video/font.o \
	$(BUILD)/kernel/drivers/terminal/terminal.o

.PHONY: all run check smoke clean distclean limine
all: $(ISO)

$(BUILD):
	mkdir -p $@

# Fetch the pinned Limine source only when needed. Reuse a valid checkout.
$(LIMINE_DIR)/.built: Makefile | $(BUILD)
	@set -eu; \
	command -v $(GIT) >/dev/null; \
	command -v make >/dev/null; \
	command -v $(NASM) >/dev/null; \
	command -v autoconf >/dev/null; \
	command -v automake >/dev/null; \
	command -v patch >/dev/null; \
	command -v "$(CC_FOR_TARGET)" >/dev/null || { echo "ERROR: target C compiler '$(CC_FOR_TARGET)' not found." >&2; exit 1; }; \
	command -v "$(LD_FOR_TARGET)" >/dev/null || { echo "ERROR: target linker '$(LD_FOR_TARGET)' not found." >&2; exit 1; }; \
	command -v "$(OBJCOPY_FOR_TARGET)" >/dev/null || { echo "ERROR: $(OBJCOPY_FOR_TARGET) not found." >&2; exit 1; }; \
	command -v "$(OBJDUMP_FOR_TARGET)" >/dev/null || { echo "ERROR: $(OBJDUMP_FOR_TARGET) not found." >&2; exit 1; }; \
	command -v "$(READELF_FOR_TARGET)" >/dev/null || { echo "ERROR: $(READELF_FOR_TARGET) not found." >&2; exit 1; }; \
	if [ ! -d "$(LIMINE_DIR)/.git" ]; then \
	  if [ -e "$(LIMINE_DIR)" ]; then rm -rf "$(LIMINE_DIR)"; fi; \
	  $(GIT) clone --filter=blob:none --no-checkout https://github.com/limine-bootloader/limine.git "$(LIMINE_DIR)"; \
	fi; \
	if ! $(GIT) -C "$(LIMINE_DIR)" cat-file -e "$(LIMINE_COMMIT)^{commit}" 2>/dev/null; then \
	  $(GIT) -C "$(LIMINE_DIR)" fetch --depth=1 origin "$(LIMINE_COMMIT)"; \
	fi; \
	$(GIT) -C "$(LIMINE_DIR)" checkout --detach "$(LIMINE_COMMIT)"; \
	test "$$($(GIT) -C "$(LIMINE_DIR)" rev-parse HEAD)" = "$(LIMINE_COMMIT)"; \
	if [ ! -x "$(LIMINE_DIR)/configure" ]; then (cd "$(LIMINE_DIR)" && ./bootstrap); fi; \
	(cd "$(LIMINE_DIR)" && \
	  CC_FOR_TARGET="$(CC_FOR_TARGET)" LD_FOR_TARGET="$(LD_FOR_TARGET)" \
	  OBJCOPY_FOR_TARGET="$(OBJCOPY_FOR_TARGET)" OBJDUMP_FOR_TARGET="$(OBJDUMP_FOR_TARGET)" \
	  READELF_FOR_TARGET="$(READELF_FOR_TARGET)" \
	  ./configure --prefix="$(abspath $(LIMINE_PREFIX))" --enable-bios --enable-bios-cd); \
	CC_FOR_TARGET="$(CC_FOR_TARGET)" LD_FOR_TARGET="$(LD_FOR_TARGET)" \
	OBJCOPY_FOR_TARGET="$(OBJCOPY_FOR_TARGET)" OBJDUMP_FOR_TARGET="$(OBJDUMP_FOR_TARGET)" \
	READELF_FOR_TARGET="$(READELF_FOR_TARGET)" $(MAKE) -C "$(LIMINE_DIR)"; \
	$(MAKE) -C "$(LIMINE_DIR)" install; \
	test -x "$(LIMINE_PREFIX)/bin/limine"; \
	test -s "$(LIMINE_SHARE)/limine-bios.sys"; \
	test -s "$(LIMINE_SHARE)/limine-bios-cd.bin"; \
	touch "$@"

limine: $(LIMINE_DIR)/.built

$(BUILD)/kernel/arch/x86_64/entry.o: kernel/arch/x86_64/entry.asm | $(BUILD)
	mkdir -p $(@D)
	$(NASM) -f elf64 $< -o $@

$(BUILD)/kernel/arch/x86_64/interrupts.o: kernel/arch/x86_64/interrupts.asm | $(BUILD)
	mkdir -p $(@D)
	$(NASM) -f elf64 $< -o $@

$(BUILD)/kernel/arch/x86_64/interrupts_c.o: kernel/arch/x86_64/interrupts.c | $(BUILD)
	mkdir -p $(@D)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD)/kernel/%.o: kernel/%.c | $(BUILD)
	mkdir -p $(@D)
	$(CC) $(CFLAGS) -c $< -o $@

$(KERNEL_ELF): $(KERNEL_OBJECTS) kernel/linker.ld
	$(LD) $(LDFLAGS) -o $@ $(KERNEL_OBJECTS)
	@set -eu; \
	readelf -h $@ | grep -Fq 'ELF64' || { echo "ERROR: kernel is not ELF64" >&2; readelf -h $@; exit 1; }; \
	readelf -h $@ | grep -Fq 'Advanced Micro Devices X86-64' || { echo "ERROR: kernel machine is not x86-64" >&2; readelf -h $@; exit 1; }; \
	readelf -W -S $@ | grep -Fq '.limine_requests_start' || { echo "ERROR: missing .limine_requests_start section" >&2; readelf -W -S $@; exit 1; }; \
	readelf -W -S $@ | grep -Fq '.limine_requests_end' || { echo "ERROR: missing .limine_requests_end section" >&2; readelf -W -S $@; exit 1; }; \
	readelf -W -l $@ | grep -Fq 'LOAD' || { echo "ERROR: kernel has no PT_LOAD segment" >&2; readelf -W -l $@; exit 1; }; \
	nm $@ | grep -Eq ' _start$$' || { echo "ERROR: missing _start symbol" >&2; nm $@; exit 1; }

$(ISO): $(KERNEL_ELF) limine.conf $(LIMINE_DIR)/.built
	rm -rf $(ISO_ROOT)
	mkdir -p $(ISO_ROOT)/boot/limine
	cp $(KERNEL_ELF) $(ISO_ROOT)/boot/kernel.elf
	cp limine.conf $(ISO_ROOT)/boot/limine/limine.conf
	cp $(LIMINE_SHARE)/limine-bios.sys $(ISO_ROOT)/boot/limine/limine-bios.sys
	cp $(LIMINE_SHARE)/limine-bios-cd.bin $(ISO_ROOT)/boot/limine/limine-bios-cd.bin
	$(XORRISO) -as mkisofs -R -r -J \
		-b boot/limine/limine-bios-cd.bin \
		-no-emul-boot -boot-load-size 4 -boot-info-table \
		$(ISO_ROOT) -o $@
	test -s $@

run: $(ISO)
	$(QEMU) -machine pc -m 128M -cdrom $(ISO) -boot d -vga std -display $(QEMU_DISPLAY) -no-reboot -no-shutdown

smoke: $(ISO)
	rm -f $(BUILD)/boot.log
	@status=0; timeout 12s $(QEMU) -machine pc -m 128M -vga std -cdrom $(ISO) -boot d -display none -serial none -monitor none -debugcon file:$(BUILD)/boot.log -global isa-debugcon.iobase=0xE9 -no-reboot -no-shutdown || status=$?; \
	if [ $status -ne 0 ] && [ $status -ne 124 ]; then echo "ERROR: QEMU smoke boot failed (status $status)."; cat $(BUILD)/boot.log 2>/dev/null || true; exit $status; fi
	@set -eu; for marker in LIMINE_HANDOFF_OK FRAMEBUFFER_OK KERNEL_INIT_OK; do \
	  if ! grep -Fq "$$marker" $(BUILD)/boot.log; then \
	    echo "ERROR: smoke test did not reach $$marker."; \
	    cat $(BUILD)/boot.log 2>/dev/null || true; \
	    exit 1; \
	  fi; \
	done

check: $(ISO)
	command -v readelf >/dev/null
	command -v nm >/dev/null
	command -v xorriso >/dev/null
	file $(KERNEL_ELF) $(ISO)
	readelf -h $(KERNEL_ELF)
	readelf -l $(KERNEL_ELF)
	readelf -S $(KERNEL_ELF)
	nm -n $(KERNEL_ELF) | grep -E '(_start|kernel_main|limine_framebuffer_request|limine_base_revision)'
	mkdir -p $(BUILD)/verify
	xorriso -osirrox on -indev $(ISO) -extract /boot/kernel.elf $(BUILD)/verify/kernel.elf -extract /boot/limine/limine.conf $(BUILD)/verify/limine.conf -extract /boot/limine/limine-bios.sys $(BUILD)/verify/limine-bios.sys
	cmp $(KERNEL_ELF) $(BUILD)/verify/kernel.elf
	cmp limine.conf $(BUILD)/verify/limine.conf
	cmp $(LIMINE_SHARE)/limine-bios.sys $(BUILD)/verify/limine-bios.sys
	test -s $(ISO_ROOT)/boot/kernel.elf
	test -s $(ISO_ROOT)/boot/limine/limine.conf
	test -s $(ISO_ROOT)/boot/limine/limine-bios.sys

clean:
	rm -rf $(BUILD)/kernel $(ISO_ROOT) $(ISO) $(BUILD)/boot.log $(BUILD)/verify

# Remove the cached Limine checkout and installation as well.
distclean:
	rm -rf $(BUILD)
