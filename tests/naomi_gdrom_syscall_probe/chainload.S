    .section .vf3_resident_text,"ax"
    .align 2

    /* B4 is the one BIOS vector whose selector arrives in r1. The reference
       bootstrap forwards it to r4; keep this tiny thunk independent of C. */
    .global vf3_bios_font_vector
    .global _vf3_bios_font_vector
    .type vf3_bios_font_vector,@function
vf3_bios_font_vector:
_vf3_bios_font_vector:
    tst r1,r1
    bt .Lfont_address
    mov #0,r0
    rts
    nop
.Lfont_address:
    mov.l .Lfont_rom_address,r0
    rts
    nop
    .align 4
.Lfont_rom_address: .long 0xa0100020
    .size vf3_bios_font_vector,.-vf3_bios_font_vector

    .macro VF3_RAW_MARK offset, color1555, color565, fbreg=.Lfbreg_addr, fbmask=.Lfb_mask, vram=.Lvram_base, fbcfg=.Lfb_cfg_addr
    mov.l \fbreg,r0
    mov.l @r0,r1
    mov.l \fbmask,r2
    and r2,r1
    mov.l \vram,r2
    or r2,r1
    mov.l \fbcfg,r0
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

    .macro VF3_STAGE value, diagptr=.Ldiag_stage
    mov.l \diagptr,r0
    mov #\value,r4
    jsr @r0
    nop
    .endm

    /* Save volatile state around an on-screen progress marker. */
    .macro VF3_TRACE_MARK offset, color1555, color565, fbreg, fbmask, vram, fbcfg
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    stc sr,r0
    mov.l r0,@-r15
    VF3_RAW_MARK \offset, \color1555, \color565, \fbreg, \fbmask, \vram, \fbcfg
    mov.l @r15+,r0
    ldc r0,sr
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    .endm

    /*
     * Patch only the retail stub's final jump, after its first-stage copy has
     * completed. Preserve r0 (the original 0xAC004000 destination) in r3,
     * load the resident trace hook from the otherwise-unused 0x28 padding
     * word, and jump to it. The source/end/destination literals at 0x1c/0x20/
     * 0x24 remain byte-for-byte unchanged, so the retail copy loop is intact.
     *
     * SH-4 little-endian instruction words:
     *   0x14: mov r0,r3
     *   0x16: mov.l @(4,PC),r0  ; literal at 0x28
     *   0x18: jmp @r0
     *   0x1a: nop
     */
    .global vf3_install_retail_stage1_trace
    .type vf3_install_retail_stage1_trace,@function
vf3_install_retail_stage1_trace:
    mov.l .Ltrace_patch_addr,r1
    mov.l .Ltrace_patch_wordpair1,r0
    mov.l r0,@r1
    add #4,r1
    mov.l .Ltrace_patch_wordpair2,r0
    mov.l r0,@r1
    mov.l .Ltrace_hook_literal_addr,r1
    mov.l .Lretail_stage1_hook_ptr,r0
    mov.l r0,@r1
    rts
    nop
    .align 4
.Ltrace_patch_addr: .long 0xac010014
.Ltrace_patch_wordpair1: .long 0xd0046303
.Ltrace_patch_wordpair2: .long 0x0009402b
    .align 4
.Ltrace_hook_literal_addr: .long 0xac010028
.Lretail_stage1_hook_ptr: .long .Lretail_stage1_hook
    .size vf3_install_retail_stage1_trace,.-vf3_install_retail_stage1_trace

    .global vf3_gd_chainload_legacy_p2
    .type vf3_gd_chainload_legacy_p2,@function
vf3_gd_chainload_legacy_p2:
    /* Record the handoff start while KOS and its normal stack still exist. */
    VF3_STAGE 1, .Ldiag_stage
    mov.l .Lchainload_p2_addr,r0
    jmp @r0
    nop

