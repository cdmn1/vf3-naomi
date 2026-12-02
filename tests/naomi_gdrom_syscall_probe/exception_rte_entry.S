    .section .vf3_resident_text,"ax"
    .align 2
    .global _vf3_exception_rte_entry
    .type _vf3_exception_rte_entry,@function

/*
 * Actual VBR-dispatched TRAPA handler used only by the RTE probe.
 *
 * The exception switches to the banked r0-r7 set. Keep all scratch use in
 * that bank, switch R15 to the persistent resident stack, capture the
 * architected exception state, then explicitly restore R15 from SGR.
 * SH-4 RTE restores SPC and SSR, but does NOT restore R15 from SGR.
 */
_vf3_exception_rte_entry:
    mov.l .Lrte_stack_top_ptr,r0
    mov.l @r0,r15

    mov.l .Lrte_hit_ptr,r1
    mov.l @r1,r2
    add #1,r2
    mov.l r2,@r1

    mov.l .Lrte_spc_ptr,r1
    stc spc,r0
    mov.l r0,@r1

    mov.l .Lrte_ssr_ptr,r1
    stc ssr,r0
    mov.l r0,@r1

    mov.l .Lrte_sgr_ptr,r1
    stc sgr,r0
    mov.l r0,@r1

    mov.l .Lrte_expevt_ptr,r1
    mov.l .Lrte_expevt_reg,r2
    mov.l @r2,r0
    mov.l r0,@r1

    mov.l .Lrte_marker_ptr,r1
    mov.l .Lrte_marker_value,r0
    mov.l r0,@r1

    /* Restore interrupted R15 explicitly; RTE itself does not do this. */
    stc sgr,r15
    rte
    nop

    .align 4
.Lrte_stack_top_ptr: .long _vf3_exception_stack_top
.Lrte_hit_ptr:       .long _vf3_rte_handler_hits
.Lrte_spc_ptr:       .long _vf3_rte_saved_spc
.Lrte_ssr_ptr:       .long _vf3_rte_saved_ssr
.Lrte_sgr_ptr:       .long _vf3_rte_saved_sgr
.Lrte_expevt_ptr:    .long _vf3_rte_saved_expevt
.Lrte_expevt_reg:    .long 0xff000024
.Lrte_marker_ptr:    .long _vf3_rte_handler_marker
.Lrte_marker_value:  .long 0x52544531
    .size _vf3_exception_rte_entry,.-_vf3_exception_rte_entry
