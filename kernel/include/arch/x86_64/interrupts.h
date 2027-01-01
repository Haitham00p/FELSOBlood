#ifndef FELSOBLOOD_INTERRUPTS_H
#define FELSOBLOOD_INTERRUPTS_H

#include <stdint.h>

typedef struct interrupt_frame {
    uint64_t rax, rbx, rcx, rdx, rbp, rdi, rsi;
    uint64_t r8, r9, r10, r11, r12, r13, r14, r15;
    uint64_t vector, error_code;
    uint64_t rip, cs, rflags;
} interrupt_frame_t;

typedef void (*irq_handler_t)(interrupt_frame_t *frame);

void InterruptInit(void);
void InterruptEnable(void);
void InterruptDisable(void);
void InterruptRegisterHandler(uint8_t irq, irq_handler_t handler);
uint64_t InterruptGetCount(uint8_t irq);
void InterruptDispatch(interrupt_frame_t *frame);

#endif
