    .section .vf3_resident_text,"ax"
    .align 2
    .global _vf3_exception_entry
    .type _vf3_exception_entry,@function

/*
 * Final-handoff exception diagnostic.
 *
 * This handler intentionally contains no C calls, register capture, helper
 * calls, local arrays, or resident-global accesses after the stack switch.
 * It paints the known 640x480 Naomi framebuffer directly, then overlays
 * white and green blocks. If the blocks appear after the deliberate TRAPA,
 * hardware exception dispatch and the resident assembly handler are alive.
 */
_vf3_exception_entry:
    mov.l .Lexc_stack_ptr,r0
    mov.l @r0,r15

    /* Resolve the active Naomi framebuffer base. */
    mov.l .Lfbreg_addr,r0
    mov.l @r0,r1
    mov.l .Lfb_mask,r2
    and r2,r1
    mov.l .Lvram_base,r2
    or r2,r1

    /* Select RGB555 or RGB565 marker colours from FBCFG. */
    mov.l .Lfb_cfg_addr,r0
    mov.l @r0,r0
    shlr2 r0
    and #3,r0
    tst r0,r0
    bf .Lmode_565
    mov.l .Lred_1555,r3
    mov.l .Lwhite_1555,r4
    mov.l .Lgreen_1555,r5
    bra .Lcolors_ready
    nop
.Lmode_565:
    mov.l .Lred_565,r3
    mov.l .Lwhite_565,r4
    mov.l .Lgreen_565,r5
.Lcolors_ready:

    /* Full red background: 640 x 480 pixels. */
    mov.l .Lpixel_count,r6
.Lred_fill:
    mov.w r3,@r1
    add #2,r1
    dt r6
    bf .Lred_fill

    /* Re-read framebuffer base; draw a 48 x 24 white block at (8,12). */
    mov.l .Lfbreg_addr,r0
    mov.l @r0,r1
    mov.l .Lfb_mask,r2
    and r2,r1
    mov.l .Lvram_base,r2
    or r2,r1
    mov.l .Lwhite_offset,r0
    add r0,r1
    mov #24,r6
.Lwhite_row:
    mov #48,r7
.Lwhite_pixel:
    mov.w r4,@r1
    add #2,r1
    dt r7
    bf .Lwhite_pixel
    mov.l .Lrow_skip,r0
    add r0,r1
    dt r6
    bf .Lwhite_row

    /* Draw a 48 x 24 green block at (8,44). */
    mov.l .Lfbreg_addr,r0
    mov.l @r0,r1
    mov.l .Lfb_mask,r2
    and r2,r1
    mov.l .Lvram_base,r2
    or r2,r1
    mov.l .Lgreen_offset,r0
    add r0,r1
    mov #24,r6
.Lgreen_row:
    mov #48,r7
.Lgreen_pixel:
    mov.w r5,@r1
    add #2,r1
    dt r7
    bf .Lgreen_pixel
    mov.l .Lrow_skip,r0
    add r0,r1
    dt r6
    bf .Lgreen_row

.Lexception_halt:
    bra .Lexception_halt
    nop

    .align 4
.Lexc_stack_ptr: .long _vf3_exception_stack_top
.Lfbreg_addr:    .long 0xa05f8050
.Lfb_cfg_addr:   .long 0xa05f8044
.Lfb_mask:       .long 0x007fffff
.Lvram_base:     .long 0xa5000000
.Lpixel_count:   .long 307200
.Lwhite_offset:  .long 15376
.Lgreen_offset:  .long 56336
.Lrow_skip:      .long 1184
.Lred_1555:      .long 0x00007c00
.Lwhite_1555:    .long 0x00007fff
.Lgreen_1555:    .long 0x000003e0
.Lred_565:       .long 0x0000f800
.Lwhite_565:     .long 0x0000ffff
.Lgreen_565:     .long 0x000007e0
    .size _vf3_exception_entry,.-_vf3_exception_entry

/*
 * Retained isolated capture diagnostic. It is not used by the final-handoff
 * exception handler above.
 */
    .align 2
    .global _vf3_exception_capture_probe
    .type _vf3_exception_capture_probe,@function
_vf3_exception_capture_probe:
    mov r4,r15
    mov.l .Lprobe_info,r1
    stc spc,r0
    mov.l r0,@r1
    stc ssr,r0
    mov.l r0,@(4,r1)
    stc sgr,r0
    mov.l r0,@(8,r1)
    mov.l .Lprobe_expevt,r2
    mov.l @r2,r0
    mov.l r0,@(12,r1)
    mov.l .Lprobe_tea,r2
    mov.l @r2,r0
    mov.l r0,@(16,r1)
    stc sr,r0
    mov.l r0,@(20,r1)
    mov.l .Lprobe_draw,r0
    jsr @r0
    nop
.Lprobe_loop:
    bra .Lprobe_loop
    nop
    .align 4
.Lprobe_info:   .long _vf3_exception_info
.Lprobe_expevt: .long 0xff000024
.Lprobe_tea:    .long 0xff00000c
.Lprobe_draw:   .long _vf3_diag_exception_draw_once
    .size _vf3_exception_capture_probe,.-_vf3_exception_capture_probe
