#include "video/framebuffer.h"
#include "font.h"
#include <stddef.h>

#define FB_MAX_WIDTH  1920u
#define FB_MAX_HEIGHT 1080u

static volatile uint8_t *fb_front;
static uint32_t fb_back[FB_MAX_WIDTH * FB_MAX_HEIGHT];
static uint32_t width;
static uint32_t height;
static uint32_t pitch_bytes;
static uint32_t pitch_pixels;
static uint8_t boot_red_shift, boot_green_shift, boot_blue_shift;
static int ready;
static int dirty;
static uint32_t dx0, dy0, dx1, dy1;

int FbInit32(const fb_boot_info_t *boot)
{
    uint32_t stride;

    if (boot == NULL ||
        boot->magic != FB_BOOT_MAGIC ||
        boot->address == 0 ||
        boot->width == 0 ||
        boot->height == 0 ||
        boot->bpp != 32 ||
        boot->memory_model != 1 ||
        boot->red_mask_size != 8 || boot->green_mask_size != 8 ||
        boot->blue_mask_size != 8 ||
        boot->red_position > 24 || boot->green_position > 24 ||
        boot->blue_position > 24 ||
        boot->width > FB_MAX_WIDTH ||
        boot->height > FB_MAX_HEIGHT ||
        (boot->pitch & 3u) != 0u ||
        boot->pitch < (uint32_t)boot->width * 4u)
        return 0;

    if ((((0xFFu << boot->red_position) & (0xFFu << boot->green_position)) != 0u) ||
        (((0xFFu << boot->red_position) & (0xFFu << boot->blue_position)) != 0u) ||
        (((0xFFu << boot->green_position) & (0xFFu << boot->blue_position)) != 0u))
        return 0;

    stride = (uint32_t)boot->pitch / 4u;
    if (stride < boot->width || stride > FB_MAX_WIDTH)
        return 0;

    fb_front = (volatile uint8_t *)boot->address;
    width = boot->width;
    height = boot->height;
    pitch_bytes = boot->pitch;
    pitch_pixels = stride;
    boot_red_shift = boot->red_position;
    boot_green_shift = boot->green_position;
    boot_blue_shift = boot->blue_position;
    ready = 1;

    FbCleanScreen32(0);
    FbPresent32();
    return 1;
}

uint32_t FbGetWidth32(void)       { return width; }
uint32_t FbGetHeight32(void)      { return height; }
uint32_t FbGetPitchBytes32(void)  { return pitch_bytes; }
uint32_t FbGetPitchPixels32(void) { return pitch_pixels; }
uint32_t *FbGetAddress32(void)    { return fb_back; }

void FbMarkDirty(uint32_t x0, uint32_t y0, uint32_t x1, uint32_t y1)
{
    if (!ready || x0 >= width || y0 >= height || x1 < x0 || y1 < y0)
        return;

    if (x1 >= width)
        x1 = width - 1u;
    if (y1 >= height)
        y1 = height - 1u;

    if (!dirty) {
        dx0 = x0;
        dy0 = y0;
        dx1 = x1;
        dy1 = y1;
        dirty = 1;
        return;
    }

    if (x0 < dx0) dx0 = x0;
    if (y0 < dy0) dy0 = y0;
    if (x1 > dx1) dx1 = x1;
    if (y1 > dy1) dy1 = y1;
}

void FbPrintPixel32(uint32_t x, uint32_t y, uint32_t color)
{
    if (!ready || x >= width || y >= height)
        return;

    fb_back[(size_t)y * pitch_pixels + x] = color & 0x00FFFFFFu;
    FbMarkDirty(x, y, x, y);
}

uint32_t FbReadPixel32(uint32_t x, uint32_t y)
{
    if (!ready || x >= width || y >= height)
        return 0;

    return fb_back[(size_t)y * pitch_pixels + x];
}

void FbCleanScreen32(uint32_t color)
{
    FbFillRect32(0, 0, width, height, color);
}

void FbFillRect32(uint32_t x, uint32_t y,
                  uint32_t w, uint32_t h, uint32_t color)
{
    uint32_t row, col;

    if (!ready || x >= width || y >= height || w == 0 || h == 0)
        return;

    if (w > width - x)  w = width - x;
    if (h > height - y) h = height - y;

    FbMarkDirty(x, y, x + w - 1u, y + h - 1u);

    for (row = 0; row < h; ++row) {
        uint32_t *dst = fb_back + (size_t)(y + row) * pitch_pixels + x;
        for (col = 0; col < w; ++col)
            dst[col] = color & 0x00FFFFFFu;
    }
}

void FbDrawRect32(uint32_t x, uint32_t y,
                  uint32_t w, uint32_t h, uint32_t color)
{
    if (w == 0 || h == 0)
        return;

    FbFillRect32(x, y, w, 1, color);
    if (h > 1)
        FbFillRect32(x, y + h - 1u, w, 1, color);

    FbFillRect32(x, y, 1, h, color);
    if (w > 1)
        FbFillRect32(x + w - 1u, y, 1, h, color);
}

