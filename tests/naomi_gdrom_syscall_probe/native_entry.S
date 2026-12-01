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

    /*
     * v327 early-entry checkpoint.
     *
     * This VGA/RGB565 setup and blue fill run directly from the descriptor
     * entry address, before copying code to RAM, installing a stack, entering
     * C, or touching the resident bridge. If this screen stays black, the
     * failure is at/before descriptor entry or in the NAOMI video path itself.
     */
    mov.l .Lvideo_cfg,r1
    mov.l @r1,r0
    or #8,r0
    mov.l r0,@r1

    mov.l .Lfb_cfg_1,r1
    mov.l @r1,r0
    mov #-2,r2
    and r2,r0
    mov.l r0,@r1

    mov.l .Lborder_color,r1
    mov #0,r0
    mov.l r0,@r1

    mov.l .Lfb_cfg_1,r1
    mov.l .Lfb_cfg_value,r0
    mov.l r0,@r1
    mov.l .Lfb_cfg_2,r1
    mov #9,r0
    mov.l r0,@r1
    mov.l .Lrender_modulo,r1
    mov.l .Lrender_modulo_value,r0
    mov.l r0,@r1
    mov.l .Lfb_size,r1
    mov.l .Lfb_size_value,r0
    mov.l r0,@r1
    mov.l .Lvpos_irq,r1
    mov.l .Lvpos_value,r0
    mov.l r0,@r1
    mov.l .Lil_cfg,r1
    mov.l .Lil_cfg_value,r0
    mov.l r0,@r1
    mov.l .Lborder_x,r1
    mov.l .Lborder_x_value,r0
    mov.l r0,@r1
    mov.l .Lscan_clk,r1
    mov.l .Lscan_value,r0
    mov.l r0,@r1
    mov.l .Lborder_y,r1
    mov.l .Lborder_y_value,r0
    mov.l r0,@r1

    mov.l .Lvideo_cfg,r1
    mov.l @r1,r0
    mov.l .Lclear_100,r2
    and r2,r0
    mov.l r0,@r1

    mov.l .Lbitmap_x,r1
    mov.l .Lbitmap_x_value,r0
    mov.l r0,@r1
    mov.l .Lbitmap_y,r1
    mov.l .Lbitmap_y_value,r0
    mov.l r0,@r1
    mov.l .Lfb_addr,r1
    mov #0,r0
    mov.l r0,@r1

    mov.l .Lcable_cfg,r1
    mov.l @r1,r0
    mov.l .Lcable_mask,r2
    and r2,r0
    mov.l r0,@r1

    mov.l .Lvideo_cfg,r1
    mov.l @r1,r0
    mov.l .Lclear_blank,r2
    and r2,r0
    mov.l r0,@r1
    mov.l .Lfb_cfg_1,r1
    mov.l @r1,r0
    mov #1,r2
    or r2,r0
    mov.l r0,@r1

    /* Solid blue RGB565 frame: no stack, C runtime, or RAM copy required. */
    mov.l .Lframebuffer,r1
    mov.l .Lpixel_count,r2
    mov #31,r0
.Lfill_early_frame:
    mov.w r0,@r1
    add #2,r1
    dt r2
    bf .Lfill_early_frame
    nop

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
.Lvideo_cfg:        .long 0xa05f80e8
.Lfb_cfg_1:         .long 0xa05f8044
.Lborder_color:     .long 0xa05f8040
.Lfb_cfg_value:     .long 0x00800004
.Lfb_cfg_2:         .long 0xa05f8048
.Lrender_modulo:    .long 0xa05f804c
.Lrender_modulo_value: .long 160
.Lfb_size:          .long 0xa05f805c
.Lfb_size_value:    .long 0x00177d3f
.Lvpos_irq:         .long 0xa05f80cc
.Lvpos_value:       .long 0x00150208
.Lil_cfg:           .long 0xa05f80d0
.Lil_cfg_value:     .long 0x00000100
.Lborder_x:         .long 0xa05f80d4
.Lborder_x_value:   .long 0x007e0345
.Lscan_clk:         .long 0xa05f80d8
.Lscan_value:       .long 0x020c0359
.Lborder_y:         .long 0xa05f80dc
.Lborder_y_value:   .long 0x00240104
.Lclear_100:        .long 0xfffffeff
.Lbitmap_x:         .long 0xa05f80ec
.Lbitmap_x_value:   .long 172
.Lbitmap_y:         .long 0xa05f80f0
.Lbitmap_y_value:   .long 0x00280028
.Lfb_addr:          .long 0xa05f8050
.Lcable_cfg:        .long 0xa0702c00
.Lcable_mask:       .long 0xfffffcff
.Lclear_blank:      .long 0xfffffff7
.Lframebuffer:      .long 0xa5000000
.Lpixel_count:      .long 0x0004b000
.Lcode_dest:        .long 0x8c001000
.Lcode_bytes:       .long _bootstrap_size
.Lprefix_bytes:     .long 0x00008000
.Lprefix_dest:      .long 0x8c008000
.Ltemporary_stack:  .long 0x8c00f400
.Lstartup:          .long _native_start
    .size _native_entry,.-_native_entry
