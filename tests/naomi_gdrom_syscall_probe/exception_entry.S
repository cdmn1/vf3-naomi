    .section .vf3_resident_text,"ax"
    .align 2
    .global _vf3_exception_entry
    .type _vf3_exception_entry,@function

/*
 * v386: resident general-exception entry.
 * Stackless until the persistent resident exception stack is installed;
 * captures privileged SH-4 state before calling the resident C renderer.
 * This handler is terminal and does not resume the interrupted context.
 */
_vf3_exception_entry:
    /* Capture SGR before replacing R15; otherwise the display reports the
       monitor's private stack top instead of the interrupted stack pointer. */
    mov.l .Linfo,r1
    stc sgr,r0
    mov.l r0,@(8,r1)

    mov.l .Lstack_top_ptr,r0
    mov.l @r0,r15

    mov.l .Linfo,r1
    stc spc,r0
    mov.l r0,@r1
    stc ssr,r0
    mov.l r0,@(4,r1)
    mov.l .Lexpevt,r2
    mov.l @r2,r0
    mov.l r0,@(12,r1)
    mov.l .Ltea,r2
    mov.l @r2,r0
    mov.l r0,@(16,r1)
    stc sr,r0
    mov.l r0,@(20,r1)

    mov.l .Ldisplay,r0
    jsr @r0
    nop

.Lhalt:
    bra .Lhalt
    nop

    .align 4
.Lstack_top_ptr: .long _vf3_exception_stack_top
.Linfo:          .long _vf3_exception_info
.Lexpevt:        .long 0xff000024
.Ltea:           .long 0xff00000c
.Ldisplay:       .long _vf3_diag_exception_display
    .size _vf3_exception_entry,.-_vf3_exception_entry

/*
 * Direct diagnostic for the exception register-capture sequence.
 * This separate probe receives a known-good stack top in r4.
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