/* All following work runs from the uncached P2 alias of the resident image.
   No KOS calls, C calls, or low-RAM dependencies occur after this point. */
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

    /* Mark the point before changing stacks. This mark uses no stack. */
    VF3_RAW_MARK .Lstage_offset_stack, .Lwhite_1555, .Lwhite_565

    /* Match the successful Dreamcast-to-NAOMI bootstrap's entry stack. */
    mov.l .Lstartup_stack,r15
    VF3_RAW_MARK .Lstage_offset_stack_installed, .Lcyan_1555, .Lcyan_565

    /* No interrupt handler may return into the KOS image as it is replaced. */
    stc sr,r0
    mov.l .Linterrupt_mask,r1
    or r1,r0
    ldc r0,sr
    VF3_RAW_MARK .Lstage_offset_sr, .Lyellow_1555, .Lyellow_565

    /* Probe the first source read, destination write and read-back alone. */
    mov.l .Lsource_p2,r0
    mov.l @r0,r3
    mov r3,r11
    VF3_RAW_MARK .Lstage_offset_source, .Lgreen_1555, .Lgreen_565

    mov.l .Ldest_p2,r1
    mov r11,r3
    mov.l r3,@r1
    VF3_RAW_MARK .Lstage_offset_write, .Lcyan_1555, .Lcyan_565

    mov.l .Ldest_p2,r1
    mov.l @r1,r4
    cmp/eq r11,r4
    bt .Lcopy_probe_ok
    nop
    VF3_RAW_MARK .Lstage_offset_fail, .Lred_1555, .Lred_565
.Lcopy_probe_halt:
    bra .Lcopy_probe_halt
    nop
.Lcopy_probe_ok:
    VF3_RAW_MARK .Lstage_offset_readback, .Lmagenta_1555, .Lmagenta_565

    /* Copy the verified 1,179,648-byte retail 1ST_READ.BIN to its normal base. */
    mov.l .Lsource_p2,r0
    mov.l .Ldest_p2,r1
    mov.l .Lword_count,r2
.Lcopy:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lcopy
    VF3_RAW_MARK .Lmark_offset_white, .Lwhite_1555, .Lwhite_565
    VF3_RAW_MARK .Lmark_offset_yellow, .Lyellow_1555, .Lyellow_565

    /*
     * Hook the retail loader's two literal handoff targets. The first hook
     * runs after its 0x3F00-byte relocation copy; the second runs after its
     * CPU/VBR/FPSCR setup, immediately before the relocated startup routine.
     * Both trampolines restore the original literals and register state.
     */
    /* Replace the retail JMP @r0 with a trace trampoline. Keep its original
       destination literal at 0x24 intact; r3 carries that destination. */
    mov.l .Lretail_stage1_patch_addr,r1
    mov.l .Lretail_stage1_patch_wordpair1,r0
    mov.l r0,@r1
    add #4,r1
    mov.l .Lretail_stage1_patch_wordpair2,r0
    mov.l r0,@r1
    mov.l .Lretail_stage1_hook_literal_addr,r1
    mov.l .Lretail_stage1_hook_ptr_active,r0
    mov.l r0,@r1
    mov.l .Lretail_stage2_literal_addr_patch,r0
    mov.l .Lretail_stage2_hook_offset_patch,r1
    mov.l r1,@r0
    mov.l .Lretail_stage2_call2_literal_addr_patch,r0
    mov.l .Lretail_stage2_call2_hook_offset_patch,r1
    mov.l r1,@r0
    mov.l .Lretail_stage2_call3_literal_addr_patch,r0
    mov.l .Lretail_stage2_call3_hook_offset_patch,r1
    mov.l r1,@r0

    .align 4
.Lretail_stage1_patch_addr: .long 0xac010014
.Lretail_stage1_patch_wordpair1: .long 0xd0046303
.Lretail_stage1_patch_wordpair2: .long 0x0009402b
    .align 4
.Lretail_stage1_hook_literal_addr: .long 0xac010028
.Lretail_stage1_hook_ptr_active: .long .Lretail_stage1_hook
.Lretail_stage2_literal_addr_patch: .long 0xac0101f0
.Lretail_stage2_hook_offset_patch:
    .long (.Lretail_stage2_hook + 0x20000000 - 0xac004028)
.Lretail_stage2_call2_literal_addr_patch: .long 0xac010204
.Lretail_stage2_call2_hook_offset_patch:
    .long (.Lretail_stage2_call2_hook + 0x20000000 - 0xac004088)
