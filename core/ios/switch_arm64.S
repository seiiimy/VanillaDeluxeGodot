// AAPCS64 switch at an ordinary function-call boundary. Keep x18 reserved
// for the platform. SP stays 16-byte aligned and x29 forms a frame record.
.text
.p2align 2
#ifdef __APPLE__
.globl _vd_switch_stack
_vd_switch_stack:
#else
.globl vd_switch_stack
.hidden vd_switch_stack
.type vd_switch_stack, %function
vd_switch_stack:
#endif
    sub sp, sp, #176
    stp x19, x20, [sp, #0]
    stp x21, x22, [sp, #16]
    stp x23, x24, [sp, #32]
    stp x25, x26, [sp, #48]
    stp x27, x28, [sp, #64]
    stp x29, x30, [sp, #80]
    stp d8,  d9,  [sp, #96]
    stp d10, d11, [sp, #112]
    stp d12, d13, [sp, #128]
    stp d14, d15, [sp, #144]
    mrs x9, fpcr
    mrs x10, fpsr
    stp x9, x10, [sp, #160]
    mov x9, sp
    str x9, [x0]
    mov sp, x1
    ldp x9, x10, [sp, #160]
    msr fpcr, x9
    msr fpsr, x10
    ldp d14, d15, [sp, #144]
    ldp d12, d13, [sp, #128]
    ldp d10, d11, [sp, #112]
    ldp d8,  d9,  [sp, #96]
    ldp x29, x30, [sp, #80]
    ldp x27, x28, [sp, #64]
    ldp x25, x26, [sp, #48]
    ldp x23, x24, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp, #0]
    add sp, sp, #176
    ret
#ifndef __APPLE__
.size vd_switch_stack, .-vd_switch_stack
.section .note.GNU-stack, "", %progbits
#endif
