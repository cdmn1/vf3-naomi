    .section .text,"ax"
    .align 2
    .global _vf3_native_enter_retail
    .type _vf3_native_enter_retail,@function
_vf3_native_enter_retail:
    mov.l .Lretail_entry,r8
    mov.l .Lretail_sr,r0
    ldc r0,sr
    mov.l .Lretail_vbr,r0
    ldc r0,vbr
    mov.l .Lretail_fpscr,r0
    lds r0,fpscr
    mov.l .Lretail_sp,r15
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
    .align 2
.Lretail_entry: .long 0x8c010000
.Lretail_sr:    .long 0x600000f0
.Lretail_vbr:   .long 0x8c00f400
.Lretail_fpscr: .long 0x00040001
.Lretail_sp:    .long 0x8c00f000
    .size _vf3_native_enter_retail,.-_vf3_native_enter_retail