.Lretail_stage2_call3_literal_addr_patch: .long 0xac010208
.Lretail_stage2_call3_hook_offset_patch:
    .long (.Lretail_stage2_call3_hook + 0x20000000 - 0xac004094)

    /* Preserve the Naomi-provided VBR/vector area at 0x8C00F400. A generic
       Dreamcast IP template is zero-filled at the SH-4 exception/IRQ vector
       slots, so copying it would destroy the vectors required by the retail
       program. Bootstrap 1/2 are bypassed and the IP area is not overwritten. */
    VF3_RAW_MARK .Lmark_offset_yellow, .Lyellow_1555, .Lyellow_565

    /* Invalidate the retail executable's data and instruction cache lines. */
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
    VF3_RAW_MARK .Lmark_offset_cyan, .Lcyan_1555, .Lcyan_565

    /* Cache-array writes need the documented instruction-fetch delay. */
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    VF3_RAW_MARK .Lmark_offset_magenta, .Lmagenta_1555, .Lmagenta_565

    /*
     * Do not enter Dreamcast IP.BIN Bootstrap 2. Both working reference ports
     * use a custom NAOMI bootstrap and enter 1ST_READ with:
     *   SR=0x600000F0, VBR=0x8C00F400, FPSCR=0x00040001, SP=0x8C00F000
     * and r0-r7 cleared. All BIOS service vectors have already been installed
     * by vf3_gd_install().
     */
    VF3_RAW_MARK .Lmark_offset_blue, .Lblue_1555, .Lblue_565

    mov.l .Lentry,r8
    mov.l .Lsr,r0
    ldc r0,sr
    mov.l .Lvbr,r0
    ldc r0,vbr
    mov.l .Lfpscr,r0
    lds r0,fpscr
    mov.l .Lstartup_stack,r15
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
.Lstage_offset_stack: .long 256
.Lstage_offset_stack_installed: .long 288
.Lstage_offset_sr: .long 320
.Lstage_offset_source: .long 384
.Lstage_offset_write: .long 448
.Lstage_offset_readback: .long 512
.Lstage_offset_fail: .long 1024
.Lmark_offset_yellow: .long 576
.Lmark_offset_white:  .long 640
.Lmark_offset_cyan:   .long 768
.Lmark_offset_magenta:.long 832
.Lmark_offset_blue:   .long 960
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
.Ldiag_install_addr: .long _vf3_diag_install_exception_monitor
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
.Lstartup_stack:     .long 0x8c00f000
.Lsr:                .long 0x600000f0
.Lvbr:               .long 0x8c00f400
.Lfpscr:             .long 0x00040001
.Lentry:             .long 0x8c010000
.Lexec_bytes:        .long 1179648
.Lalign_mask:        .long 0xffffffe0
.Licache_array:      .long 0xf0000000
.Licache_entry_mask: .long 0x00001fe0
.Licache_valid_mask: .long 0xfffffc00

.Linterrupt_mask:    .long 0x100000f0

    /* First-stage hook: entered by the retail 0x8C010000 copy stub. */
.Lretail_stage1_hook:
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r12,@-r15
    mov.l r13,@-r15
    stc sr,r0
    mov.l r0,@-r15
    VF3_RAW_MARK .Lretail_stage1_offset, .Lretail_stage1_yellow_1555, .Lretail_stage1_yellow_565, .Lretail_fbreg_addr, .Lretail_fb_mask, .Lretail_vram_base, .Lretail_fb_cfg_addr

    /*
     * v480: move the checkpoint to the first post-initialization milestone.
     *      * The previous first-stage checkpoint proved execution through 0xAC004026.
     * Trap after the first one-time startup routine returns. This checkpoint
     * is reached only after the initializer's bounded startup loops finish.
     * It is at runtime 0xAC004174 (retail file offset 0x274), after the initial
     * hardware setup calls and the routine at retail file offset 0x630.
     */
    sts.l pr,@-r15
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r7,@-r15
    mov.l r8,@-r15
    mov.l .Lretail_stage1_trapa_target_v480,r4
    mov.l .Lretail_stage1_restore_word_v482,r0
    mov.w r0,@r4
    VF3_RAW_MARK .Lretail_stage1_written_offset_v445, .Lretail_stage1_cyan_1555_v445, .Lretail_stage1_cyan_565_v445, .Lretail_fbreg_addr, .Lretail_fb_mask, .Lretail_vram_base, .Lretail_fb_cfg_addr
    mov #2,r5
    mov.l .Lretail_stage1_cache_sync_ptr_v444,r0
    jsr @r0
    nop
    VF3_RAW_MARK .Lretail_stage1_synced_offset_v445, .Lretail_stage1_magenta_1555_v445, .Lretail_stage1_magenta_565_v445, .Lretail_fbreg_addr, .Lretail_fb_mask, .Lretail_vram_base, .Lretail_fb_cfg_addr
    /* Keep the return marker before register restoration: the marker macro clobbers r3. */
    VF3_RAW_MARK .Lretail_stage1_return_offset_v445, .Lretail_stage1_white_1555_v445, .Lretail_stage1_white_565_v445, .Lretail_fbreg_addr, .Lretail_fb_mask, .Lretail_vram_base, .Lretail_fb_cfg_addr
    mov.l @r15+,r8
    mov.l @r15+,r7
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    lds.l @r15+,pr
    mov.l @r15+,r0
    ldc r0,sr
    mov.l @r15+,r13
    mov.l @r15+,r12
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0

    jmp @r3
    nop

    .align 4
