    .section .vf3_resident_text,"ax"
    .align 2

    /*
     * Reference-aligned retail handoff.
     *
     * Unlike the legacy path, this code stays in the resident P1 mapping
     * (0x8Dxxxxxx), masks interrupts BEFORE replacing the KOS stack, and
     * leaves the retail 1ST_READ.BIN bytes completely untouched.
     *
     * The successful Ikaruga/Daytona bootstraps execute their custom startup
     * from cached P1 RAM, install BIOS services, then enter 1ST_READ with
     * SR=0x600000F0, VBR=0x8C00F400, FPSCR=0x00040001 and SP=0x8C00F000.
     */

    .macro VF3_RAW_MARK offset, color1555, color565
    mov.l .Lfbreg_addr,r0
    mov.l @r0,r1
    mov.l .Lfb_mask,r2
    and r2,r1
    mov.l .Lvram_base,r2
    or r2,r1
    mov.l .Lfb_cfg_addr,r0
    mov.l @r0,r3
    shlr2 r3
    mov r3,r0
    and #3,r0
    tst r0,r0
    bf 1f
    mov.l \\color1555,r4
    bra 2f
    nop
1:
    mov.l \\color565,r4
2:
    mov.l \\offset,r6
    add r6,r1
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
    mov.l .Ldiag_stage,r0
    mov #1,r4
    jsr @r0
    nop

    /* First visible checkpoint: resident handoff code is executing. */
    mov.l .Lfbreg_addr,r0
    mov.l @r0,r1
    mov.l .Lfb_mask,r2
    and r2,r1
    mov.l .Lvram_base,r2
    or r2,r1
    mov.l .Lfb_cfg_addr,r0
    mov.l @r0,r3
    shlr2 r3
    mov r3,r0
    and #3,r0
    tst r0,r0
    bf .Lred_565
    mov.l .Lred_1555,r4
    bra .Lred_color_ready
    nop
.Lred_565:
    mov.l .Lred_565_value,r4
.Lred_color_ready:
    mov #128,r5
.Lred_loop:
    mov.w r4,@r1
    add #2,r1
    dt r5
    bf .Lred_loop

    /*
     * Match the reference bootstrap ordering: mask interrupts first, then
     * change stacks. This closes the old window in which a KOS interrupt
     * could run on the replacement stack.
     */
    mov.l .Lbootstrap_sr,r0
    ldc r0,sr
    VF3_RAW_MARK .Loffset_sr, .Lyellow_1555, .Lyellow_565
    VF3_RAW_MARK .Loffset_stack, .Lwhite_1555, .Lwhite_565

    /* Temporary bootstrap stack used by the reference startup path. */
    mov.l .Lbootstrap_stack,r15
    VF3_RAW_MARK .Loffset_stack_installed, .Lcyan_1555, .Lcyan_565

    /* Verify the first staged source word and destination write. */
    mov.l .Lsource_p2,r0
    mov.l @r0,r3
    mov r3,r11
    VF3_RAW_MARK .Loffset_source, .Lgreen_1555, .Lgreen_565

    mov.l .Ldest_p2,r1
    mov r11,r3
    mov.l r3,@r1
    VF3_RAW_MARK .Loffset_write, .Lcyan_1555, .Lcyan_565

    mov.l .Ldest_p2,r1
    mov.l @r1,r4
    cmp/eq r11,r4
    bt .Lcopy_probe_ok
    nop
    VF3_RAW_MARK .Loffset_fail, .Lred_1555, .Lred_565
.Lcopy_probe_halt:
    bra .Lcopy_probe_halt
    nop
.Lcopy_probe_ok:
    VF3_RAW_MARK .Loffset_readback, .Lmagenta_1555, .Lmagenta_565

    /*
     * Copy the already DMA- and SHA-verified retail executable to its normal
     * Dreamcast load address. Both source and destination use uncached P2
     * aliases; no KOS routine or retail-code patch is involved.
     */
    mov.l .Lsource_p2,r0
    mov.l .Ldest_p2,r1
    mov.l .Lword_count,r2
