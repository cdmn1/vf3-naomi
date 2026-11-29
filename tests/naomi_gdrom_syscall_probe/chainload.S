    .section .vf3_resident_text,"ax"
    .align 2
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
    mov.l \color1555,r4
    bra 2f
    nop
1:
    mov.l \color565,r4
2:
    mov.l \offset,r6
    add r6,r1
    mov #32,r5
3:
    mov.w r4,@r1
    add #2,r1
    dt r5
    bf 3b
    .endm
    /* Preserve r0-r6 in fixed IP.BIN RAM scratch; do not rely on stack.
       The literal is local to each expansion to stay inside SH-4 PC range. */
    .macro VF3_SAFE_MARK offset, color1555, color565
    mov.l 9f,r10
    mov.l r0,@(0,r10)
    mov.l r1,@(4,r10)
    mov.l r2,@(8,r10)
    mov.l r3,@(12,r10)
    mov.l r4,@(16,r10)
    mov.l r5,@(20,r10)
    mov.l r6,@(24,r10)
    VF3_RAW_MARK \offset, \color1555, \color565
    mov.l @(0,r10),r0
    mov.l @(4,r10),r1
    mov.l @(8,r10),r2
    mov.l @(12,r10),r3
    mov.l @(16,r10),r4
    mov.l @(20,r10),r5
    mov.l @(24,r10),r6
    bra 8f
    nop
    .align 2
9:  .long 0xac00f000
8:
    .endm
    .macro VF3_STAGE value, diagptr=.Ldiag_stage
    mov.l \diagptr,r0
    mov #\value,r4
    jsr @r0
    nop
    .endm
    .global vf3_gd_chainload
    .type vf3_gd_chainload,@function

vf3_gd_chainload:
    VF3_STAGE 1, .Ldiag_stage
    mov.l .Lchainload_p2_addr,r0
    jmp @r0
    nop

.Lchainload_p2:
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
    mov r0,r3
    tst r3,r3
    bf .Lmark_565
    mov.l .Lred_1555,r4
    bra .Lmark_color_ready
    nop
.Lmark_565:
    mov.l .Lred_565,r4
.Lmark_color_ready:
    mov #128,r5
.Lmark_loop:
    mov.w r4,@r1
    add #2,r1
    dt r5
    bf .Lmark_loop

    /* The retail image replaces the running KOS application at 0x8C010000.
       Mask interrupts before the first destructive write so no timer/IRQ
       handler can return into code that the copy has already overwritten. */
    mov.l .Lstack,r15
    VF3_SAFE_MARK .Lstage_offset_stack, .Lwhite_1555, .Lwhite_565

    stc sr,r0
    mov.l .Linterrupt_mask,r1
    or r1,r0
    ldc r0,sr
    VF3_SAFE_MARK .Lstage_offset_sr, .Lyellow_1555, .Lyellow_565

    /* Probe the first source read, destination write and read-back alone. */
    mov.l .Lsource_p2,r0
    mov.l @r0,r3
    mov r3,r11
    VF3_SAFE_MARK .Lstage_offset_source, .Lgreen_1555, .Lgreen_565

    mov.l .Ldest_p2,r1
    mov r11,r3
    mov.l r3,@r1
    VF3_SAFE_MARK .Lstage_offset_write, .Lcyan_1555, .Lcyan_565

    mov.l @r1,r4
    cmp/eq r11,r4
    bt .Lcopy_probe_ok
    nop
    VF3_SAFE_MARK .Lstage_offset_fail, .Lred_1555, .Lred_565
.Lcopy_probe_halt:
    bra .Lcopy_probe_halt
    nop
.Lcopy_probe_ok:
    VF3_SAFE_MARK .Lstage_offset_readback, .Lmagenta_1555, .Lmagenta_565

    /* Use only assembly checkpoints after this point. The C screen renderer
       is deliberately excluded from the destructive handoff path. */

    /* Copy the exact retail executable through uncached P2 aliases. */
    mov.l .Lsource_p2,r0
    mov.l .Ldest_p2,r1
    mov.l .Lword_count,r2
    /* Four quarter-way checkpoints prove whether the uncached source-to-
       destination copy is progressing. r8 holds the next remaining-word
       threshold; r9 is the fixed quarter size. */
    mov.l .Lcopy_progress_first,r8
    mov.l .Lcopy_progress_quarter,r9
.Lcopy:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    cmp/eq r8,r2
    bf .Lcopy_no_checkpoint
    /* Checkpoint color is selected from the current remaining-word count. */
    mov.l .Lcopy_progress_first,r7
    cmp/eq r7,r8
    bf .Lcopy_progress_2
    VF3_SAFE_MARK .Lcopy_progress_offset1, .Lwhite_1555, .Lwhite_565
    bra .Lcopy_checkpoint_done
    nop
.Lcopy_progress_2:
    mov.l .Lcopy_progress_second,r7
    cmp/eq r7,r8
    bf .Lcopy_progress_3
    VF3_SAFE_MARK .Lcopy_progress_offset2, .Lyellow_1555, .Lyellow_565
    bra .Lcopy_checkpoint_done
    nop
