#include <kos.h>
#include <stdint.h>
#include <arch/cache.h>
#include "gdrom_syscall.h"

KOS_INIT_FLAGS(INIT_DEFAULT);

extern uint32_t vf3_gd_diag_set_exception_stack(uint32_t stack_top);

static uint8_t exception_stack[4096] __attribute__((aligned(16)));

int main(void)
{
    uint32_t vbr = 0x8c00f400u;

    pvr_init_defaults();

    if (vf3_gd_install() == 0xffffffffu)
        for (;;) thd_sleep(1000);

    if (vf3_gd_diag_prepare((uint32_t)vid_mode->width,
                            (uint32_t)vid_mode->height,
                            (uint32_t)vid_mode->pm) != 1u)
        for (;;) thd_sleep(1000);

    /* Use the KOS BSS stack already validated by the alternate-stack tests. */
    if (vf3_gd_diag_set_exception_stack(
            (uint32_t)(uintptr_t)(exception_stack + sizeof(exception_stack))) != 1u)
        for (;;) thd_sleep(1000);

    /* The vector stub was written through the uncached P2 alias. */
    arch_icache_inval_range(0x8c00f500u, 12u);

    /*
     * Mask interrupts, install the resident VBR table, then deliberately
     * generate a TRAPA exception. The vector stub must enter the actual
     * resident exception handler; that handler renders the red background
     * and fixed white/green blocks, then remains resident.
     */
    __asm__ volatile(
        "stc sr, r0\n\t"
        "mov #15, r1\n\t"
        "shll2 r1\n\t"
        "shll2 r1\n\t"
        "or r1, r0\n\t"
        "ldc r0, sr\n\t"
        "ldc %0, vbr\n\t"
        "trapa #0x3f\n\t"
        "nop\n\t"
        :
        : "r"(vbr)
        : "r0", "r1", "memory");

    /* A successful exception handler never returns here. */
    for (;;) thd_sleep(1000);
    return 0;
}