.Lretail_stage1_offset: .long 0x0005dc20
.Lretail_stage1_written_offset_v445: .long 0x0005dc68
.Lretail_stage1_synced_offset_v445: .long 0x0005dcb0
.Lretail_stage1_return_offset_v445: .long 0x0005dcf8
.Lretail_stage1_cyan_1555_v445: .long 0x000003ff
.Lretail_stage1_cyan_565_v445: .long 0x000007ff
.Lretail_stage1_magenta_1555_v445: .long 0x00007c1f
.Lretail_stage1_magenta_565_v445: .long 0x0000f81f
.Lretail_stage1_white_1555_v445: .long 0x00007fff
.Lretail_stage1_white_565_v445: .long 0x0000ffff
.Lretail_stage1_yellow_1555: .long 0x7fe0
.Lretail_stage1_yellow_565:  .long 0xffe0
.Lretail_fbreg_addr: .long 0xa05f8050
.Lretail_fb_mask: .long 0x007fffff
.Lretail_vram_base: .long 0xa5000000
.Lretail_fb_cfg_addr: .long 0xa05f8044

    /* v444 cache synchronizer for the one-word second-instruction trap. */
.Lretail_stage1_cache_sync_v444:
    tst r5,r5
    mov.l .Lretail_stage1_cache_real_ptr_v444,r0
    bt .Lretail_stage1_cache_sync_exit_v444
    mov.l .Lretail_stage1_cache_p2_mask_v444,r1
    or r1,r0
    jmp @r0
    nop
.Lretail_stage1_cache_sync_real_v444:
    stc sr,r0
    mov.l r0,@-r15
    mov.l .Lretail_stage1_cache_ormask_v444,r1
    or r1,r0
    ldc r0,sr
    add r4,r5
    mov.l .Lretail_stage1_cache_align_mask_v444,r0
    and r0,r4
    mov.l .Lretail_stage1_cache_array_v444,r1
    mov.l .Lretail_stage1_cache_entry_mask_v444,r2
    mov.l .Lretail_stage1_cache_valid_mask_v444,r3
.Lretail_stage1_cache_loop_v444:
    mov r4,r6
    add #32,r4
    mov r6,r7
    and r2,r6
    cmp/hi r4,r5
    or r1,r6
    ocbwb @r7
    and r3,r7
    bt/s .Lretail_stage1_cache_loop_v444
    mov.l r7,@r6
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    mov.l @r15+,r0
    ldc r0,sr
.Lretail_stage1_cache_sync_exit_v444:
    rts
    nop

    .align 4
.Lretail_stage1_restore_word_v482: .long 0x0000d230
.Lretail_stage1_trapa_target_v480: .long 0xac004174
.Lretail_stage1_cache_real_ptr_v444: .long .Lretail_stage1_cache_sync_real_v444
.Lretail_stage1_cache_sync_ptr_v444: .long .Lretail_stage1_cache_sync_v444
.Lretail_stage1_cache_p2_mask_v444: .long 0xa0000000
.Lretail_stage1_cache_ormask_v444: .long 0x100000f0
.Lretail_stage1_cache_align_mask_v444: .long 0xffffffe0
.Lretail_stage1_cache_array_v444: .long 0xf0000000
.Lretail_stage1_cache_entry_mask_v444: .long 0x00001fe0
.Lretail_stage1_cache_valid_mask_v444: .long 0xfffffc00

    /* Second-stage hook: reached after the retail stub's CPU setup. */
