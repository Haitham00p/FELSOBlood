BITS 64
DEFAULT REL
SECTION .text
GLOBAL _start
EXTERN kernel_main

_start:
    cli
    cld
    ; Limine enters using the x86-64 SysV ABI and supplies a valid stack.
    ; Keep the loader-provided stack; do not assume a physical stack address.
    and rsp, -16
    xor ebp, ebp
    call kernel_main

.hang:
    cli
    hlt
    jmp .hang
