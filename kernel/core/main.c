#include <stdint.h>
#include "boot/bootinfo.h"
#include "video/framebuffer.h"
#include "terminal/terminal.h"
#include "arch/x86_64/interrupts.h"
#include "arch/x86_64/pit.h"

#define C_BG       0x07111Fu
#define C_CYAN     0x42D9FFu
#define C_WHITE    0xEAF6FFu
#define C_GREEN    0x72F1B8u
#define C_MUTED    0x8295A8u
#define C_PANEL    0x101E2Cu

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
    FbPrintString32("FELSOBLOOD  /  KERNEL CONSOLE", 24, 13, C_CYAN);
    FbPrintString32("BIOS MBR  >  STAGE 2  >  VBE LFB  >  x86-64", 24, 58, C_MUTED);
    FbPresent32();

    TerminalSetCursor32(24, 112);
    TerminalWrite32("FELSOBlood framebuffer terminal initialized.\n", C_GREEN);
    TerminalWrite32("NullOS terminal core adapted to a BIOS/VBE boot path.\n", C_WHITE);
    TerminalWrite32("Framebuffer: ", C_MUTED);
    TerminalIntWrite32(FbGetWidth32(), C_WHITE);
    TerminalWrite32(" x ", C_MUTED);
    TerminalIntWrite32(FbGetHeight32(), C_WHITE);
    TerminalWrite32(" pixels; 32 bpp.\n", C_MUTED);
    TerminalWrite32("IDT + remapped PIC initialized.\n", C_GREEN);
    TerminalWrite32("PIT channel 0 running at ", C_MUTED);
    TerminalIntWrite32(PitGetFrequency(), C_WHITE);
    TerminalWrite32(" Hz.\n", C_MUTED);
    TerminalWrite32("Interrupts enabled.\n", C_CYAN);
    InterruptEnable();
    for (;;) __asm__ volatile ("hlt");
}
