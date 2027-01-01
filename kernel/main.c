#include <stdint.h>
static volatile uint16_t *const vga = (volatile uint16_t *)0xB8000;
static void put(const char *s, unsigned row, uint8_t color) {
    unsigned i = 0;
    while (s[i] && i < 80) {
        vga[row * 80 + i] = ((uint16_t)color << 8) | (uint8_t)s[i];
        ++i;
    }
}
void kernel_main(void) {
    for (unsigned i = 0; i < 2000; ++i) vga[i] = 0x0720;
    put("FELSOBlood", 2, 0x0B);
    put("BIOS MBR -> Stage 2 -> x86-64 long mode -> kernel", 4, 0x0F);
    put("Kernel entry reached successfully.", 5, 0x0A);
    put("Blood compiler/runtime integration is a separate pending stage.", 7, 0x0E);
    for (;;) __asm__ volatile ("hlt");
}
