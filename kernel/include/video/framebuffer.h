#ifndef FELSOBLOOD_FRAMEBUFFER_H
#define FELSOBLOOD_FRAMEBUFFER_H
#include <stdint.h>
#include "boot/bootinfo.h"
int FbInit32(const fb_boot_info_t *boot);
uint32_t FbGetWidth32(void);
uint32_t FbGetHeight32(void);
uint32_t FbGetPitchBytes32(void);
uint32_t FbGetPitchPixels32(void);
uint32_t *FbGetAddress32(void);
void FbMarkDirty(uint32_t x0,uint32_t y0,uint32_t x1,uint32_t y1);
void FbPrintPixel32(uint32_t x,uint32_t y,uint32_t color);
uint32_t FbReadPixel32(uint32_t x,uint32_t y);
void FbCleanScreen32(uint32_t color);
void FbFillRect32(uint32_t x,uint32_t y,uint32_t w,uint32_t h,uint32_t color);
void FbDrawRect32(uint32_t x,uint32_t y,uint32_t w,uint32_t h,uint32_t color);
void FbCopyRect32(uint32_t sx,uint32_t sy,uint32_t dx,uint32_t dy,uint32_t w,uint32_t h);
void FrDrawLine32(uint32_t x0,uint32_t y0,uint32_t x1,uint32_t y1,uint32_t color);
void FbDrawChar32(uint8_t c,uint32_t x,uint32_t y,uint32_t color);
void FbDrawCharScaled32(uint8_t c,uint32_t x,uint32_t y,uint32_t scale,uint32_t color);
void FbPrintString32(const char *s,uint32_t x,uint32_t y,uint32_t color);
void FbPresent32(void);
#endif
