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

    ; Initialize the Bochs Graphics Adapter directly through DISPI I/O ports.
    ; This does NOT call INT 10h / VBE. The PCI BAR0 supplies the real LFB address.
    call bga_init
    jc video_error

    ; Boot framebuffer handoff structure at physical 0x6000.
    ; Layout matches kernel/include/boot/bootinfo.h exactly.
    mov dword [0x6000], 0x46424F4F
    mov eax, [fb_address]
    mov [0x6004], eax
    mov word [0x6008], 1024
    mov word [0x600A], 768
    mov ax, [fb_pitch]
    mov [0x600C], ax
    mov byte [0x600E], 32
    mov byte [0x600F], 8       ; red mask size
    mov byte [0x6010], 16      ; red position
    mov byte [0x6011], 8       ; green mask size
    mov byte [0x6012], 8       ; green position
    mov byte [0x6013], 8       ; blue mask size
    mov byte [0x6014], 0       ; blue position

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

; BGA DISPI registers: index 0x1CE, data 0x1CF.
; We use the emulated Bochs/QEMU adapter as the first linear-framebuffer backend.
; PCI 00:00..00:1F is scanned for QEMU/Bochs VGA ID 1234:1111.
bga_init:
    ; Check for a compatible DISPI implementation (BGA ID B0C0..B0C5).
    mov dx, 0x01CE
    xor ax, ax
    out dx, ax
    mov dx, 0x01CF
    in ax, dx
    cmp ax, 0xB0C2             ; LFB support starts with BGA revision 2.
    jb .fail
    cmp ax, 0xB0C5
    ja .fail

    ; Find the PCI device and read BAR0 (the framebuffer physical address).
    xor si, si
.pci_scan:
    mov eax, 0x80000000
    movzx edx, si
    shl edx, 11
    or eax, edx
    mov dx, 0x0CF8
    out dx, eax
    mov dx, 0x0CFC
    in eax, dx
    cmp eax, 0x11111234
    je .pci_found
    inc si
    cmp si, 32
    jb .pci_scan
    jmp .fail

.pci_found:
    mov eax, 0x80000010
    movzx edx, si
    shl edx, 11
    or eax, edx
    mov dx, 0x0CF8
    out dx, eax
    mov dx, 0x0CFC
    in eax, dx
    test eax, 1
    jnz .fail                    ; BAR0 must be a memory BAR.
    mov edx, eax
    and edx, 6
    cmp edx, 4
    je .fail                     ; This boot handoff currently supports 32-bit BARs.
    and eax, 0xFFFFFFF0
    test eax, eax
    jz .fail
    mov [fb_address], eax

    ; Enable PCI memory-space decoding for the adapter.
    mov eax, 0x80000004
    movzx edx, si
    shl edx, 11
    or eax, edx
    mov dx, 0x0CF8
    out dx, eax
    mov dx, 0x0CFC
    in ax, dx
    or ax, 2                    ; PCI_COMMAND_MEMORY
    mov bx, ax
    mov eax, 0x80000004
    movzx edx, si
    shl edx, 11
    or eax, edx
    mov dx, 0x0CF8
    out dx, eax
    mov dx, 0x0CFC
    mov ax, bx
    out dx, ax

    ; Disable display, program 1024x768x32, then enable LFB without clearing VRAM.
    mov dx, 0x01CE
    mov ax, 4
    out dx, ax
    mov dx, 0x01CF
    xor ax, ax
    out dx, ax

    mov dx, 0x01CE
    mov ax, 1
    out dx, ax
    mov dx, 0x01CF
    mov ax, 1024
    out dx, ax

    mov dx, 0x01CE
    mov ax, 2
    out dx, ax
    mov dx, 0x01CF
    mov ax, 768
    out dx, ax

    mov dx, 0x01CE
    mov ax, 3
    out dx, ax
    mov dx, 0x01CF
    mov ax, 32
    out dx, ax

    ; Set an explicit virtual surface. The LFB stride is VIRT_WIDTH * 4.
    mov dx, 0x01CE
    mov ax, 6
    out dx, ax
    mov dx, 0x01CF
    mov ax, 1024
    out dx, ax

    mov dx, 0x01CE
    mov ax, 7
    out dx, ax
    mov dx, 0x01CF
    mov ax, 768
    out dx, ax

    mov dx, 0x01CE
    mov ax, 4
    out dx, ax
    mov dx, 0x01CF
    mov ax, 0x00C1             ; ENABLE | LFB_ENABLED | NOCLEARMEM
    out dx, ax

    ; Read back the programmed virtual width and derive the real byte pitch.
    mov dx, 0x01CE
    mov ax, 6
    out dx, ax
    mov dx, 0x01CF
    in ax, dx
    cmp ax, 1024
    jne .fail
    movzx eax, ax
    shl eax, 2
    cmp eax, 0xFFFF
    ja .fail
    mov [fb_pitch], ax

    ; Verify the active mode instead of passing guessed metadata to the kernel.
    mov dx, 0x01CE
    mov ax, 1
    out dx, ax
    mov dx, 0x01CF
    in ax, dx
    cmp ax, 1024
    jne .fail
    mov dx, 0x01CE
    mov ax, 2
    out dx, ax
    mov dx, 0x01CF
    in ax, dx
    cmp ax, 768
    jne .fail
    mov dx, 0x01CE
    mov ax, 3
    out dx, ax
    mov dx, 0x01CF
    in ax, dx
    cmp ax, 32
    jne .fail

    clc
    ret
.fail:
    stc
    ret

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

    ; The identity map above is WB by default. The PCI BAR0 framebuffer is
    ; device memory, so mark every 2 MiB PDE touched by the visible surface
    ; UC using PCD|PWT (bits 4 and 3). This prevents WB caching of VRAM.
    ; Surface bytes = pitch * height; include the BAR's offset in its 2 MiB page.
    mov eax, [fb_address]
    mov edx, eax
    and edx, 0x001FFFFF
    movzx ecx, word [fb_pitch]
    imul ecx, 768
    add ecx, edx
    add ecx, 0x001FFFFF
    shr ecx, 21
    shr eax, 21
    test ecx, ecx
    jz .paging_error
    mov edx, eax
    shr edx, 21
    add edx, ecx
    cmp edx, 2048
    ja .paging_error
    lea edi, [0xB000 + eax * 8]
.mark_fb_uc:
    or dword [edi], 0x18       ; PCD | PWT => PAT entry 3 (UC by reset default)
    add edi, 8
    loop .mark_fb_uc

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

.paging_error:
    cli
    hlt
    jmp .paging_error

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
fb_address: dd 0
fb_pitch: dw 0
disk_msg: db 'FELSOBlood: kernel read failed', 0
cpu_msg: db 'FELSOBlood: CPU needs CPUID, MSR, PAE and x86-64', 0
video_msg: db 'FELSOBlood: BGA/PCI linear framebuffer unavailable', 0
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
