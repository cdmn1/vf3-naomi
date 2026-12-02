    .section .text
    .align 2
    .global vf3_switch_to_native_stack
    .type vf3_switch_to_native_stack,@function
vf3_switch_to_native_stack:
    mov.l .Lnative_stack,r15
    mov.l .Lafter_stack,r0
    jmp @r0
    nop
    .align 2
.Lnative_stack:
    .long 0x8c00f400
.Lafter_stack:
    .long vf3_after_stack_switch
    .size vf3_switch_to_native_stack,.-vf3_switch_to_native_stack
