#ifndef FELSOBLOOD_TERMINAL_H
#define FELSOBLOOD_TERMINAL_H
#include <stdint.h>
#include <stdbool.h>
typedef struct {
    uint32_t cols, rows;
    uint32_t cursor_col, cursor_row;
    uint32_t framebuffer_width, framebuffer_height, framebuffer_pitch_pixels;
} term_screen_t;
term_screen_t *TerminalGetScreen(void);
void TerminalInit32(void);
void TerminalPutChar32(char c,uint32_t color);
void TerminalWrite32(const char *str,uint32_t color);
void TerminalBeginBatch32(void);
void TerminalEndBatch32(void);
void TerminalIntWrite32(uint64_t value,uint32_t color);
void TerminalWriteUInt64(uint64_t value,uint32_t color);
void TerminalWriteInt64(int64_t value,uint32_t color);
void TerminalWriteHex64(uint64_t value,uint32_t color);
void TerminalWritePointer(const void *ptr,uint32_t color);
void TerminalClear32(uint32_t color);
void TerminalSetCursor32(uint32_t x,uint32_t y);
void TerminalGetCursor32(uint32_t *x,uint32_t *y);
void TerminalPrintLine32(const char *str,uint32_t color);
void TerminalNewLine32(uint32_t color);
void TerminalBackspace32(uint32_t color);
void TerminalScroll32(void);
void TerminalPrintHex64(uint64_t value);
void TerminalPrintHex64Compact(uintptr_t value);
void TerminalWriteScaled32(const char *str,uint32_t x,uint32_t y,uint32_t scale,uint32_t color);
void TerminalBlinkUpdate(void);
void TerminalSetActivePane(uint32_t pane);
uint32_t TerminalGetActivePane(void);
bool TerminalIsSplit(void);
void TerminalSplitEnable(void);
void TerminalSplitDisablePromote(uint32_t pane);
uint32_t TerminalGetPaneCols32(void);
void TerminalRedrawInputLine32(const char *prompt,uint32_t prompt_color,const char *command,uint32_t command_color,uint32_t command_pos);
#endif
