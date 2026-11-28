    .section .vf3_resident_text,"ax"
    .align 2
    .global _vf3_exception_entry
    .type _vf3_exception_entry,@function

/*
 * v223: stackless assembly exception handler.
 * No stack access and no C calls: only register operations, MMIO reads,
 * direct framebuffer writes, then a terminal loop.
 */
_vf3_exception_entry:
    mov.l .Lfbreg,r0
    mov.l @r0,r1
    mov.l .Lfbmask,r2
    and r2,r1
    mov.l .Lvram,r2
    or r2,r1

    mov.l .Lfbcfg,r0
    mov.l @r0,r3
    shlr2 r3
    mov r3,r4
    mov #3,r0
    and r0,r4

    mov.l .Lfbsz,r0
    mov.l @r0,r5
    mov.l .Lwidthmask,r2
    and r2,r5
    add #1,r5
    shll r5

    mov.l .Lwhite1555,r10
    mov.l .Lgreen1555,r12
    tst r4,r4
    bt .Lcolors_ready
    mov.l .Lwhite565,r10
    mov.l .Lgreen565,r12
.Lcolors_ready:
    mov r5,r6
    shll r6
    add #-96,r6

    mov r1,r8
    mov #24,r7
.Lwhite_row:
    mov #48,r9
.Lwhite_pixel:
    mov.w r10,@r8
    add #2,r8
    dt r9
    bf .Lwhite_pixel
    add r6,r8
    dt r7
    bf .Lwhite_row

    mov #24,r7
.Lgreen_row:
    mov #48,r9
.Lgreen_pixel:
    mov.w r12,@r8
    add #2,r8
    dt r9
    bf .Lgreen_pixel
    add r6,r8
    dt r7
    bf .Lgreen_row

.Lhalt:
    bra .Lhalt
    nop

    .align 4
.Lfbreg:      .long 0xa05f8050
.Lfbcfg:      .long 0xa05f8044
.Lfbsz:       .long 0xa05f805c
.Lfbmask:     .long 0x007fffff
.Lvram:       .long 0xa5000000
.Lwidthmask:  .long 0x000003ff
.Lwhite1555:  .long 0x00007fff
.Lgreen1555:  .long 0x000003e0
.Lwhite565:   .long 0x0000ffff
.Lgreen565:   .long 0x000007e0

    .size _vf3_exception_entry,.-_vf3_exception_entry

/*
 * Direct diagnostic for the exception register-capture sequence.
 * Unlike the real vector entry above, this probe receives a known-good
 * stack top in r4. It captures privileged SH-4 state and then renders
 * once, so stack validity is no longer conflated with capture behavior.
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
