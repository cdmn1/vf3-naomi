    .section .vf3_resident_text,"ax"
    .align 2
    .global _vf3_exception_entry
    .type _vf3_exception_entry,@function

/*
 * v220: emergency minimal general-exception handler.
 *
 * The previous handler entered C after switching stacks. The screen became
 * red, then Flycast eventually reported a fatal SH-4 exception. This version
 * deliberately makes no stack access and makes no C calls. It uses only
 * SH-4 registers, fixed MMIO reads, and direct 16-bit framebuffer stores.
 *
 * Visible result: white 48x24 block at the upper-left, green 48x24 block
 * immediately below it. The pre-existing red screen remains as background.
 * If the exception handler itself faults, neither block should complete.
 */
_vf3_exception_entry:
    /* Obtain the current framebuffer address. */
    mov.l .Lfbreg,r0
    mov.l @r0,r1
    mov.l .Lfbmask,r2
    and r2,r1
    mov.l .Lvram,r2
    or r2,r1

    /* Determine 16-bit pixel format and framebuffer row width. */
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
    shll r5                  /* pixels per row */

    /* Pixel values: white and green for 1555 or 565. */
    mov.l .Lwhite1555,r10
    mov.l .Lgreen1555,r12
    tst r4,r4
    bt .Lcolors_ready
    mov.l .Lwhite565,r10
    mov.l .Lgreen565,r12
.Lcolors_ready:
    /* r6 = row stride in bytes, adjusted for 48 stores per row. */
    mov r5,r6
    shll r6
    add #-96,r6

    /* Draw 24 rows of white, 48 pixels per row. */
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

    /* Draw 24 rows of green immediately below the white block. */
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
