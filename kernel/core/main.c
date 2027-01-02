#include <stdint.h>
#include <stddef.h>
#include "limine.h"
#include "boot/bootinfo.h"
#include "video/framebuffer.h"
#include "terminal/terminal.h"
#include "arch/x86_64/interrupts.h"
#include "arch/x86_64/pit.h"

#define C_BG       0x000000u
#define C_CYAN     0x00AAAAu
#define C_WHITE    0xAAAAAAu
#define C_GREEN    0x00AA00u
#define C_MUTED    0x777777u
#define FB_LIMIT_W 1920u
#define FB_LIMIT_H 1080u
#define MEMMAP_LIMIT 4096u

extern volatile uint64_t limine_base_revision[3];
extern volatile struct limine_framebuffer_request limine_framebuffer_request;
extern volatile struct limine_memmap_request limine_memmap_request;
extern volatile struct limine_bootloader_info_request limine_bootloader_info_request;
extern volatile struct limine_firmware_type_request limine_firmware_type_request;
extern volatile struct limine_hhdm_request limine_hhdm_request;

static void debugcon_write(const char *text) {
    while (*text) {
        uint8_t ch = (uint8_t)*text++;
        __asm__ volatile ("outb %0, $0xE9" : : "a"(ch));
    }
}

static __attribute__((noreturn)) void halt_forever(void) {
    __asm__ volatile ("cli" ::: "memory");
    for (;;) __asm__ volatile ("hlt" ::: "memory");
}

static int valid_memmap(const struct limine_memmap_response *map) {
    uint64_t i;
    if (map == NULL || map->entry_count == 0 ||
        map->entry_count > MEMMAP_LIMIT || map->entries == NULL)
        return 0;
    for (i = 0; i < map->entry_count; ++i) {
        const struct limine_memmap_entry *entry = map->entries[i];
        if (entry == NULL || entry->length == 0 ||
            entry->base > UINT64_MAX - entry->length)
            return 0;
    }
    return 1;
}

static int make_fb_boot_info(const struct limine_framebuffer *fb,
                             fb_boot_info_t *out) {
    uint64_t minimum_pitch;
    uint64_t surface_size;

    if (fb == NULL || out == NULL || fb->address == NULL)
        return 0;
    if (fb->width == 0 || fb->height == 0 ||
        fb->width > FB_LIMIT_W || fb->height > FB_LIMIT_H)
        return 0;
    if (fb->bpp != 32 || fb->memory_model != LIMINE_FRAMEBUFFER_RGB)
        return 0;
    if (fb->red_mask_size != 8 || fb->green_mask_size != 8 ||
        fb->blue_mask_size != 8)
        return 0;
    if (fb->red_mask_shift > 24 || fb->green_mask_shift > 24 ||
        fb->blue_mask_shift > 24)
        return 0;
    if (fb->red_mask_shift == fb->green_mask_shift ||
        fb->red_mask_shift == fb->blue_mask_shift ||
        fb->green_mask_shift == fb->blue_mask_shift)
        return 0;
    if (fb->pitch > UINT32_MAX || (fb->pitch & 3u) != 0)
        return 0;

    minimum_pitch = fb->width * 4u;
    if (fb->pitch < minimum_pitch)
        return 0;
    if (fb->height != 0 && fb->pitch > UINT64_MAX / fb->height)
        return 0;
    surface_size = fb->pitch * fb->height;
    if (surface_size == 0 || surface_size > (uint64_t)FB_LIMIT_W * FB_LIMIT_H * 4u)
        return 0;
    if (((uintptr_t)fb->address & 3u) != 0)
        return 0;

    out->magic = FB_BOOT_MAGIC;
    out->width = (uint32_t)fb->width;
    out->height = (uint32_t)fb->height;
    out->pitch = (uint32_t)fb->pitch;
    out->bpp = fb->bpp;
    out->memory_model = fb->memory_model;
    out->red_mask_size = fb->red_mask_size;
    out->red_position = fb->red_mask_shift;
    out->green_mask_size = fb->green_mask_size;
    out->green_position = fb->green_mask_shift;
    out->blue_mask_size = fb->blue_mask_size;
    out->blue_position = fb->blue_mask_shift;
    out->address = (uintptr_t)fb->address;
    return 1;
}

