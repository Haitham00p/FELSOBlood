BITS 64
SECTION .text
GLOBAL _start
EXTERN kernel_main
_start:
    cli
    cld
    mov rsp, 0x90000
    and rsp, -16
    xor rbp, rbp
    call kernel_main
.hang:
    hlt
    jmp .hang