.Lcopy_retail:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lcopy_retail

    VF3_RAW_MARK .Loffset_copy_done, .Lwhite_1555, .Lwhite_565
    /* Keep the NAOMI-provided VBR/vector area intact; do not copy IP.BIN. */
    VF3_RAW_MARK .Loffset_vectors_preserved, .Lyellow_1555, .Lyellow_565

    /* Invalidate the copied retail executable's D-cache and I-cache lines. */
    mov.l .Lentry,r4
    mov.l .Lexec_bytes,r5
    add r4,r5
    mov.l .Lalign_mask,r0
    and r0,r4
    mov.l .Licache_array,r1
    mov.l .Licache_entry_mask,r2
    mov.l .Licache_valid_mask,r3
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
    VF3_RAW_MARK .Loffset_icache_done, .Lcyan_1555, .Lcyan_565

    /* Required delay after SH-4 instruction-cache array updates. */
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    VF3_RAW_MARK .Loffset_cache_delay_done, .Lmagenta_1555, .Lmagenta_565
    VF3_RAW_MARK .Loffset_before_entry, .Lblue_1555, .Lblue_565

    /*
     * Common final CPU state observed in both successful reference ports.
     * The retail first-stage startup remains byte-for-byte original.
     */
    mov.l .Lentry,r8
    mov.l .Lfinal_sr,r0
    ldc r0,sr
    mov.l .Lvbr,r0
    ldc r0,vbr
    mov.l .Lfpscr,r0
    lds r0,fpscr
    mov.l .Lgame_stack,r15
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

    .align 4
.Ldiag_stage:              .long _vf3_diag_begin
.Lfbreg_addr:              .long 0xa05f8050
.Lfb_cfg_addr:             .long 0xa05f8044
.Lfb_mask:                 .long 0x007fffff
.Lvram_base:               .long 0xa5000000
.Lred_1555:                .long 0x00007c00
.Lred_565_value:           .long 0x0000f800
.Lsource_p2:               .long 0xad100000
.Ldest_p2:                 .long 0xac010000
.Lword_count:              .long 294912
.Lbootstrap_sr:             .long 0x400000f0
.Lbootstrap_stack:          .long 0x8c00f400
.Lfinal_sr:                 .long 0x600000f0
.Lvbr:                      .long 0x8c00f400
.Lfpscr:                    .long 0x00040001
.Lgame_stack:               .long 0x8c00f000
.Lentry:                    .long 0x8c010000
.Lexec_bytes:               .long 1179648
.Lalign_mask:               .long 0xffffffe0
.Licache_array:             .long 0xf0000000
.Licache_entry_mask:        .long 0x00001fe0
.Licache_valid_mask:        .long 0xfffffc00
.Loffset_stack:             .long 256
.Loffset_stack_installed:   .long 288
.Loffset_sr:                .long 320
.Loffset_source:            .long 384
.Loffset_write:             .long 448
.Loffset_readback:          .long 512
.Loffset_fail:              .long 1024
.Loffset_copy_done:         .long 640
.Loffset_vectors_preserved: .long 576
.Loffset_icache_done:       .long 768
.Loffset_cache_delay_done:  .long 832
.Loffset_before_entry:      .long 960
.Lyellow_1555:              .long 0x00007fe0
.Lyellow_565:               .long 0x0000ffe0
.Lwhite_1555:               .long 0x00007fff
.Lwhite_565:                .long 0x0000ffff
.Lcyan_1555:                .long 0x000003ff
.Lcyan_565:                 .long 0x000007ff
.Lmagenta_1555:             .long 0x00007c1f
.Lmagenta_565:              .long 0x0000f81f
.Lblue_1555:                .long 0x0000001f
.Lblue_565:                 .long 0x0000001f
.Lgreen_1555:               .long 0x000003e0
.Lgreen_565:                .long 0x000007e0

    .size vf3_gd_chainload,.-vf3_gd_chainload