void kernel_main(void) {
    struct limine_framebuffer_response *fb_response;
    struct limine_memmap_response *memmap;
    struct limine_bootloader_info_response *bootloader;
    struct limine_firmware_type_response *firmware;
    struct limine_hhdm_response *hhdm;
    struct limine_framebuffer *fb;
    fb_boot_info_t boot_info;

    if (!LIMINE_BASE_REVISION_SUPPORTED(limine_base_revision)) {
        debugcon_write("BOOT_ERROR: LIMINE_BASE_REVISION\\n");
        halt_forever();
    }
    debugcon_write("LIMINE_HANDOFF_OK\n");

    fb_response = limine_framebuffer_request.response;
    if (fb_response == NULL || fb_response->framebuffer_count == 0 ||
        fb_response->framebuffer_count > 16 || fb_response->framebuffers == NULL) {
        debugcon_write("BOOT_ERROR: FRAMEBUFFER_RESPONSE_MISSING_OR_INVALID\n");
        halt_forever();
    }

    fb = fb_response->framebuffers[0];
    if (!make_fb_boot_info(fb, &boot_info)) {
        debugcon_write("BOOT_ERROR: FRAMEBUFFER_METADATA_REJECTED\n");
        halt_forever();
    }
    if (!FbInit32(&boot_info)) {
        debugcon_write("BOOT_ERROR: FRAMEBUFFER_DRIVER_INIT_FAILED\n");
        halt_forever();
    }
    debugcon_write("FRAMEBUFFER_OK\n");

    TerminalInit32();
    TerminalClear32(C_BG);

    InterruptInit();
    PitInit(100);

    memmap = limine_memmap_request.response;
    bootloader = limine_bootloader_info_request.response;
    firmware = limine_firmware_type_request.response;
    hhdm = limine_hhdm_request.response;

    FbPrintString32("FELSOBLOOD SYSTEM", 16, 16, C_CYAN);
    FbPrintString32("------------------------------", 16, 36, C_MUTED);
    FbPrintString32("LIMINE / x86-64 / LINEAR FRAMEBUFFER", 16, 56, C_MUTED);
    FbPresent32();

    TerminalSetCursor32(16, 88);
    TerminalWrite32("Limine framebuffer handoff accepted.\n", C_GREEN);
    TerminalWrite32("Framebuffer: ", C_MUTED);
    TerminalIntWrite32(FbGetWidth32(), C_WHITE);
    TerminalWrite32(" x ", C_MUTED);
    TerminalIntWrite32(FbGetHeight32(), C_WHITE);
    TerminalWrite32(" pixels; pitch ", C_MUTED);
    TerminalIntWrite32(FbGetPitchBytes32(), C_WHITE);
    TerminalWrite32(" bytes.\n", C_MUTED);

    if (bootloader != NULL && bootloader->name != NULL) {
        TerminalWrite32("Bootloader: ", C_MUTED);
        TerminalWrite32(bootloader->name, C_WHITE);
        if (bootloader->version != NULL) {
            TerminalWrite32(" ", C_MUTED);
            TerminalWrite32(bootloader->version, C_WHITE);
        }
        TerminalPutChar32('\n', C_WHITE);
    } else {
        TerminalWrite32("Bootloader information unavailable.\n", C_MUTED);
    }

    if (firmware != NULL) {
        TerminalWrite32("Firmware type: ", C_MUTED);
        if (firmware->firmware_type == LIMINE_FIRMWARE_TYPE_X86BIOS)
            TerminalWrite32("Legacy BIOS\n", C_WHITE);
        else if (firmware->firmware_type == LIMINE_FIRMWARE_TYPE_EFI64)
            TerminalWrite32("UEFI x64\n", C_WHITE);
        else if (firmware->firmware_type == LIMINE_FIRMWARE_TYPE_EFI32)
            TerminalWrite32("UEFI IA32\n", C_WHITE);
        else
            TerminalWrite32("Other\n", C_WHITE);
    } else {
        TerminalWrite32("Firmware type response unavailable.\n", C_MUTED);
    }

    if (hhdm == NULL || hhdm->offset == 0)
        TerminalWrite32("HHDM response unavailable.\n", C_MUTED);
    else
        TerminalWrite32("HHDM response validated.\n", C_GREEN);

    if (!valid_memmap(memmap)) {
        TerminalWrite32("WARNING: Limine memory map invalid.\n", 0xFF5555u);
    } else {
        TerminalWrite32("Memory map entries: ", C_MUTED);
        TerminalWriteUInt64(memmap->entry_count, C_WHITE);
        TerminalPutChar32('\n', C_WHITE);
    }

    TerminalWrite32("IDT + remapped PIC initialized.\n", C_GREEN);
    TerminalWrite32("PIT channel 0 running at ", C_MUTED);
    TerminalIntWrite32(PitGetFrequency(), C_WHITE);
    TerminalWrite32(" Hz.\n", C_MUTED);
    TerminalWrite32("Interrupts enabled.\n", C_CYAN);
    TerminalWrite32("FELA: YO SONY, DONT FUCK IT UP U LIL SHIT", 0xFFFF0000);
    debugcon_write("KERNEL_INIT_OK\n");
    InterruptEnable();
    for (;;) __asm__ volatile ("hlt");
}
