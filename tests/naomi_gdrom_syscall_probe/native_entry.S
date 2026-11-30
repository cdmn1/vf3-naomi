    .section .text.entry,"ax"
    .align 2
    .global _native_entry
    .type _native_entry,@function
_native_entry:
    /* PC-relative entry stub: the descriptor starts us at 0x0C028000. */
    bsr 1f
    nop
1:
    sts pr,r8
    add #-4,r8
    mov.l .Lsr_mask,r0
    ldc r0,sr

    /* Copy this complete bootstrap from the descriptor buffer to P1 RAM. */
    mov.l .Lcode_dest,r1
    mov.l .Lcode_bytes,r2
    mov r8,r3
.Lcopy_code:
    mov.l @r3+,r0
    mov.l r0,@r1
    add #4,r1
    add #-4,r2
    cmp/pl r2
    bt .Lcopy_code

    /* The reference ports also copy the complete 0x8000-byte prefix. */
    mov.l .Lprefix_bytes,r2
    mov r8,r3
    sub r2,r3
    mov.l .Lprefix_dest,r1
.Lcopy_prefix:
    mov.l @r3+,r0
    mov.l r0,@r1
    add #4,r1
    add #-4,r2
    cmp/pl r2
    bt .Lcopy_prefix

    mov.l .Ltemporary_stack,r15
    mov.l .Lstartup,r0
    jmp @r0
    nop

    .align 2
.Lsr_mask:          .long 0x400000f0
.Lcode_dest:        .long 0x8c001000
.Lcode_bytes:       .long (_bootstrap_file_end - _bootstrap_start)
.Lprefix_bytes:     .long 0x00008000
.Lprefix_dest:      .long 0x8c008000
.Ltemporary_stack:  .long 0x8c00f400
.Lstartup:          .long _native_start
    .size _native_entry,.-_native_entry