/* Copy within the back buffer. Direction-aware traversal preserves overlap. */
void FbCopyRect32(uint32_t sx, uint32_t sy,
                  uint32_t dx, uint32_t dy,
                  uint32_t w, uint32_t h)
{
    uint32_t row, col;

    if (!ready || w == 0 || h == 0 ||
        sx >= width || dx >= width || sy >= height || dy >= height)
        return;

    if (w > width - sx)  w = width - sx;
    if (w > width - dx)  w = width - dx;
    if (h > height - sy) h = height - sy;
    if (h > height - dy) h = height - dy;

    if (dy > sy) {
        for (row = h; row > 0; --row) {
            uint32_t *dst = fb_back + (size_t)(dy + row - 1u) * pitch_pixels + dx;
            const uint32_t *src = fb_back + (size_t)(sy + row - 1u) * pitch_pixels + sx;
            for (col = 0; col < w; ++col)
                dst[col] = src[col];
        }
    } else {
        for (row = 0; row < h; ++row) {
            uint32_t *dst = fb_back + (size_t)(dy + row) * pitch_pixels + dx;
            const uint32_t *src = fb_back + (size_t)(sy + row) * pitch_pixels + sx;

            if (dy == sy && dx > sx) {
                for (col = w; col > 0; --col)
                    dst[col - 1u] = src[col - 1u];
            } else {
                for (col = 0; col < w; ++col)
                    dst[col] = src[col];
            }
        }
    }

    FbMarkDirty(dx, dy, dx + w - 1u, dy + h - 1u);
}

void FrDrawLine32(uint32_t x0, uint32_t y0,
                  uint32_t x1, uint32_t y1, uint32_t color)
{
    int32_t dx = (int32_t)x1 - (int32_t)x0;
    int32_t dy = (int32_t)y1 - (int32_t)y0;
    int32_t sx = dx < 0 ? -1 : 1;
    int32_t sy = dy < 0 ? -1 : 1;
    int32_t err;

    if (dx < 0) dx = -dx;
    if (dy < 0) dy = -dy;
    err = dx - dy;

    for (;;) {
        FbPrintPixel32(x0, y0, color);
        if (x0 == x1 && y0 == y1)
            break;

        {
            int32_t e2 = 2 * err;
            if (e2 > -dy) {
                err -= dy;
                x0 = (uint32_t)((int32_t)x0 + sx);
            }
            if (e2 < dx) {
                err += dx;
                y0 = (uint32_t)((int32_t)y0 + sy);
            }
        }
    }
}

void FbDrawChar32(uint8_t c, uint32_t x, uint32_t y, uint32_t color)
{
    uint32_t row, col;

    if (c >= 128)
        return;

    for (row = 0; row < FONT_HEIGHT; ++row) {
        uint8_t bits = font8x16[c][row];
        for (col = 0; col < FONT_WIDTH; ++col) {
            if (bits & (0x80u >> col))
                FbPrintPixel32(x + col, y + row, color);
        }
    }
}

void FbDrawCharScaled32(uint8_t c, uint32_t x, uint32_t y,
                        uint32_t scale, uint32_t color)
{
    uint32_t row, col;

    if (scale == 0 || scale > 16 || c >= 128)
        return;

    for (row = 0; row < FONT_HEIGHT; ++row) {
        uint8_t bits = font8x16[c][row];
        for (col = 0; col < FONT_WIDTH; ++col) {
            if (bits & (0x80u >> col))
                FbFillRect32(x + col * scale, y + row * scale,
                             scale, scale, color);
        }
    }
}

void FbPrintString32(const char *s, uint32_t x, uint32_t y, uint32_t color)
{
    uint32_t start = x;

    if (s == NULL)
        return;

    while (*s) {
        if (*s == '\n') {
            x = start;
            y += FONT_HEIGHT;
        } else if (*s == '\t') {
            x += FONT_WIDTH * 4u;
        } else {
            if (width < FONT_WIDTH || x > width - FONT_WIDTH) {
                x = start;
                y += FONT_HEIGHT;
            }
            FbDrawChar32((uint8_t)*s, x, y, color);
            x += FONT_WIDTH;
        }
        ++s;
    }
}

/* Present only the accumulated dirty rectangle to the hardware framebuffer. */
void FbPresent32(void)
{
    uint32_t y, x;

    if (!ready || !dirty)
        return;

    for (y = dy0; y <= dy1; ++y) {
        volatile uint32_t *dst =
            (volatile uint32_t *)(void *)(fb_front + (size_t)y * pitch_bytes);
        const uint32_t *src =
            fb_back + (size_t)y * pitch_pixels;

        for (x = dx0; x <= dx1; ++x)
            dst[x] =
                (((src[x] >> 16) & 0xFFu) <<  boot_red_shift) |
                (((src[x] >>  8) & 0xFFu) <<  boot_green_shift) |
                (((src[x]      ) & 0xFFu) <<  boot_blue_shift);
    }

    dirty = 0;
}
