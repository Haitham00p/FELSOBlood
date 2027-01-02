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

    ; Use the original IBM VGA 320x200x256 mode (Mode 13h).
    ; This is legacy VGA, not VBE. The VGA aperture is at 0xA0000.
    mov ax, 0x0013
    int 0x10
    jc video_error

    ; Boot framebuffer handoff block at physical 0x6000.
    mov dword [0x6000], 0x46424F4F
    mov dword [0x6004], 0x000A0000
    mov word [0x6008], 320
    mov word [0x600A], 200
    mov word [0x600C], 320
    mov byte [0x600E], 8
    mov byte [0x600F], 0
    mov byte [0x6010], 0
    mov byte [0x6011], 0
    mov byte [0x6012], 0
    mov byte [0x6013], 0
    mov byte [0x6014], 0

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
video_error:
    mov si, video_msg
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
video_msg: db 'FELSOBlood: VGA mode 13h failed', 0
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
