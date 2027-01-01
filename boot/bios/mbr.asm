BITS 16
ORG 0x7C00
start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    cld
    mov [boot_drive], dl
    mov ah, 0x41
    mov bx, 0x55AA
    mov dl, [boot_drive]
    int 0x13
    jc disk_error
    cmp bx, 0xAA55
    jne disk_error
    test cx, 1
    jz disk_error
    mov si, dap
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error
    mov dl, [boot_drive]
    jmp 0x0000:0x8000
disk_error:
    cld
    mov si, msg
.print:
    lodsb
    test al, al
    jz .halt
    mov ah, 0x0E
    int 0x10
    jmp .print
.halt:
    cli
    hlt
    jmp .halt
boot_drive: db 0
msg: db 'FELSOBlood: disk read failed', 0
align 4
dap:
    db 0x10, 0
    dw 8
    dw 0x8000, 0
    dq 1
times 446-($-$$) db 0
times 64 db 0
dw 0xAA55
