    .section .text,"ax"
    .align 2
    .global _vf3_native_copy_retail
    .type _vf3_native_copy_retail,@function
_vf3_native_copy_retail:
    mov.l .Lstage_source,r0
    mov.l .Lretail_destination,r1
    mov.l .Lretail_words,r2
.Lcopy_words:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lcopy_words
    nop
    rts
    nop
    .align 2
.Lstage_source:       .long 0xad100000
.Lretail_destination:.long 0xac010000
.Lretail_words:      .long 0x00048000
    .size _vf3_native_copy_retail,.-_vf3_native_copy_retail
