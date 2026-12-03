    .section .text,"ax"
    .align 2

    /*
     * SH-4 instruction-cache synchronization, matching KallistiOS
     * arch_icache_sync_range(): run the critical loop from uncached P2,
     * mask interrupts, write back matching operand-cache lines, invalidate
     * the corresponding instruction-cache entries, then restore SR.
     *
     * C ABI: r4 = start address, r5 = byte count.
     */
    .global _vf3_icache_sync_range
    .type _vf3_icache_sync_range,@function

_vf3_icache_sync_range:
    tst      r5, r5
    mov.l    vf3_ic_sync_real_ptr, r0
    bt       .Lvf3_ic_sync_exit
    mov.l    vf3_ic_sync_p2_mask, r1
    or       r1, r0
    jmp      @r0
    nop

.Lvf3_ic_sync_real:
    stc      sr, r0
    mov.l    r0, @-r15
    mov.l    vf3_ic_sync_ormask, r1
    or       r1, r0
    ldc      r0, sr

    add      r4, r5
    mov.l    vf3_ic_sync_align_mask, r0
    and      r0, r4
    mov.l    vf3_ic_sync_array, r1
    mov.l    vf3_ic_sync_entry_mask, r2
    mov.l    vf3_ic_sync_tag_mask, r3

    .align 2
.Lvf3_ic_sync_loop:
    mov      r4, r6
    add      #32, r4
    mov      r6, r7
    and      r2, r6
    cmp/hi   r4, r5
    or       r1, r6
    ocbwb    @r7
    and      r3, r7
    bt/s     .Lvf3_ic_sync_loop
    mov.l    r7, @r6

    nop
    nop
    nop
    nop
    nop
    nop
    nop

    mov.l    @r15+, r0
    ldc      r0, sr

.Lvf3_ic_sync_exit:
    rts
    nop

    .align 2
vf3_ic_sync_array:
    .long    0xf0000000
vf3_ic_sync_entry_mask:
    .long    0x00001fe0
vf3_ic_sync_tag_mask:
    .long    0xfffffc00
vf3_ic_sync_real_ptr:
    .long    .Lvf3_ic_sync_real
vf3_ic_sync_p2_mask:
    .long    0xa0000000
vf3_ic_sync_ormask:
    .long    0x100000f0
vf3_ic_sync_align_mask:
    .long    0xffffffe0

    .size _vf3_icache_sync_range,.-_vf3_icache_sync_range
