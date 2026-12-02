#include <kos.h>
#include <stdint.h>

KOS_INIT_FLAGS(INIT_DEFAULT);

extern uint32_t vf3_gd_install(void);
extern uint32_t vf3_gd_diag_prepare_rte(void);
extern void vf3_exception_rte_trigger(void);
extern char vf3_exception_rte_resume_pc;

volatile uint32_t vf3_rte_handler_hits;
volatile uint32_t vf3_rte_saved_spc;
volatile uint32_t vf3_rte_saved_ssr;
volatile uint32_t vf3_rte_saved_sgr;
volatile uint32_t vf3_rte_saved_expevt;
volatile uint32_t vf3_rte_handler_marker;
volatile uint32_t vf3_rte_expected_sp;
volatile uint32_t vf3_rte_resume_marker;

#define PVR_FB_ADDR 0xa05f8050u
#define PVR_FB_SIZE 0xa05f805cu
#define PVR_FB_CFG  0xa05f8044u
#define PVR_IL_CFG  0xa05f80d0u
#define PVR_VRAM    0xa5000000u

static void show_result(int pass)
{
    uint32_t cfg = *(volatile uint32_t *)(uintptr_t)PVR_FB_CFG;
    uint32_t base = *(volatile uint32_t *)(uintptr_t)PVR_FB_ADDR;
    uint32_t size = *(volatile uint32_t *)(uintptr_t)PVR_FB_SIZE;
    uint32_t il = *(volatile uint32_t *)(uintptr_t)PVR_IL_CFG;
    uint32_t mode = (cfg >> 2) & 3u;
    uint32_t width = ((size & 0x3ffu) + 1u) * 2u;
    uint32_t height = ((size >> 10) & 0x3ffu) + 1u;
    if (il & 0x10u) height *= 2u;
    if (mode > 1u || width < 160u || height < 120u)
        for (;;) thd_sleep(1000);

    volatile uint16_t *fb = (volatile uint16_t *)(uintptr_t)
        (PVR_VRAM | (base & 0x007fffffu));
    uint16_t background = pass ? 0x001fu : (mode == 0u ? 0x7c00u : 0xf800u);
    uint16_t marker = pass ? 0x07e0u : 0xffe0u;

    for (uint32_t y = 0; y < height; ++y)
        for (uint32_t x = 0; x < width; ++x)
            fb[y * width + x] = background;
    for (uint32_t y = 12; y < 68; ++y)
        for (uint32_t x = 8; x < 104; ++x)
            fb[y * width + x] = 0xffffu;
    for (uint32_t y = 84; y < 140; ++y)
        for (uint32_t x = 8; x < 104; ++x)
            fb[y * width + x] = marker;

    for (;;) thd_sleep(1000);
}

int main(void)
{
    uint32_t old_sr, old_vbr;
    int pass;

    pvr_init_defaults();
    if (vf3_gd_install() == 0xffffffffu)
        for (;;) thd_sleep(1000);
    if (vf3_gd_diag_prepare_rte() != 1u)
        for (;;) thd_sleep(1000);

    /*
     * Mask interrupts while the temporary VBR is active. Restore the original
     * VBR before restoring SR so KOS interrupt handlers regain their vectors.
     */
    __asm__ volatile(
        "stc sr, %0\n\t"
        "stc vbr, %1\n\t"
        : "=r"(old_sr), "=r"(old_vbr) : : "memory");
    __asm__ volatile(
        "stc sr, r0\n\t"
        "mov #15, r1\n\t"
        "shll2 r1\n\t"
        "shll2 r1\n\t"
        "or r1, r0\n\t"
        "ldc r0, sr\n\t"
        "ldc %0, vbr\n\t"
        : : "r"(0x8c00f400u) : "r0", "r1", "memory");

    vf3_exception_rte_trigger();

    __asm__ volatile(
        "ldc %0, vbr\n\t"
        "ldc %1, sr\n\t"
        : : "r"(old_vbr), "r"(old_sr) : "memory");

    pass = vf3_rte_handler_hits == 1u &&
           vf3_rte_handler_marker == 0x52544531u &&
           vf3_rte_resume_marker == 0x52544532u &&
           vf3_rte_saved_expevt == 0x00000160u &&
           vf3_rte_saved_spc == (uint32_t)(uintptr_t)&vf3_exception_rte_resume_pc &&
           vf3_rte_saved_sgr == vf3_rte_expected_sp;
    show_result(pass);
    return 0;
}
