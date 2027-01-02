#ifndef FELSOBLOOD_BOOTINFO_H
#define FELSOBLOOD_BOOTINFO_H
#include <stdint.h>
#include <stddef.h>

#define FB_BOOT_MAGIC 0x46424F4FU

typedef struct {
    uint32_t magic;
    uint32_t width;
    uint32_t height;
    uint32_t pitch;
    uint16_t bpp;
    uint8_t memory_model;
    uint8_t red_mask_size, red_position;
    uint8_t green_mask_size, green_position;
    uint8_t blue_mask_size, blue_position;
    uintptr_t address;
} fb_boot_info_t;

#endif
