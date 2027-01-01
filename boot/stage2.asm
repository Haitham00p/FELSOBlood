BITS 16
ORG 0x8000
stage2_start:
    cli
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov sp, 0x7C00
    cld
    mov [boot_drive], dl
    sti
    call cpu_check
    jc cpu_error

    ; Load the kernel from LBA 9 (after MBR + 8-sector stage2).
    mov si, kernel_dap
    mov ah, 0x42
    mov dl, [boot_drive]
    int 0x13
    jc disk_error

    ; Obtain a VBE mode with a 32-bit linear framebuffer.
    call vbe_find_mode
    jc no_vbe

    ; Enable A20, then enter protected mode.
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
    mov si, disk_msg
    jmp print_error
cpu_error:
    mov si, cpu_msg
    jmp print_error
no_vbe:
    mov si, vbe_msg
print_error:
    cld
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

; Verify CPUID, MSR, PAE and long-mode support before touching EFER.
cpu_check:
    pushfd
    pop eax
    mov [saved_flags], eax
    xor eax, 0x00200000
    push eax
    popfd
    pushfd
    pop eax
    xor eax, [saved_flags]
    jz .fail
    mov eax, [saved_flags]
    push eax
    popfd
    mov eax, 0x80000000
    cpuid
    cmp eax, 0x80000001
    jb .fail
    mov eax, 0x80000001
    cpuid
    test edx, 1 << 29
    jz .fail
    mov eax, 1
    cpuid
    test edx, 1 << 5
    jz .fail
    test edx, 1 << 6
    jz .fail
    clc
    ret
.fail:
    mov eax, [saved_flags]
    push eax
    popfd
    stc
    ret

; VBE controller info at 0x5000, mode info at 0x5100.
; Select first supported 32bpp linear-framebuffer mode.
vbe_find_mode:
    mov dword [0x5000], 0x32454256 ; Request VBE 2.x controller data ('VBE2').
    mov ax, 0x4F00
    mov di, 0x5000
    int 0x10
    cmp ax, 0x004F
    jne .fail
    mov ax, [0x500E]
    mov [mode_list_off], ax
    mov ax, [0x5010]
    mov [mode_list_seg], ax
.next_mode:
    mov ax, [mode_list_seg]
    mov es, ax
    mov di, [mode_list_off]
    mov cx, [es:di]
    add word [mode_list_off], 2
    cmp cx, 0xFFFF
    je .fail
    mov [candidate_mode], cx
    xor ax, ax
    mov es, ax
    mov di, 0x5100
    mov ax, 0x4F01
    int 0x10
    cmp ax, 0x004F
    jne .next_mode
    test word [0x5100], 0x0001
    jz .next_mode
    test word [0x5100], 0x0010
    jz .next_mode
    test word [0x5100], 0x0080
    jz .next_mode
    cmp byte [0x511B], 6       ; Direct-color memory model.
    jne .next_mode
    cmp byte [0x5119], 32
    jne .next_mode
    cmp word [0x5112], 1920
    ja .next_mode
    cmp word [0x5114], 1080
    ja .next_mode
    mov ax, [candidate_mode]
    mov bx, ax
    or bx, 0x4000
    mov ax, 0x4F02
    int 0x10
    cmp ax, 0x004F
    jne .next_mode

    ; Boot framebuffer handoff block at physical 0x6000.
    mov dword [0x6000], 0x46424F4F ; shared boot-info signature
    mov eax, [0x5128]             ; PhysBasePtr
    mov [0x6004], eax
    mov ax, [0x5112]              ; XResolution
    mov [0x6008], ax
    mov ax, [0x5114]              ; YResolution
    mov [0x600A], ax
    mov ax, [0x5110]              ; BytesPerScanLine
    mov [0x600C], ax
    mov byte [0x600E], 32         ; BitsPerPixel
    mov al, [0x511F]
    mov [0x600F], al
    mov al, [0x5120]
    mov [0x6010], al
    mov al, [0x5121]
    mov [0x6011], al
    mov al, [0x5122]
    mov [0x6012], al
    mov al, [0x5123]
    mov [0x6013], al
    mov al, [0x5124]
    mov [0x6014], al
    clc
    ret
.fail:
    stc
    ret

BITS 32
protected_mode:
    cld
    mov ax, DATA32
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, 0x7C00

    ; Identity-map the first 4 GiB using 2 MiB pages.
    ; PML4=0x9000, PDPT=0xA000, PDs=0xB000..0xE000.
    mov edi, 0x9000
    xor eax, eax
    mov ecx, 6144
    rep stosd
    mov dword [0x9000], 0xA003
    mov dword [0xA000], 0xB003
    mov dword [0xA008], 0xC003
    mov dword [0xA010], 0xD003
    mov dword [0xA018], 0xE003

    mov edi, 0xB000
    mov eax, 0x83
    mov ecx, 2048
.fill_pages:
    mov [edi], eax
    mov dword [edi+4], 0
    add eax, 0x200000
    add edi, 8
    loop .fill_pages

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
saved_flags: dd 0
mode_list_off: dw 0
mode_list_seg: dw 0
candidate_mode: dw 0
disk_msg: db 'FELSOBlood: kernel read failed', 0
cpu_msg: db 'FELSOBlood: CPU needs CPUID, MSR, PAE and x86-64', 0
vbe_msg: db 'FELSOBlood: no 32bpp VBE LFB mode', 0
align 8
kernel_dap:
    db 0x10, 0
    dw 127
    dw 0, 0x1000
    dq 9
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