.Lretail_stage2_hook:
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r12,@-r15
    mov.l r13,@-r15
    stc sr,r0
    mov.l r0,@-r15
    VF3_RAW_MARK .Lretail_stage2_offset, .Lretail_stage2_orange_1555, .Lretail_stage2_orange_565, .Lstage2_fbreg_addr, .Lstage2_fb_mask, .Lstage2_vram_base, .Lstage2_fb_cfg_addr
    /* Install a temporary exception marker after the retail stub has set VBR. */
    sts.l pr,@-r15
    mov.l r7,@-r15
    mov.l .Ldiag_install_addr_stage2,r0
    jsr @r0
    nop
    mov.l @r15+,r7
    lds.l @r15+,pr
    mov.l @r15,r0
    ldc r0,sr
    mov.l @r15+,r0
    mov.l @r15+,r13
    mov.l @r15+,r12
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    /* Restore both copies of the patched 0x48 relative-entry literal. */
    mov.l .Lretail_stage2_original_offset,r1
    mov.l .Lretail_stage2_source_literal_addr,r2
    mov.l r1,@r2
    mov.l .Lretail_stage2_dest_literal_addr,r2
    mov.l r1,@r2
    /* Recreate the register state produced by the original retail jump. */
    mov.l .Lretail_stage2_mova_pc,r0
    mov.l .Lretail_stage2_entry,r1
    mov.l .Lretail_stage2_original_offset,r2
    mov.l .Lretail_stage2_a0000000,r3
    jmp @r1
    nop

    .align 4
.Lretail_stage2_offset: .long 0x0005dc68
.Lretail_stage2_orange_1555: .long 0x7e00
.Lretail_stage2_orange_565:  .long 0xfc00
.Lstage2_fbreg_addr: .long 0xa05f8050
.Lstage2_fb_mask: .long 0x007fffff
.Lstage2_vram_base: .long 0xa5000000
.Lstage2_fb_cfg_addr: .long 0xa05f8044
.Lretail_stage2_source_literal_addr: .long 0xac0101f0
.Lretail_stage2_dest_literal_addr: .long 0xac0040f0
.Lretail_stage2_original_offset: .long 0x48
.Lretail_stage2_entry: .long 0xac004070
.Lretail_stage2_mova_pc: .long 0xac004028
.Lretail_stage2_a0000000: .long 0xa0000000

    .align 4
.Ldiag_install_addr_stage2: .long _vf3_diag_install_exception_monitor

    /*
     * The retail second-stage initializer installs its own exception vectors
     * in two routines. Wrap both calls so the monitor is reinstalled after
     * each routine has finished modifying VBR+0x100 / VBR+0x400.
     */
.Lretail_stage2_call2_hook:
    sts.l pr,@-r15
    VF3_TRACE_MARK .Ltrace2_call2_before, .Ltrace2_cyan_1555, .Ltrace2_cyan_565, .Ltrace2_fbreg_addr, .Ltrace2_fb_mask, .Ltrace2_vram_base, .Ltrace2_fb_cfg_addr
    mov.l .Lretail_stage2_call2_original,r2
    jsr @r2
    nop
    VF3_TRACE_MARK .Ltrace2_call2_after, .Ltrace2_magenta_1555, .Ltrace2_magenta_565, .Ltrace2_fbreg_addr, .Ltrace2_fb_mask, .Ltrace2_vram_base, .Ltrace2_fb_cfg_addr
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r7,@-r15
    stc sr,r0
    mov.l r0,@-r15
    mov.l .Ldiag_install_addr_call2,r0
    jsr @r0
    nop
    VF3_TRACE_MARK .Ltrace2_call2_monitor, .Ltrace2_white_1555, .Ltrace2_white_565, .Ltrace2_fbreg_addr, .Ltrace2_fb_mask, .Ltrace2_vram_base, .Ltrace2_fb_cfg_addr
    mov.l .Lretail_stage2_call2_source_literal_addr,r1
    mov.l .Lretail_stage2_call2_original_offset,r2
    mov.l r2,@r1
    mov.l .Lretail_stage2_call2_dest_literal_addr,r1
    mov.l r2,@r1
    mov.l @r15+,r0
    ldc r0,sr
    mov.l @r15+,r7
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    lds.l @r15+,pr
    rts
    nop

    .align 4
.Ldiag_install_addr_call2: .long _vf3_diag_install_exception_monitor
    .align 4
.Ltrace2_call2_before: .long 0x0005dd40
.Ltrace2_call2_after: .long 0x0005dd80
.Ltrace2_call2_monitor: .long 0x0005ddc0
.Ltrace2_cyan_1555: .long 0x000003ff
.Ltrace2_cyan_565: .long 0x000007ff
.Ltrace2_magenta_1555: .long 0x00007c1f
.Ltrace2_magenta_565: .long 0x0000f81f
.Ltrace2_white_1555: .long 0x00007fff
.Ltrace2_white_565: .long 0x0000ffff
.Ltrace2_orange_1555: .long 0x00007e00
.Ltrace2_orange_565: .long 0x0000fc00
.Ltrace2_green_1555: .long 0x000003e0
.Ltrace2_green_565: .long 0x000007e0
.Ltrace2_yellow_1555: .long 0x00007fe0
.Ltrace2_yellow_565: .long 0x0000ffe0
.Ltrace2_fbreg_addr: .long 0xa05f8050
.Ltrace2_fb_mask: .long 0x007fffff
.Ltrace2_vram_base: .long 0xa5000000
.Ltrace2_fb_cfg_addr: .long 0xa05f8044


