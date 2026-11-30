    .section .vf3_resident_text,"ax"
    .align 2

    /*
     * Reference-aligned retail handoff.
     * Runs from resident P1 RAM, masks interrupts before replacing the
     * stack, and enters the original retail 1ST_READ.BIN without patching it.
     */

    /* Load a 32-bit constant using a nearby, branch-skipped literal. */
    .macro VF3_LOAD32 reg, value
    mov.l 9f,\\reg
    bra 8f
    nop
    .align 4
9:  .long \\value
8:
    .endm

    /* r12 = framebuffer base, r13 = 0 for 1555 or nonzero for 565. */
    .macro VF3_RAW_MARK offset, color1555, color565
    VF3_LOAD32 r6,\\offset
    mov r12,r1
    add r6,r1
    tst r13,r13
    bf 1f
    VF3_LOAD32 r4,\\color1555
    bra 2f
    nop
1:
    VF3_LOAD32 r4,\\color565
2:
    mov #32,r5
3:
    mov.w r4,@r1
    add #2,r1
    dt r5
    bf 3b
    .endm

    .global vf3_gd_chainload
    .type vf3_gd_chainload,@function
vf3_gd_chainload:
    /* Record entry while the KOS stack is still valid. */
    VF3_LOAD32 r0,_vf3_diag_begin
    mov #1,r4
    jsr @r0
    nop

    /* Cache the framebuffer address and pixel mode once for all markers. */
    VF3_LOAD32 r0,0xa05f8050
    mov.l @r0,r12
    VF3_LOAD32 r2,0x007fffff
    and r2,r12
    VF3_LOAD32 r2,0xa5000000
    or r2,r12
    VF3_LOAD32 r0,0xa05f8044
    mov.l @r0,r13
    shlr2 r13
    mov r13,r0
    and #3,r0
    mov r0,r13

    /* First visible checkpoint: resident handoff code is executing. */
    mov r12,r1
    tst r13,r13
    bf .Lred_565
    VF3_LOAD32 r4,0x00007c00
    bra .Lred_color_ready
    nop
.Lred_565:
    VF3_LOAD32 r4,0x0000f800
.Lred_color_ready:
    mov #128,r5
.Lred_loop:
    mov.w r4,@r1
    add #2,r1
    dt r5
    bf .Lred_loop

    /*
     * Match the reference bootstrap ordering: mask interrupts first, then
     * change stacks. The old path changed SP before masking interrupts.
     */
    VF3_LOAD32 r0,0x400000f0
    ldc r0,sr
    VF3_RAW_MARK 320,0x00007fe0,0x0000ffe0
    VF3_RAW_MARK 256,0x00007fff,0x0000ffff
    VF3_LOAD32 r15,0x8c00f400
    VF3_RAW_MARK 288,0x000003ff,0x000007ff

    /* Verify the first staged source word and destination write. */
    VF3_LOAD32 r0,0xad100000
    mov.l @r0,r3
    mov r3,r11
    VF3_RAW_MARK 384,0x000003e0,0x000007e0

    VF3_LOAD32 r1,0xac010000
    mov r11,r3
    mov.l r3,@r1
    VF3_RAW_MARK 448,0x000003ff,0x000007ff

    VF3_LOAD32 r1,0xac010000
    mov.l @r1,r4
    cmp/eq r11,r4
    bt .Lcopy_probe_ok
    nop
.Lcopy_probe_halt:
    bra .Lcopy_probe_halt
    nop
.Lcopy_probe_ok:
    VF3_RAW_MARK 512,0x00007c1f,0x0000f81f

    /*
     * Copy the already DMA- and SHA-verified retail executable to its normal
     * load address. Both source and destination use uncached P2 aliases.
     */
    VF3_LOAD32 r0,0xad100000
    VF3_LOAD32 r1,0xac010000
    VF3_LOAD32 r2,294912
.Lcopy_retail:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lcopy_retail

    VF3_RAW_MARK 640,0x00007fff,0x0000ffff
    /* Do not copy generic IP.BIN over the existing NAOMI VBR/vector area. */
    VF3_RAW_MARK 576,0x00007fe0,0x0000ffe0

    /* Invalidate the copied retail executable's D-cache and I-cache lines. */
    VF3_LOAD32 r4,0x8c010000
    VF3_LOAD32 r5,1179648
    add r4,r5
    VF3_LOAD32 r0,0xffffffe0
    and r0,r4
    VF3_LOAD32 r1,0xf0000000
    VF3_LOAD32 r2,0x00001fe0
    VF3_LOAD32 r3,0xfffffc00
.Linvalidate_exec_cache:
    mov r4,r6
    ocbi @r6
    mov r4,r6
    add #32,r4
    mov r6,r7
    and r2,r6
    cmp/hi r4,r5
    or r1,r6
    and r3,r7
    bt/s .Linvalidate_exec_cache
    mov.l r7,@r6
    VF3_RAW_MARK 768,0x000003ff,0x000007ff

    /* Required delay after SH-4 instruction-cache array updates. */
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    VF3_RAW_MARK 832,0x00007c1f,0x0000f81f
    VF3_RAW_MARK 960,0x0000001f,0x0000001f

    /*
     * Common final CPU state observed in both successful reference ports.
     * The retail first-stage startup remains byte-for-byte original.
     */
    VF3_LOAD32 r8,0x8c010000
    VF3_LOAD32 r0,0x600000f0
    ldc r0,sr
    VF3_LOAD32 r0,0x8c00f400
    ldc r0,vbr
    VF3_LOAD32 r0,0x00040001
    lds r0,fpscr
    VF3_LOAD32 r15,0x8c00f000
    mov #0,r0
    mov #0,r1
    mov #0,r2
    mov #0,r3
    mov #0,r4
    mov #0,r5
    mov #0,r6
    mov #0,r7
    jmp @r8
    nop

    .size vf3_gd_chainload,.-vf3_gd_chainload
