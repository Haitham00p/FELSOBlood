#include <stdint.h>
#include "arch/x86_64/interrupts.h"
#include "terminal/terminal.h"

#define IDT_ENTRIES 256u
#define PIC1_COMMAND 0x20u
#define PIC1_DATA    0x21u
#define PIC2_COMMAND 0xA0u
#define PIC2_DATA    0xA1u
#define PIC_EOI      0x20u

typedef struct __attribute__((packed)) {
    uint16_t offset_low;
    uint16_t selector;
    uint8_t ist;
    uint8_t attributes;
    uint16_t offset_middle;
    uint32_t offset_high;
    uint32_t reserved;
} idt_entry_t;

typedef struct __attribute__((packed)) {
    uint16_t limit;
    uint64_t base;
} idtr_t;

typedef void (*stub_fn)(void);

extern void *InterruptStubTable[48];
extern void isr_default(void);

static idt_entry_t idt[IDT_ENTRIES] __attribute__((aligned(16)));
static irq_handler_t irq_handlers[16];
static volatile uint64_t irq_counts[16];
static uint16_t pic_mask = 0xFFFFu;
static uint16_t code_selector;

static inline void outb(uint16_t port, uint8_t value) {
    __asm__ volatile ("outb %0, %1" : : "a"(value), "Nd"(port));
}

static inline uint8_t inb(uint16_t port) {
    uint8_t value;
    __asm__ volatile ("inb %1, %0" : "=a"(value) : "Nd"(port));
    return value;
}

static inline void io_wait(void) {
    outb(0x80, 0);
}

static void IdtSetGate(uint8_t vector, uintptr_t handler) {
    idt_entry_t *entry = &idt[vector];
    entry->offset_low = (uint16_t)(handler & 0xFFFFu);
    entry->selector = code_selector; /* Use the code segment Limine entered with. */
    entry->ist = 0;
    entry->attributes = 0x8Eu; /* Present, ring 0, interrupt gate. */
    entry->offset_middle = (uint16_t)((handler >> 16) & 0xFFFFu);
    entry->offset_high = (uint32_t)(handler >> 32);
    entry->reserved = 0;
}

static void PicSetMask(uint16_t mask) {
    pic_mask = mask;
    outb(PIC1_DATA, (uint8_t)(mask & 0xFFu));
    outb(PIC2_DATA, (uint8_t)(mask >> 8));
}

static void PicRemap(void) {
    uint8_t master_mask = inb(PIC1_DATA);
    uint8_t slave_mask = inb(PIC2_DATA);

    outb(PIC1_COMMAND, 0x11); io_wait();
    outb(PIC2_COMMAND, 0x11); io_wait();
    outb(PIC1_DATA, 0x20); io_wait();
    outb(PIC2_DATA, 0x28); io_wait();
    outb(PIC1_DATA, 0x04); io_wait();
    outb(PIC2_DATA, 0x02); io_wait();
    outb(PIC1_DATA, 0x01); io_wait();
    outb(PIC2_DATA, 0x01); io_wait();

    PicSetMask((uint16_t)(master_mask | 0x00u) |
               ((uint16_t)slave_mask << 8));
    PicSetMask(0xFFFFu);
}

void InterruptInit(void) {
    __asm__ volatile ("cli");
    __asm__ volatile ("mov %%cs, %0" : "=r"(code_selector));
    if (code_selector == 0)
        for (;;) __asm__ volatile ("hlt");
    for (uint32_t i = 0; i < IDT_ENTRIES; ++i) {
        uint64_t *words = (uint64_t *)&idt[i];
        words[0] = 0;
        words[1] = 0;
    }

    for (uint32_t i = 0; i < IDT_ENTRIES; ++i)
        IdtSetGate((uint8_t)i, (uintptr_t)isr_default);
    for (uint32_t i = 0; i < 48; ++i)
        IdtSetGate((uint8_t)i, (uintptr_t)((stub_fn *)InterruptStubTable)[i]);

    idtr_t descriptor = {
        .limit = (uint16_t)(sizeof(idt) - 1u),
        .base = (uint64_t)(uintptr_t)idt
    };
    __asm__ volatile ("lidt %0" : : "m"(descriptor));
    PicRemap();

    for (uint32_t i = 0; i < 16; ++i) {
        irq_handlers[i] = 0;
        irq_counts[i] = 0;
    }
}

void InterruptDisable(void) {
    __asm__ volatile ("cli" : : : "memory");
}

void InterruptEnable(void) {
    __asm__ volatile ("sti" : : : "memory");
}

void InterruptRegisterHandler(uint8_t irq, irq_handler_t handler) {
    if (irq >= 16)
        return;

    uint64_t flags;
    __asm__ volatile ("pushfq; popq %0; cli" : "=r"(flags) : : "memory");
    irq_handlers[irq] = handler;

    uint16_t mask = pic_mask;
    if (handler != 0) {
        mask &= (uint16_t)~(1u << irq);
        if (irq >= 8)
            mask &= (uint16_t)~(1u << 2); /* Unmask master cascade. */
    } else {
        mask |= (uint16_t)(1u << irq);
    }
    PicSetMask(mask);

    if (flags & (1ull << 9))
        __asm__ volatile ("sti" : : : "memory");
}

uint64_t InterruptGetCount(uint8_t irq) {
    return irq < 16 ? irq_counts[irq] : 0;
}

static int PicIsSpurious(uint8_t irq) {
    if (irq == 7) {
        outb(PIC1_COMMAND, 0x0B);
        return (inb(PIC1_COMMAND) & 0x80u) == 0;
    }
    if (irq == 15) {
        outb(PIC2_COMMAND, 0x0B);
        if ((inb(PIC2_COMMAND) & 0x80u) == 0) {
            outb(PIC1_COMMAND, PIC_EOI);
            return 1;
        }
    }
    return 0;
}

void InterruptDispatch(interrupt_frame_t *frame) {
    uint64_t vector = frame->vector;

    if (vector < 32) {
        InterruptDisable();
        TerminalWrite32("\n[FATAL] CPU exception: ", 0xFF6060u);
        TerminalIntWrite32((uint32_t)vector, 0xFFFFFFFFu);
        TerminalWrite32("  error=0x", 0xFFB86Bu);
        TerminalWriteHex64(frame->error_code, 0xFFFFFFFFu);
        TerminalWrite32("\nCPU halted.\n", 0xFF6060u);
        for (;;) __asm__ volatile ("hlt");
    }

    if (vector >= 32 && vector <= 47) {
        uint8_t irq = (uint8_t)(vector - 32u);
        if (PicIsSpurious(irq))
            return;

        ++irq_counts[irq];
        irq_handler_t handler = irq_handlers[irq];
        if (handler != 0)
            handler(frame);

        /* Slave PIC must be acknowledged before master PIC. */
        if (irq >= 8)
            outb(PIC2_COMMAND, PIC_EOI);
        outb(PIC1_COMMAND, PIC_EOI);
        return;
    }

    /* Reserved/unexpected vectors land here instead of triple-faulting. */
    InterruptDisable();
    TerminalWrite32("\n[FATAL] Unexpected interrupt vector: ", 0xFF6060u);
    TerminalIntWrite32((uint32_t)vector, 0xFFFFFFFFu);
    TerminalWrite32("\nCPU halted.\n", 0xFF6060u);
    for (;;) __asm__ volatile ("hlt");
}
