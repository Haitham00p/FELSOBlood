OUTPUT_FORMAT(elf64-x86-64)
OUTPUT_ARCH(i386:x86-64)
ENTRY(_start)

PHDRS
{
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}

SECTIONS
{
    /* Limine requires x86-64 kernel PT_LOAD segments in the higher half. */
    . = 0xffffffff80000000;

    .limine_requests_start : ALIGN(8) {
        KEEP(*(.limine_requests_start))
    } :text

    .limine_requests : ALIGN(8) {
        KEEP(*(.limine_requests))
    } :text

    .limine_requests_end : ALIGN(8) {
        KEEP(*(.limine_requests_end))
    } :text

    .text : ALIGN(0x1000) {
        *(.text .text.*)
    } :text

    .rodata : ALIGN(0x1000) {
        *(.rodata .rodata.*)
    } :text

    .data : ALIGN(0x1000) {
        *(.data .data.*)
    } :data

    .bss (NOLOAD) : ALIGN(0x1000) {
        __bss_start = .;
        *(COMMON)
        *(.bss .bss.*)
        __bss_end = .;
    } :data

    /DISCARD/ : {
        *(.comment)
        *(.eh_frame*)
        *(.note*)
    }
}
