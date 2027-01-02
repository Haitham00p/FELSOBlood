#include "video/framebuffer.h"
#include "font.h"
#include <stddef.h>
#define FB_MAX_WIDTH 1920u
#define FB_MAX_HEIGHT 1080u
static volatile uint8_t *fb_front;
static uint32_t fb_back[FB_MAX_WIDTH*FB_MAX_HEIGHT];
static uint32_t width,height,pitch;
static int ready,dirty;
static uint32_t dx0,dy0,dx1,dy1;
static uint8_t pack(uint32_t c) {
    return (uint8_t)((((c >> 16) & 0xE0u)) |
                     (((c >> 11) & 0x1Cu)) |
                     (((c >> 6) & 0x03u)));
}
static void outb(uint16_t port, uint8_t value) {
    __asm__ volatile ("outb %0, %1" : : "a"(value), "Nd"(port));
}
static void FbInitVgaPalette(void) {
    uint16_t i;
    outb(0x3C8, 0);
    for (i = 0; i < 256; ++i) {
        uint8_t r = (uint8_t)(((i >> 5) & 7u) * 9u);
        uint8_t g = (uint8_t)(((i >> 2) & 7u) * 9u);
        uint8_t b = (uint8_t)((i & 3u) * 21u);
        outb(0x3C9, r);
        outb(0x3C9, g);
        outb(0x3C9, b);
    }
}
int FbInit32(const fb_boot_info_t *boot){
    if(!boot||boot->magic!=FB_BOOT_MAGIC||!boot->address||
       !boot->width||!boot->height||boot->bpp!=32||
       boot->width>FB_MAX_WIDTH||boot->height>FB_MAX_HEIGHT||
       boot->pitch<(uint32_t)boot->width*4u)return 0;
    fb_front=(volatile uint8_t *)(uintptr_t)boot->address;
    width=boot->width;height=boot->height;pitch=boot->pitch;
    FbInitVgaPalette();
    ready=1;
    FbCleanScreen32(0);
    FbPresent32();
    return 1;
}
uint32_t FbGetWidth32(void){return width;}
uint32_t FbGetHeight32(void){return height;}
uint32_t FbGetPitchBytes32(void){return pitch;}
uint32_t FbGetPitchPixels32(void){return width;}
uint32_t *FbGetAddress32(void){return fb_back;}
void FbMarkDirty(uint32_t x0,uint32_t y0,uint32_t x1,uint32_t y1){
    if(!ready||x0>=width||y0>=height||x1<x0||y1<y0)return;
    if (x1 >= width) {
        x1 = width - 1u;
    }
    if (y1 >= height) {
        y1 = height - 1u;
    }
    if(!dirty){dx0=x0;dy0=y0;dx1=x1;dy1=y1;dirty=1;}
    else{if(x0<dx0)dx0=x0;if(y0<dy0)dy0=y0;if(x1>dx1)dx1=x1;if(y1>dy1)dy1=y1;}
}
void FbPrintPixel32(uint32_t x,uint32_t y,uint32_t color){
    if(!ready||x>=width||y>=height)return;
    fb_back[(size_t)y*width+x]=color&0x00FFFFFFu;
    FbMarkDirty(x,y,x,y);
}
uint32_t FbReadPixel32(uint32_t x,uint32_t y){
    if(!ready||x>=width||y>=height)return 0;
    return fb_back[(size_t)y*width+x];
}
void FbCleanScreen32(uint32_t color){FbFillRect32(0,0,width,height,color);}
void FbFillRect32(uint32_t x,uint32_t y,uint32_t w,uint32_t h,uint32_t color){
    uint32_t yy,xx;if(!ready||x>=width||y>=height||!w||!h)return;
    if(w>width-x)w=width-x;
    if(h>height-y)h=height-y;
    FbMarkDirty(x,y,x+w-1u,y+h-1u);
    for(yy=0;yy<h;yy++){uint32_t *row=fb_back+(size_t)(y+yy)*width+x;
        for(xx=0;xx<w;xx++)row[xx]=color&0x00FFFFFFu;}
}
void FbDrawRect32(uint32_t x,uint32_t y,uint32_t w,uint32_t h,uint32_t c){
    if(!w||!h)return;
    FbFillRect32(x,y,w,1,c);if(h>1)FbFillRect32(x,y+h-1u,w,1,c);
    FbFillRect32(x,y,1,h,c);if(w>1)FbFillRect32(x+w-1u,y,1,h,c);
}
void FbCopyRect32(uint32_t sx,uint32_t sy,uint32_t dx,uint32_t dy,uint32_t w,uint32_t h){
    uint32_t row,col;if(!ready||!w||!h||sx>=width||dx>=width||sy>=height||dy>=height)return;
    if (w > width - sx) {
        w = width - sx;
    }
    if (w > width - dx) {
        w = width - dx;
    }
    if (h > height - sy) {
        h = height - sy;
    }
    if (h > height - dy) {
        h = height - dy;
    }
    if(dy>sy){for(row=h;row>0;row--)for(col=0;col<w;col++)fb_back[(size_t)(dy+row-1u)*width+dx+col]=fb_back[(size_t)(sy+row-1u)*width+sx+col];}
    else{for(row=0;row<h;row++){if(dx>sx){for(col=w;col>0;col--)fb_back[(size_t)(dy+row)*width+dx+col-1u]=fb_back[(size_t)(sy+row)*width+sx+col-1u];}
        else for(col=0;col<w;col++)fb_back[(size_t)(dy+row)*width+dx+col]=fb_back[(size_t)(sy+row)*width+sx+col];}}
    FbMarkDirty(dx,dy,dx+w-1u,dy+h-1u);
}
void FrDrawLine32(uint32_t x0,uint32_t y0,uint32_t x1,uint32_t y1,uint32_t c){
    int32_t dx=(int32_t)x1-(int32_t)x0,dy=(int32_t)y1-(int32_t)y0;
    int32_t sx=dx<0?-1:1,sy=dy<0?-1:1,err;
    if(dx<0)dx=-dx;
    if(dy<0)dy=-dy;
    err=dx-dy;
    for(;;){FbPrintPixel32(x0,y0,c);if(x0==x1&&y0==y1)break;
        {int32_t e2=2*err;if(e2>-dy){err-=dy;x0=(uint32_t)((int32_t)x0+sx);}
         if(e2<dx){err+=dx;y0=(uint32_t)((int32_t)y0+sy);}}
    }
}
void FbDrawChar32(uint8_t c,uint32_t x,uint32_t y,uint32_t color){
    uint32_t row,col;if(c>=128)return;
    for(row=0;row<16;row++){uint8_t bits=font8x16[c][row];
        for(col=0;col<8;col++)if(bits&(0x80u>>col))FbPrintPixel32(x+col,y+row,color);}
}
void FbDrawCharScaled32(uint8_t c,uint32_t x,uint32_t y,uint32_t scale,uint32_t color){
    uint32_t row,col;if(!scale||c>=128||scale>16)return;
    for(row=0;row<16;row++){uint8_t bits=font8x16[c][row];
        for(col=0;col<8;col++)if(bits&(0x80u>>col))FbFillRect32(x+col*scale,y+row*scale,scale,scale,color);}
}
void FbPrintString32(const char *s,uint32_t x,uint32_t y,uint32_t color){
    uint32_t start=x;if(!s)return;
    while(*s){if(*s=='\n'){x=start;y+=16;}else if(*s=='\t'){x+=32;}
        else{if(x+8>width){x=start;y+=16;}FbDrawChar32((uint8_t)*s,x,y,color);x+=8;}s++;}
}
void FbPresent32(void){
    uint32_t y,x;if(!ready||!dirty)return;
    for(y=dy0;y<=dy1;y++){
        volatile uint8_t *dst=fb_front+(size_t)y*pitch;
        const uint32_t *src=fb_back+(size_t)y*width;
        for(x=dx0;x<=dx1;x++)dst[x]=pack(src[x]);
    }
    dirty=0;
}