.Lcopy_progress_3:
    mov.l .Lcopy_progress_third,r7
    cmp/eq r7,r8
    bf .Lcopy_progress_4
    VF3_SAFE_MARK .Lcopy_progress_offset3, .Lcyan_1555, .Lcyan_565
    bra .Lcopy_checkpoint_done
    nop
.Lcopy_progress_4:
    VF3_SAFE_MARK .Lcopy_progress_offset4, .Lmagenta_1555, .Lmagenta_565
.Lcopy_checkpoint_done:
    sub r9,r8
.Lcopy_no_checkpoint:
    tst r2,r2
    bf .Lcopy
    /* Copy the position-independent bootstrap checkpoints into unused IP.BIN
       padding. The first marks Bootstrap 2 entry; the second wraps its
       1ST_READ call so we can distinguish bootstrap failure from retail entry. */
    mov.l .Lshim_source_p2,r0
    mov.l .Lshim_dest_p2,r1
    mov.l .Lshim_word_count,r2
.Lshim_copy:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lshim_copy
    mov.l .Lretail_marker_pointer,r1
    mov.l .Lretail_marker_entry,r0
    mov.l r0,@r1
    VF3_RAW_MARK .Lmark_offset_yellow, .Lyellow_1555, .Lyellow_565
    /*
     * Do not call KOS or write diagnostics after the retail executable has
     * overwritten the low application area. Flush/invalidate the boot-area
     * and executable cache lines before entering the IP.BIN bootstrap.
     */
    /*
     * The IP.BIN replacement is installed at 0x8C008000 through its
     * uncached P2 alias. Invalidate both data and instruction cache lines
     * before entering Bootstrap 1 at 0x8C00B800.
     */
    mov.l .Lip_base,r4
    mov.l .Lip_bytes,r5
    add r4,r5
    mov.l .Lalign_mask,r0
    and r0,r4
    mov.l .Licache_array,r1
    mov.l .Licache_entry_mask,r2
    mov.l .Licache_valid_mask,r3
.Linvalidate_ip_cache:
    mov r4,r6
    ocbi @r6
    mov r4,r6
    add #32,r4
    mov r6,r7
    and r2,r6
    cmp/hi r4,r5
    or r1,r6
    and r3,r7
    bt/s .Linvalidate_ip_cache
    mov.l r7,@r6
    VF3_RAW_MARK .Lmark_offset_cyan, .Lcyan_1555, .Lcyan_565

    /* VF3_RAW_MARK uses r1-r3 for framebuffer address, mask and mode.
       Reload the cache-array address and masks before the second loop. */
    mov.l .Licache_array,r1
    mov.l .Licache_entry_mask,r2
    mov.l .Licache_valid_mask,r3

    /* Also invalidate the preloaded retail executable in case Bootstrap 2 uses it. */
    mov.l .Lentry,r4
    mov.l .Lexec_bytes,r5
    add r4,r5
    mov.l .Lalign_mask,r0
    and r0,r4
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
    VF3_RAW_MARK .Lmark_offset_magenta, .Lmagenta_1555, .Lmagenta_565

    /* Cache-array writes need the documented instruction-fetch delay. */
    nop
    nop
    nop
    nop
    nop
    nop
    nop

    /* Blue checkpoint immediately before entering the copied shim. */
    VF3_RAW_MARK .Lmark_offset_blue, .Lblue_1555, .Lblue_565

    /* Enter the copied shim through the uncached P2 alias. */
    mov.l .Lip_entry,r0
    jmp @r0
    nop


    .align 4
