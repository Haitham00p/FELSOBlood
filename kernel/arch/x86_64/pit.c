#include <stdint.h>
#include "arch/x86_64/interrupts.h"
#include "arch/x86_64/pit.h"

#define PIT_CHANNEL0 0x40u
#define PIT_COMMAND  0x43u
#define PIT_MODE3    0x36u

static volatile uint64_t pit_ticks;
static uint32_t pit_frequency;

static inline void outb(uint16_t port, uint8_t value) {
    __asm__ volatile ("outb %0, %1" : : "a"(value), "Nd"(port));
}

static void PitIRQHandler(interrupt_frame_t *frame) {
    (void)frame;
    ++pit_ticks;
}

void PitInit(uint32_t frequency_hz) {
    if (frequency_hz == 0)
        frequency_hz = 100;

    uint32_t divisor = PIT_INPUT_HZ / frequency_hz;
    if (divisor < 1)
        divisor = 1;
    if (divisor > 65535)
        divisor = 65535;

    pit_frequency = PIT_INPUT_HZ / divisor;
    pit_ticks = 0;

    /* Channel 0, low byte then high byte, square-wave mode. */
    outb(PIT_COMMAND, PIT_MODE3);
    outb(PIT_CHANNEL0, (uint8_t)(divisor & 0xFFu));
    outb(PIT_CHANNEL0, (uint8_t)((divisor >> 8) & 0xFFu));

    InterruptRegisterHandler(0, PitIRQHandler);
}

uint64_t PitGetTicks(void) {
    return pit_ticks;
}

uint32_t PitGetFrequency(void) {
    return pit_frequency;
}

uint64_t PitGetUptimeMilliseconds(void) {
    uint32_t frequency = pit_frequency;
    if (frequency == 0)
        return 0;
    return (pit_ticks * 1000u) / frequency;
}
