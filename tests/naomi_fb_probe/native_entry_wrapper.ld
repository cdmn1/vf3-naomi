OUTPUT_FORMAT("elf32-shl")
OUTPUT_ARCH(sh)
ENTRY(_entry_wrapper)

SECTIONS
{
    . = 0x8c001000;
    .text :
    {
        KEEP(*(.text.entry))
        *(.text*)
    }

    /DISCARD/ :
    {
        *(.comment*)
        *(.note*)
        *(.eh_frame*)
        *(.gcc_except_table*)
    }
}