.Lstage_offset_stack: .long 256
.Lstage_offset_sr: .long 320
.Lstage_offset_source: .long 384
.Lstage_offset_write: .long 448
.Lstage_offset_readback: .long 512
.Lstage_offset_fail: .long 832
.Lcopy_progress_offset1: .long 576
.Lcopy_progress_offset2: .long 640
.Lcopy_progress_offset3: .long 704
.Lcopy_progress_offset4: .long 768
.Lcopy_progress_first:   .long 221184
.Lcopy_progress_second:  .long 147456
.Lcopy_progress_third:   .long 73728
.Lcopy_progress_quarter: .long 73728
.Lmark_offset_yellow: .long 128
.Lmark_offset_white:  .long 256
.Lmark_offset_green:  .long 384
.Lmark_offset_cyan:   .long 512
.Lmark_offset_magenta:.long 640
.Lmark_offset_blue:   .long 768
.Lyellow_1555: .long 0x00007fe0
.Lyellow_565:  .long 0x0000ffe0
.Lwhite_1555:  .long 0x00007fff
.Lwhite_565:   .long 0x0000ffff
.Lcyan_1555:   .long 0x000003ff
.Lcyan_565:    .long 0x000007ff
.Lmagenta_1555:.long 0x00007c1f
.Lmagenta_565: .long 0x0000f81f
.Lblue_1555:   .long 0x0000001f
.Lblue_565:    .long 0x0000001f
.Lgreen_1555:  .long 0x000003e0
.Lgreen_565:   .long 0x000007e0
.Ldiag_stage:        .long _vf3_diag_begin
.Lchainload_p2_addr: .long 0xad000000 + (.Lchainload_p2 - 0x8d000000)
.Lfbreg_addr:        .long 0xa05f8050
.Lfb_cfg_addr:       .long 0xa05f8044
.Lfb_mask:           .long 0x007fffff
.Lvram_base:         .long 0xa5000000
.Lred_1555:          .long 0x00007c00
.Lred_565:           .long 0x0000f800
.Lsource_p2:         .long 0xad100000
.Ldest_p2:           .long 0xac010000
.Lword_count:        .long 294912
.Lstack:             .long 0xac00fc00
.Lvbr:               .long 0x8c00f400
.Lgbr:               .long 0x00000000
.Lfpscr:             .long 0x00040001
.Lsr:                .long 0x400000f0
.Lentry:             .long 0x8c010000
.Lip_base:            .long 0x8c008000
.Lip_bytes:           .long 0x00008000
.Lshim_source_p2:     .long 0xad000000 + (vf3_bootstrap_shim_start - 0x8d000000)
.Lshim_dest_p2:       .long 0xac00e200
.Lshim_word_count:    .long (vf3_bootstrap_shim_end - vf3_bootstrap_shim_start) / 4
.Lretail_marker_pointer: .long 0xac00e0ac
.Lretail_marker_entry: .long 0x8c00e200 + (vf3_bootstrap_retail_marker - vf3_bootstrap_shim_start)
.Lip_entry:           .long 0xac00e200
.Lexec_bytes:        .long 1179648
.Lalign_mask:        .long 0xffffffe0
.Licache_array:      .long 0xf0000000
.Licache_entry_mask: .long 0x00001fe0
.Licache_valid_mask: .long 0xfffffc00
.Linterrupt_mask:    .long 0x100000f0

    .size vf3_gd_chainload,.-vf3_gd_chainload

    /*
     * Copied verbatim to 0x8C00E200 before the IP.BIN cache invalidation.
     * All literal pools are inside this blob, so PC-relative loads remain
     * valid after copying. These routines intentionally avoid calls and
     * leave PR/R15 untouched.
     */
    .align 4
    .global vf3_bootstrap_shim_start
    .global vf3_bootstrap_retail_marker
    .global vf3_bootstrap_shim_end
vf3_bootstrap_shim_start:
    /* White marker: Bootstrap 2 entry shim reached. */
    mov.l .Lboot1_fbreg,r0
    mov.l @r0,r1
    mov.l .Lboot1_mask,r2
    and r2,r1
    mov.l .Lboot1_vram,r2
    or r2,r1
    mov.l .Lboot1_cfg,r0
    mov.l @r0,r3
    shlr2 r3
    mov r3,r0
    and #3,r0
    tst r0,r0
    bf 1f
    mov.l .Lboot1_white1555,r4
    bra 2f
    nop
1:  mov.l .Lboot1_white565,r4
2:  mov.l .Lboot1_offset,r6
    add r6,r1
    mov #32,r5
3:  mov.w r4,@r1
    add #2,r1
    dt r5
    bf 3b
    mov.l .Lboot1_target,r0
    jmp @r0
    nop
    .align 4
.Lboot1_fbreg:    .long 0xa05f8050
.Lboot1_cfg:      .long 0xa05f8044
.Lboot1_mask:     .long 0x007fffff
.Lboot1_vram:     .long 0xa5000000
.Lboot1_white1555:.long 0x000003e0
.Lboot1_white565: .long 0x000007e0
.Lboot1_offset:   .long 896
.Lboot1_target:   .long 0x8c00e000

    .align 4
vf3_bootstrap_retail_marker:
    /* Green marker: Bootstrap 2 reached its retail 1ST_READ call.
       Preserve every register and PR across this diagnostic wrapper. */
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r7,@-r15
    mov.l .Lboot2_fbreg,r0
    mov.l @r0,r1
    mov.l .Lboot2_mask,r2
    and r2,r1
    mov.l .Lboot2_vram,r2
    or r2,r1
    mov.l .Lboot2_cfg,r0
    mov.l @r0,r3
    shlr2 r3
    mov r3,r0
    and #3,r0
    tst r0,r0
    bf 4f
    mov.l .Lboot2_green1555,r4
    bra 5f
    nop
4:  mov.l .Lboot2_green565,r4
5:  mov.l .Lboot2_offset,r6
    add r6,r1
    mov #32,r5
6:  mov.w r4,@r1
    add #2,r1
    dt r5
    bf 6b
    mov.l @r15+,r7
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    mov.l .Lboot2_target,r0
    jmp @r0
    nop
    .align 4
.Lboot2_fbreg:    .long 0xa05f8050
.Lboot2_cfg:      .long 0xa05f8044
.Lboot2_mask:     .long 0x007fffff
.Lboot2_vram:     .long 0xa5000000
.Lboot2_green1555:.long 0x000003e0
.Lboot2_green565: .long 0x000007e0
.Lboot2_offset:   .long 384
.Lboot2_target:   .long 0x8c010000
vf3_bootstrap_shim_end:
