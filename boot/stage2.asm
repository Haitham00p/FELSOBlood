BITS 16
ORG 0x8000
stage2_start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    sti
    mov [boot_drive], dl
    mov si, kernel_dap
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error
    in al, 0x92
    or al, 2
    and al, 0xFE
    out 0x92, al
    cli
    lgdt [gdt_descriptor]
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp CODE32:protected_mode

disk_error:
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

BITS 32
protected_mode:
    mov ax, DATA32
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, 0x7C00
    mov edi, 0x9000
    xor eax, eax
    mov ecx, 3072
    rep stosd
    mov dword [0x9000], 0xA003
    mov dword [0xA000], 0xB003
    mov edi, 0xB000
    mov eax, 0x83
    mov ecx, 512
.fill:
    mov [edi], eax
    mov dword [edi+4], 0
    add eax, 0x200000
    add edi, 8
    loop .fill
    mov eax, 0x9000
    mov cr3, eax
    mov eax, cr4
    or eax, 1 << 5
    mov cr4, eax
    mov ecx, 0xC0000080
    rdmsr
    or eax, 1 << 8
    wrmsr
    mov eax, cr0
    or eax, 1 << 31
    mov cr0, eax
    jmp CODE64:long_mode

BITS 64
long_mode:
    mov ax, DATA32
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov rsp, 0x7C00
    xor rbp, rbp
    mov rax, 0x10000
    jmp rax

BITS 16
boot_drive: db 0
msg: db 'FELSOBlood: kernel read failed', 0
align 4
kernel_dap:
    db 0x10, 0
    dw 64
    dw 0, 0x1000
    dq 5
align 8
gdt_start:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
    dq 0x00AF9A000000FFFF
gdt_end:
gdt_descriptor:
    dw gdt_end-gdt_start-1
    dd gdt_start
CODE32 equ 0x08
DATA32 equ 0x10
CODE64 equ 0x18
