#ifndef FELSOBLOOD_BOOTINFO_H
#define FELSOBLOOD_BOOTINFO_H
#include <stdint.h>
#define FB_BOOT_MAGIC 0x46424F4FU
typedef struct __attribute__((packed)) {
    uint32_t magic;
    uint32_t address;
    uint16_t width;
    uint16_t height;
    uint16_t pitch;
    uint8_t bpp;
    uint8_t red_mask_size, red_position;
    uint8_t green_mask_size, green_position;
    uint8_t blue_mask_size, blue_position;
} fb_boot_info_t;
#endif
