#include "terminal/terminal.h"
#include "video/framebuffer.h"
#include "font.h"
#define TERM_MAX_ROWS 128u
#define TERM_MAX_COLS 256u
#define ATTR_DIRTY 1u
typedef struct {uint8_t ch;uint8_t dirty;uint16_t pad;uint32_t fg,bg;} term_cell_t;
static term_cell_t cells[TERM_MAX_ROWS][TERM_MAX_COLS];
static uint8_t row_dirty[TERM_MAX_ROWS];
static uint32_t cols,rows,cx,cy,bg_color=0x00000000u;
static uint32_t batch_depth,active_pane;
static bool initialized,split,cursor_visible=true;
static uint32_t blink_ticks;
static uint32_t pane_x[2],pane_y[2];
static term_screen_t screen_info;
static uint32_t pane_start(uint32_t p){return split&&p?cols/2u+1u:0u;}
static uint32_t pane_cols(uint32_t p){return split?(p?cols-cols/2u-1u:cols/2u):cols;}
static uint32_t contrast(uint32_t fg,uint32_t bg){
    int32_t r=(int32_t)((fg>>16)&255u)-(int32_t)((bg>>16)&255u);
    int32_t g=(int32_t)((fg>>8)&255u)-(int32_t)((bg>>8)&255u);
    int32_t b=(int32_t)(fg&255u)-(int32_t)(bg&255u);
    if(r*r+g*g+b*b<9408)return (((bg>>16&255u)*30u+(bg>>8&255u)*59u+(bg&255u)*11u)>14000u)?0:0xFFFFFFu;
    return fg;
}
static void render_cell(uint32_t x,uint32_t y){
    term_cell_t *c=&cells[y][x];uint32_t py,px;
    uint32_t fg=c->fg,bg=c->bg;
    bool cursor=cursor_visible&&x==pane_start(active_pane)+cx&&y==cy;
    for(py=0;py<16;py++){uint8_t bits=font8x16[c->ch<128?c->ch:'?'][py];
        for(px=0;px<8;px++){
            bool ink=(bits&(0x80u>>px))!=0;
            uint32_t color=ink?fg:bg;
            if(cursor&&px<2)color=~color;
            FbPrintPixel32(x*8u+px,y*16u+py,color);
        }
    }
    c->dirty=0;
}
static void render_all(void){
    uint32_t y,x;if(!initialized)return;
    for(y=0;y<rows;y++)if(row_dirty[y]){
        for(x=0;x<cols;x++)if(cells[y][x].dirty)render_cell(x,y);
        row_dirty[y]=0;
    }
    if(split)FrDrawLine32((cols/2u)*8u-1u,0,(cols/2u)*8u-1u,rows*16u-1u,0x707070u);
    FbPresent32();
}
static void invalidate(uint32_t x,uint32_t y){if(x<cols&&y<rows){cells[y][x].dirty=1;row_dirty[y]=1;}}
static void clear_cell(uint32_t x,uint32_t y,uint32_t color){
    if(x>=cols||y>=rows)return;
    cells[y][x].ch=' ';cells[y][x].fg=0xFFFFFFu;cells[y][x].bg=color;invalidate(x,y);
}
term_screen_t *TerminalGetScreen(void){
    screen_info.cols=cols;screen_info.rows=rows;screen_info.cursor_col=cx;screen_info.cursor_row=cy;
    screen_info.framebuffer_width=FbGetWidth32();screen_info.framebuffer_height=FbGetHeight32();
    screen_info.framebuffer_pitch_pixels=FbGetPitchPixels32();return &screen_info;
}
void TerminalInit32(void){
    uint32_t x,y;cols=FbGetWidth32()/8u;rows=FbGetHeight32()/16u;
    if (cols > TERM_MAX_COLS) {
        cols = TERM_MAX_COLS;
    }
    if (rows > TERM_MAX_ROWS) {
        rows = TERM_MAX_ROWS;
    }
    if(!cols||!rows)return;
    for(y=0;y<rows;y++){row_dirty[y]=1;for(x=0;x<cols;x++){cells[y][x].ch=' ';cells[y][x].fg=0xFFFFFFu;cells[y][x].bg=bg_color;cells[y][x].dirty=1;}}
    cx=cy=active_pane=pane_x[0]=pane_y[0]=pane_x[1]=pane_y[1]=0;split=false;initialized=true;render_all();
}
void TerminalBeginBatch32(void){if(batch_depth!=UINT32_MAX)batch_depth++;}
void TerminalEndBatch32(void){if(batch_depth){batch_depth--;if(!batch_depth)render_all();}}
void TerminalNewLine32(uint32_t color){
    (void)color;if(!initialized)return;cx=0;cy++;
    if(cy>=rows)TerminalScroll32();
    pane_x[active_pane]=cx;pane_y[active_pane]=cy;
}
void TerminalScroll32(void){
    uint32_t y,x,start=pane_start(active_pane),n=pane_cols(active_pane);
    if(!initialized||!rows||!n)return;
    for(y=0;y+1<rows;y++)for(x=start;x<start+n;x++){cells[y][x]=cells[y+1][x];cells[y][x].dirty=1;row_dirty[y]=1;}
    for(x=start;x<start+n;x++)clear_cell(x,rows-1,bg_color);
    cy=rows-1;pane_y[active_pane]=cy;
    if(!batch_depth)render_all();
}
void TerminalBackspace32(uint32_t color){
    (void)color;if(!initialized||!cx)return;cx--;
    clear_cell(pane_start(active_pane)+cx,cy,bg_color);
    pane_x[active_pane]=cx;if(!batch_depth)render_all();
}
void TerminalPutChar32(char ch,uint32_t color){
    uint32_t x;if(!initialized)return;
    if(ch=='\n'){TerminalNewLine32(color);if(!batch_depth)render_all();return;}
    if(ch=='\r'){cx=0;return;}if(ch=='\b'){TerminalBackspace32(color);return;}
    if(ch=='\t'){uint32_t spaces=4u-(cx&3u);while(spaces--)TerminalPutChar32(' ',color);return;}
    if(cx>=pane_cols(active_pane))TerminalNewLine32(color);
    x=pane_start(active_pane)+cx;
    cells[cy][x].ch=(uint8_t)ch;cells[cy][x].fg=contrast(color,bg_color);cells[cy][x].bg=bg_color;invalidate(x,cy);
    cx++;pane_x[active_pane]=cx;pane_y[active_pane]=cy;
    if(!batch_depth)render_all();
}
void TerminalWrite32(const char *s,uint32_t color){if(!s)return;TerminalBeginBatch32();while(*s)TerminalPutChar32(*s++,color);TerminalEndBatch32();}
void TerminalPrintLine32(const char *s,uint32_t color){TerminalWrite32(s,color);TerminalPutChar32('\n',color);}
void TerminalClear32(uint32_t color){
    uint32_t x,y,start=pane_start(active_pane),n=pane_cols(active_pane);if(!initialized)return;
    bg_color=color;for(y=0;y<rows;y++)for(x=start;x<start+n;x++)clear_cell(x,y,color);
    cx=cy=0;pane_x[active_pane]=pane_y[active_pane]=0;if(!batch_depth)render_all();
}
void TerminalSetCursor32(uint32_t x,uint32_t y){
    if (!initialized) {
        return;
    }
    invalidate(pane_start(active_pane) + cx, cy);
    cx=x/8u;cy=y/16u;if(cx>=pane_cols(active_pane))cx=pane_cols(active_pane)-1u;if(cy>=rows)cy=rows-1u;
    pane_x[active_pane]=cx;pane_y[active_pane]=cy;invalidate(pane_start(active_pane)+cx,cy);if(!batch_depth)render_all();
}
void TerminalGetCursor32(uint32_t *x,uint32_t *y){if(x)*x=cx*8u;if(y)*y=cy*16u;}
void TerminalWriteUInt64(uint64_t v,uint32_t color){TerminalIntWrite32(v,color);}
void TerminalWriteInt64(int64_t v,uint32_t color){
    uint64_t magnitude;
    if(v<0){TerminalPutChar32('-',color);magnitude=(uint64_t)(-(v+1))+1u;}
    else magnitude=(uint64_t)v;
    TerminalIntWrite32(magnitude,color);
}
void TerminalWriteHex64(uint64_t v,uint32_t color){
    static const char h[]="0123456789ABCDEF";int i;TerminalBeginBatch32();
    TerminalWrite32("0x",color);
    for(i=60;i>=0;i-=4)TerminalPutChar32(h[(v>>(uint32_t)i)&15u],color);
    TerminalEndBatch32();
}
void TerminalWritePointer(const void *ptr,uint32_t color){TerminalWriteHex64((uint64_t)(uintptr_t)ptr,color);}
void TerminalIntWrite32(uint64_t v,uint32_t color){
    char b[21];uint32_t n=0;if(!v){TerminalPutChar32('0',color);return;}
    while(v&&n<20){b[n++]=(char)('0'+v%10u);v/=10u;}
    TerminalBeginBatch32();while(n)TerminalPutChar32(b[--n],color);TerminalEndBatch32();
}
void TerminalPrintHex64Compact(uintptr_t v){
    static const char h[]="0123456789ABCDEF";int i;bool started=false;TerminalWrite32("0x",0xFFFFFFu);
    for(i=(int)(sizeof(uintptr_t)*8)-4;i>=0;i-=4){uint8_t d=(uint8_t)((v>>(uint32_t)i)&15u);if(d||started||i==0){started=true;TerminalPutChar32(h[d],0xFFFFFFu);}}
}
void TerminalPrintHex64(uint64_t v){static const char h[]="0123456789ABCDEF";int i;TerminalWrite32("0x",0xFFFFFFu);for(i=60;i>=0;i-=4)TerminalPutChar32(h[(v>>(uint32_t)i)&15u],0xFFFFFFu);TerminalPutChar32('\n',0xFFFFFFu);}
void TerminalWriteScaled32(const char *s,uint32_t x,uint32_t y,uint32_t scale,uint32_t color){
    uint32_t start=x;if(!s||!scale||scale>16)return;while(*s){if(*s=='\n'){x=start;y+=16u*scale;}else{FbDrawCharScaled32((uint8_t)*s,x,y,scale,color);x+=8u*scale;}s++;}
}
void TerminalBlinkUpdate(void){if(!initialized)return;if(++blink_ticks<300u)return;blink_ticks=0;cursor_visible=!cursor_visible;invalidate(pane_start(active_pane)+cx,cy);if(!batch_depth)render_all();}
void TerminalSetActivePane(uint32_t p){if(!initialized||p>1||(!split&&p))return;pane_x[active_pane]=cx;pane_y[active_pane]=cy;active_pane=p;cx=pane_x[p];cy=pane_y[p];if(cx>=pane_cols(p))cx=pane_cols(p)-1u;if(cy>=rows)cy=rows-1u;invalidate(pane_start(p)+cx,cy);if(!batch_depth)render_all();}
uint32_t TerminalGetActivePane(void){return active_pane;}
bool TerminalIsSplit(void){return split;}
uint32_t TerminalGetPaneCols32(void){return pane_cols(active_pane);}
void TerminalSplitEnable(void){
    uint32_t half;if(!initialized||split)return;half=cols/2u;if(half<2||cols<5)return;
    split=true;active_pane=0;cx=pane_x[0]=cx<half?cx:half-1u;pane_y[0]=cy;pane_x[1]=pane_y[1]=0;
    {uint32_t y,x;for(y=0;y<rows;y++)for(x=0;x<cols;x++)invalidate(x,y);}if(!batch_depth)render_all();
}
void TerminalSplitDisablePromote(uint32_t p){
    uint32_t y,x,start,n;if(!initialized||!split||p>1)return;start=pane_start(p);n=pane_cols(p);
    for(y=0;y<rows;y++)for(x=0;x<cols;x++){if(x<n)cells[y][x]=cells[y][start+x];else clear_cell(x,y,bg_color);invalidate(x,y);}
    split=false;active_pane=0;cx=pane_x[p];cy=pane_y[p];if(cx>=cols)cx=cols-1;if(cy>=rows)cy=rows-1;
    pane_x[0]=cx;pane_y[0]=cy;if(!batch_depth)render_all();
}
void TerminalRedrawInputLine32(const char *prompt,uint32_t pc,const char *command,uint32_t cc,uint32_t pos){
    uint32_t i=0,start=pane_start(active_pane),n=pane_cols(active_pane),plen=0;
    if (!initialized || cy >= rows) {
        return;
    }
    if (prompt) {
        while (prompt[plen]) {
            plen++;
        }
    }
    TerminalBeginBatch32();
    for(i=0;i<n;i++){char ch=' ';uint32_t color=pc;
        if(prompt&&i<plen)ch=prompt[i];else if(command&&command[i-plen]){ch=command[i-plen];color=cc;}
        cells[cy][start+i].ch=(uint8_t)ch;cells[cy][start+i].fg=contrast(color,bg_color);cells[cy][start+i].bg=bg_color;invalidate(start+i,cy);
    }
    cx=plen+pos;if(cx>=n)cx=n-1u;pane_x[active_pane]=cx;pane_y[active_pane]=cy;
    TerminalEndBatch32();
}
