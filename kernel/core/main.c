#include <stdint.h>
#include "boot/bootinfo.h"
#include "video/framebuffer.h"
#include "terminal/terminal.h"
#include "arch/x86_64/interrupts.h"
#include "arch/x86_64/pit.h"

#define C_BG       0x000000u
#define C_CYAN     0x00FFFFu
#define C_WHITE    0xFFFFFFu
#define C_GREEN    0x00FF00u
#define C_MUTED    0xAAAAAAu
#define C_PANEL    0x222222u

void kernel_main(const fb_boot_info_t *boot) {
    if (!FbInit32(boot)) {
        for (;;) __asm__ volatile ("cli; hlt");
    }

    TerminalInit32();
    TerminalClear32(C_BG);

    InterruptInit();
    PitInit(100);

    FbFillRect32(0, 0, FbGetWidth32(), 42, C_PANEL);
    FbFillRect32(0, 40, FbGetWidth32(), 2, C_CYAN);
    FbPrintString32("FELSOBLOOD - SYSTEM CONSOLE", 8, 8, C_CYAN);
    FbPrintString32("BIOS / MBR / STAGE2 / VGA / x86-64", 8, 28, C_MUTED);
    FbPresent32();

    TerminalSetCursor32(8, 56);
    TerminalWrite32("FELSOBlood framebuffer terminal initialized.\n", C_GREEN);
    TerminalWrite32("Legacy VGA mode 13h framebuffer active. No VBE.\n", C_WHITE);
    TerminalWrite32("Framebuffer: ", C_MUTED);
    TerminalIntWrite32(FbGetWidth32(), C_WHITE);
    TerminalWrite32(" x ", C_MUTED);
    TerminalIntWrite32(FbGetHeight32(), C_WHITE);
    TerminalWrite32(" pixels; 8 bpp indexed VGA.\n", C_MUTED);
    TerminalWrite32("IDT + remapped PIC initialized.\n", C_GREEN);
    TerminalWrite32("PIT channel 0 running at ", C_MUTED);
    TerminalIntWrite32(PitGetFrequency(), C_WHITE);
    TerminalWrite32(" Hz.\n", C_MUTED);
    TerminalWrite32("Interrupts enabled.\n", C_CYAN);
    InterruptEnable();
    for (;;) __asm__ volatile ("hlt");
}
