    .section .text.entry,"ax"
    .align 2
    .global _native_entry
    .type _native_entry,@function
_native_entry:
    /*
     * Match the verified Ikaruga/Daytona descriptor-entry sequence.
     * The descriptor enters at 0x0C028000; derive that source address
     * without using the loader's stack.
     */
    bsr 1f
    nop
1:
    sts pr,r8
    add #-4,r8

    /*
     * Match the known-working v338 descriptor handoff: BL=1 as well as
     * IMASK=15 while relocating code/prefix and installing the startup.
     * The reference ports later enable normal exception handling in their
     * own startup; this bootstrap must not vector through the blank prefix
     * before it has installed/selected its runtime.
     */
    mov.l .Lsr_mask,r0
    ldc r0,sr

    /*
     * Relocate the complete bootstrap to P1 RAM. From this point onward,
     * all hardware initialization and C code execute from the relocated
     * image, not from the descriptor buffer.
     */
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

    /* Match both reference ports: copy the 0x8000-byte descriptor prefix. */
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

    /* The custom startup now owns video, board and memory initialization. */
    mov.l .Ltemporary_stack,r15
    mov.l .Lstartup,r0
    jmp @r0
    nop

    .align 2
.Lsr_mask:          .long 0x500000f0
.Lcode_dest:        .long 0x8c001000
.Lcode_bytes:       .long _bootstrap_size
.Lprefix_bytes:     .long 0x00008000
.Lprefix_dest:      .long 0x8c008000
.Ltemporary_stack:  .long 0x8c00f400
.Lstartup:          .long _native_start
    .size _native_entry,.-_native_entry
