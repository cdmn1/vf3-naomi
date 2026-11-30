OUTPUT_FORMAT("elf32-shl")
OUTPUT_ARCH(sh)
ENTRY(_native_entry)

SECTIONS
{
    . = 0x8c001000;
    _bootstrap_start = .;

    .text :
    {
        KEEP(*(.text.entry))
        *(.text.startup)
        *(.text*)
    }

    .rodata :
    {
        *(.rodata*)
    }

    .data :
    {
        *(.data*)
    }

    . = ALIGN(4);
    _bootstrap_file_end = .;
    _bootstrap_size = _bootstrap_file_end - _bootstrap_start;

    .bss (NOLOAD) :
    {
        *(.bss*)
        *(COMMON)
    }

    _bootstrap_end = .;

    /DISCARD/ :
    {
        *(.comment*)
        *(.note*)
        *(.eh_frame*)
        *(.gcc_except_table*)
    }

    ASSERT(SIZEOF(.bss) == 0, "native bootstrap must not require BSS initialization")
    ASSERT((_bootstrap_file_end - _bootstrap_start) <= 0x7000,
           "native bootstrap exceeds 0x7000-byte reference copy window")
}
