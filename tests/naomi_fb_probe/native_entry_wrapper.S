    .section .text.entry,"ax"
    .align 2
    .global _entry_wrapper
    .global _entry_wrapper_start
    .global _entry_wrapper_end
    .type _entry_wrapper,@function

_entry_wrapper_start:
_entry_wrapper:
    /* Entry is 0x0C028000; derive that address without a stack. */
    bsr 1f
    nop
1:
    sts pr,r8
    add #-4,r8

    /* Match the reference NAOMI descriptor-entry interrupt state. */
    mov.l .Lsr_mask,r0
    ldc r0,sr

    /* Mirror the reference copy of the entry stub into P1 RAM. */
    mov.l .Lwrapper_dest,r1
    mov.l .Lwrapper_size,r2
    mov r8,r3
.Lcopy_wrapper:
    mov.l @r3+,r0
    mov.l r0,@r1
    add #4,r1
    add #-4,r2
    cmp/pl r2
    bt .Lcopy_wrapper

    /*
     * Do NOT copy the descriptor prefix to 0x8C008000 here. Unlike the
     * reference ports' custom startup, KOS crt0 may still rely on the
     * loader's stack/runtime data in this region. Preserve it for this
     * isolated KOS handoff test.
     */

    /*
     * The known-good KOS PVR probe is stored at entry+0x1000 in the
     * descriptor payload. Relocate its complete linked image to its normal
     * P1 load address, then enter its KOS startup.
     */
    mov r8,r3
    mov.l .Lapp_offset,r0
    add r0,r3
    mov.l .Lapp_dest,r1
    mov.l .Lapp_bytes,r2
.Lcopy_app:
    mov.l @r3+,r0
    mov.l r0,@r1
    add #4,r1
    add #-4,r2
    cmp/pl r2
    bt .Lcopy_app

    /*
     * KOS startup.S pushes PR onto the incoming stack before switching to
     * its own arch_stack_16m (0x8D000000) stack. A descriptor-entry loader
     * stack is not guaranteed, so supply valid NAOMI RAM for that first push.
     */
    mov.l .Ltemporary_stack,r15
    mov.l .Lapp_entry,r0
    jmp @r0
    nop

    .align 2
.Lsr_mask:          .long 0x400000f0
.Lwrapper_dest:     .long 0x8c001000
.Lwrapper_size:     .long _entry_wrapper_end - _entry_wrapper_start
 .Lapp_offset:       .long 0x00001000
.Lapp_dest:         .long 0x8c020000
.Lapp_bytes:        .long APP_BYTES
 .Lapp_entry:        .long 0x8c020000
.Ltemporary_stack:  .long 0x8d000000

_entry_wrapper_end:
    .size _entry_wrapper,.-_entry_wrapper