.Lretail_stage2_call3_hook:
    sts.l pr,@-r15
    VF3_TRACE_MARK .Ltrace3_call3_before, .Ltrace3_orange_1555, .Ltrace3_orange_565, .Ltrace3_fbreg_addr, .Ltrace3_fb_mask, .Ltrace3_vram_base, .Ltrace3_fb_cfg_addr
    mov.l .Lretail_stage2_call3_original,r2
    jsr @r2
    nop
    VF3_TRACE_MARK .Ltrace3_call3_after, .Ltrace3_green_1555, .Ltrace3_green_565, .Ltrace3_fbreg_addr, .Ltrace3_fb_mask, .Ltrace3_vram_base, .Ltrace3_fb_cfg_addr
    mov.l r0,@-r15
    mov.l r1,@-r15
    mov.l r2,@-r15
    mov.l r3,@-r15
    mov.l r4,@-r15
    mov.l r5,@-r15
    mov.l r6,@-r15
    mov.l r7,@-r15
    stc sr,r0
    mov.l r0,@-r15
    mov.l .Ldiag_install_addr_call3,r0
    jsr @r0
    nop
    VF3_TRACE_MARK .Ltrace3_call3_monitor, .Ltrace3_yellow_1555, .Ltrace3_yellow_565, .Ltrace3_fbreg_addr, .Ltrace3_fb_mask, .Ltrace3_vram_base, .Ltrace3_fb_cfg_addr
    mov.l .Lretail_stage2_call3_source_literal_addr,r1
    mov.l .Lretail_stage2_call3_original_offset,r2
    mov.l r2,@r1
    mov.l .Lretail_stage2_call3_dest_literal_addr,r1
    mov.l r2,@r1
    mov.l @r15+,r0
    ldc r0,sr
    mov.l @r15+,r7
    mov.l @r15+,r6
    mov.l @r15+,r5
    mov.l @r15+,r4
    mov.l @r15+,r3
    mov.l @r15+,r2
    mov.l @r15+,r1
    mov.l @r15+,r0
    lds.l @r15+,pr
    rts
    nop

    .align 4
.Ldiag_install_addr_call3: .long _vf3_diag_install_exception_monitor
    .align 4
.Ltrace3_call3_before: .long 0x0005dd40
.Ltrace3_call3_after: .long 0x0005dd80
.Ltrace3_call3_monitor: .long 0x0005ddc0
.Ltrace3_cyan_1555: .long 0x000003ff
.Ltrace3_cyan_565: .long 0x000007ff
.Ltrace3_magenta_1555: .long 0x00007c1f
.Ltrace3_magenta_565: .long 0x0000f81f
.Ltrace3_white_1555: .long 0x00007fff
.Ltrace3_white_565: .long 0x0000ffff
.Ltrace3_orange_1555: .long 0x00007e00
.Ltrace3_orange_565: .long 0x0000fc00
.Ltrace3_green_1555: .long 0x000003e0
.Ltrace3_green_565: .long 0x000007e0
.Ltrace3_yellow_1555: .long 0x00007fe0
.Ltrace3_yellow_565: .long 0x0000ffe0
.Ltrace3_fbreg_addr: .long 0xa05f8050
.Ltrace3_fb_mask: .long 0x007fffff
.Ltrace3_vram_base: .long 0xa5000000
.Ltrace3_fb_cfg_addr: .long 0xa05f8044


    .align 4
    .align 4
.Lretail_stage2_call2_original: .long 0xac004998
.Lretail_stage2_call2_source_literal_addr: .long 0xac010204
.Lretail_stage2_call2_dest_literal_addr: .long 0xac004104
.Lretail_stage2_call2_original_offset: .long 0x00000910
.Lretail_stage2_call3_original: .long 0xac004b18
.Lretail_stage2_call3_source_literal_addr: .long 0xac010208
.Lretail_stage2_call3_dest_literal_addr: .long 0xac004108
.Lretail_stage2_call3_original_offset: .long 0x00000a84

    .align 4
    .size vf3_gd_chainload_legacy_p2,.-vf3_gd_chainload_legacy_p2
