BITS 64
SECTION .text
GLOBAL _start
EXTERN kernel_main
EXTERN __bss_start
EXTERN __bss_end
_start:
    cli
    cld
    mov rsp, 0x1000000
    and rsp, -16
    xor rbp, rbp
    lea rdi, [rel __bss_start]
    lea rcx, [rel __bss_end]
    sub rcx, rdi
    xor eax, eax
    rep stosb
    mov rdi, 0x6000
    call kernel_main
.hang:
    hlt
    jmp .hang
