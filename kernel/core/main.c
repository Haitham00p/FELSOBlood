#include <stdint.h>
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

void kernel_main(const fb_boot_info_t *boot) {
    if (!FbInit32(boot)) {
        for (;;) __asm__ volatile ("cli; hlt");
    }

    TerminalInit32();
    TerminalClear32(C_BG);

    InterruptInit();
    PitInit(100);

    FbPrintString32("FELSOBLOOD SYSTEM", 16, 16, C_CYAN);
    FbPrintString32("------------------------------", 16, 36, C_MUTED);
    FbPrintString32("BIOS / MBR / STAGE2 / BGA LFB / x86-64", 16, 56, C_MUTED);
    FbPresent32();

    TerminalSetCursor32(16, 88);
    TerminalWrite32("FELSOBlood framebuffer terminal initialized.\n", C_GREEN);
    TerminalWrite32("Bochs/QEMU linear framebuffer initialized by Stage 2.\n", C_WHITE);
    TerminalWrite32("Framebuffer: ", C_MUTED);
    TerminalIntWrite32(FbGetWidth32(), C_WHITE);
    TerminalWrite32(" x ", C_MUTED);
    TerminalIntWrite32(FbGetHeight32(), C_WHITE);
    TerminalWrite32(" pixels; 32 bpp RGB.\n", C_MUTED);
    TerminalWrite32("IDT + remapped PIC initialized.\n", C_GREEN);
    TerminalWrite32("PIT channel 0 running at ", C_MUTED);
    TerminalIntWrite32(PitGetFrequency(), C_WHITE);
    TerminalWrite32(" Hz.\n", C_MUTED);
    TerminalWrite32("Interrupts enabled.\n", C_CYAN);
    InterruptEnable();
    for (;;) __asm__ volatile ("hlt");
}
