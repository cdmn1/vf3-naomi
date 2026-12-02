    .section .text
    .align 2
    .global _vf3_exception_rte_trigger
    .type _vf3_exception_rte_trigger,@function

_vf3_exception_rte_trigger:
    /* Record the exact caller stack value that the exception must preserve. */
    mov r15,r0
    mov.l .Lrte_expected_sp_ptr,r1
    mov.l r0,@r1

    mov.l .Lrte_resume_marker_ptr,r1
    mov #0,r0
    mov.l r0,@r1

    trapa #0x3f
    .global _vf3_exception_rte_resume_pc
_vf3_exception_rte_resume_pc:
    nop

    /* Reaching this store proves RTE resumed the interrupted instruction stream. */
    mov.l .Lrte_resume_marker_ptr,r1
    mov.l .Lrte_resume_value,r0
    mov.l r0,@r1
    rts
    nop

    .align 4
.Lrte_expected_sp_ptr:   .long _vf3_rte_expected_sp
.Lrte_resume_marker_ptr: .long _vf3_rte_resume_marker
.Lrte_resume_value:      .long 0x52544532
    .size _vf3_exception_rte_trigger,.-_vf3_exception_rte_trigger
