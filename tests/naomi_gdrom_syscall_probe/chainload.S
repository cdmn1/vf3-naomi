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

    VF3_STAGE 2, .Ldiag_stage
    mov.l .Lstack,r15

    /* Copy the exact retail executable through uncached P2 aliases. */
    mov.l .Lsource_p2,r0
    mov.l .Ldest_p2,r1
    mov.l .Lword_count,r2
.Lcopy:
    mov.l @r0+,r3
    mov.l r3,@r1
    add #4,r1
    dt r2
    bf .Lcopy
    VF3_STAGE 5

    /*
     * v224 isolation: deliberately SKIP the CCR write. The standalone
     * exception-vector probe proved the handler itself works. This tests
     * whether the retail-bootstrap-style CCR update is what prevents
     * exception dispatch in the final handoff context.
     */
    nop
    nop
    VF3_STAGE 6
    VF3_STAGE 7

    /* Establish the same final Katana CPU context as v223. */
    mov.l .Lvbr,r0
    ldc r0,vbr
    mov.l .Lgbr,r0
    ldc r0,gbr
    mov.l .Lfpscr,r0
    lds r0,fpscr
    mov.l .Lsr,r0
    ldc r0,sr

    /* v225: raw framebuffer checkpoints after privileged-state changes.
       These do not call C or use the stack. Yellow = VBR/FPSCR set,
       cyan = SR write completed, magenta = GPR clear completed. */
    VF3_RAW_MARK .Lmark_offset_yellow, .Lyellow_1555, .Lyellow_565

    mov #0,r1
    mov r1,r2
    mov r1,r3
    mov r1,r4
    mov r1,r5
    mov r1,r6
    mov r1,r7
    mov r1,r8
    mov r1,r9
    mov r1,r10
    mov r1,r11
    mov r1,r12
    mov r1,r13
    mov r1,r14

    VF3_RAW_MARK .Lmark_offset_cyan, .Lcyan_1555, .Lcyan_565

    trapa #0x3f
    nop

    mov.l .Lentry,r0
    jsr @r0
    mov r0,r4
.Lreturned:
    bra .Lreturned
    nop

    .align 4
.Lmark_offset_yellow: .long 128
.Lmark_offset_cyan:   .long 224
.Lyellow_1555: .long 0x00007fe0
.Lyellow_565:  .long 0x0000ffe0
.Lcyan_1555:   .long 0x000003ff
.Lcyan_565:    .long 0x000007ff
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

    .size vf3_gd_chainload,.-vf3_gd_chainload
