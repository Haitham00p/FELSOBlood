BITS 64
DEFAULT REL
SECTION .text
EXTERN InterruptDispatch
GLOBAL InterruptStubTable
GLOBAL isr_default

%macro ISR_NOERR 1
GLOBAL isr_%1
isr_%1:
    push qword 0
    push qword %1
    jmp isr_common
%endmacro

%macro ISR_ERR 1
GLOBAL isr_%1
isr_%1:
    push qword %1
    jmp isr_common
%endmacro

ISR_NOERR 0
ISR_NOERR 1
ISR_NOERR 2
ISR_NOERR 3
ISR_NOERR 4
ISR_NOERR 5
ISR_NOERR 6
ISR_NOERR 7
ISR_ERR   8
ISR_NOERR 9
ISR_ERR   10
ISR_ERR   11
ISR_ERR   12
ISR_ERR   13
ISR_ERR   14
ISR_NOERR 15
ISR_NOERR 16
ISR_ERR   17
ISR_NOERR 18
ISR_NOERR 19
ISR_NOERR 20
ISR_ERR   21
ISR_NOERR 22
ISR_NOERR 23
ISR_NOERR 24
ISR_NOERR 25
ISR_NOERR 26
ISR_NOERR 27
ISR_NOERR 28
ISR_ERR   29
ISR_ERR   30
ISR_NOERR 31

%assign vec 32
%rep 16
    ISR_NOERR vec
    %assign vec vec+1
%endrep

GLOBAL isr_default
isr_default:
    push qword 0
    push qword 255
    jmp isr_common

isr_common:
    cld
    push r15
    push r14
    push r13
    push r12
    push r11
    push r10
    push r9
    push r8
    push rsi
    push rdi
    push rbp
    push rdx
    push rcx
    push rbx
    push rax

    mov rdi, rsp
    mov rbx, rsp
    and rsp, -16
    call InterruptDispatch
    mov rsp, rbx

    pop rax
    pop rbx
    pop rcx
    pop rdx
    pop rbp
    pop rdi
    pop rsi
    pop r8
    pop r9
    pop r10
    pop r11
    pop r12
    pop r13
    pop r14
    pop r15
    add rsp, 16
    iretq

SECTION .rodata
align 8
InterruptStubTable:
%assign vec 0
%rep 48
    dq isr_%+vec
    %assign vec vec+1
%endrep
