#include <kos.h>
#include <dc/pvr.h>
#include <stdint.h>

KOS_INIT_FLAGS(INIT_DEFAULT);
#define REG32(a) (*(volatile uint32_t *)(uintptr_t)(a))
#define PVR_FB_CFG_1 0xa05f8044u
#define PVR_FB_CFG_2 0xa05f8048u
#define PVR_RENDER_MODULO 0xa05f804cu
#define PVR_FB_ADDR 0xa05f8050u
#define PVR_FB_SIZE 0xa05f805cu
#define PVR_VPOS_IRQ 0xa05f80ccu
#define PVR_IL_CFG 0xa05f80d0u
#define PVR_BORDER_X 0xa05f80d4u
#define PVR_SCAN_CLK 0xa05f80d8u
#define PVR_BORDER_Y 0xa05f80dcu
#define PVR_VIDEO_CFG 0xa05f80e8u
#define PVR_BITMAP_X 0xa05f80ecu
#define PVR_BITMAP_Y 0xa05f80f0u
#define PVR_BORDER_COLOR 0xa05f8040u
#define PVR_VRAM 0xa5000000u

static void draw_frame(uint16_t background) {
    uint32_t cfg = REG32(PVR_FB_CFG_1);
    uint32_t base = REG32(PVR_FB_ADDR);
    uint32_t size = REG32(PVR_FB_SIZE);
    uint32_t il = REG32(PVR_IL_CFG);
    uint32_t mode = (cfg >> 2) & 3u;
    uint32_t width = ((size & 0x3ffu) + 1u) * 2u;
    uint32_t height = ((size >> 10) & 0x3ffu) + 1u;
    if (il & 0x10u) height *= 2u;
    if (mode > 1u || width < 160u || height < 120u) {
        width = 640u;
        height = 480u;
        base = 0u;
    }
    volatile uint16_t *fb = (volatile uint16_t *)(uintptr_t)
        (PVR_VRAM | (base & 0x007fffffu));
    for (uint32_t i = 0; i < width * height; ++i) fb[i] = background;
    for (uint32_t y = 16u; y < 64u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * width + x] = 0xffffu;
    for (uint32_t y = 80u; y < 128u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * width + x] = 0x07e0u;
}

static void init_native_video(void) {
    REG32(PVR_VIDEO_CFG) |= 8u;
    REG32(PVR_FB_CFG_1) &= ~1u;
    REG32(PVR_BORDER_COLOR) = 0u;
    REG32(PVR_FB_CFG_1) = 0x00800004u;
    REG32(PVR_FB_CFG_2) = 9u;
    REG32(PVR_RENDER_MODULO) = 160u;
    REG32(PVR_FB_SIZE) = 0x00177d3fu;
    REG32(PVR_VPOS_IRQ) = 0x00150208u;
    REG32(PVR_IL_CFG) = 0x00000100u;
    REG32(PVR_BORDER_X) = 0x007e0345u;
    REG32(PVR_SCAN_CLK) = 0x020c0359u;
    REG32(PVR_BORDER_Y) = 0x00240204u;
    REG32(PVR_VIDEO_CFG) &= ~0x00000100u;
    REG32(PVR_BITMAP_X) = 172u;
    REG32(PVR_BITMAP_Y) = 0x00280028u;
    REG32(PVR_FB_ADDR) = 0u;
    REG32(0xa0702c00u) &= 0xfffffcffu;
    REG32(PVR_VIDEO_CFG) &= ~8u;
    REG32(PVR_FB_CFG_1) |= 1u;
}

static void delay_without_scheduler(void) {
    for (volatile uint32_t i = 0; i < 5000000u; ++i)
        __asm__ volatile("nop");
}

__attribute__((noreturn, noinline))
void vf3_after_stack_switch(void) {
    /*
     * Do not call thd_sleep() or any KOS scheduler service after replacing
     * r15: the scheduler still owns the original KOS thread stack. The
     * v382 green checkpoint proved execution reached this function, but its
     * thd_sleep() was an invalid operation on the replacement stack.
     */
    draw_frame(0x07e0u); /* Green: native temporary stack is active. */
    delay_without_scheduler();

    __asm__ volatile("ldc %0,vbr" : : "r"(0x8c00f400u) : "memory");
    draw_frame(0xffe0u); /* Yellow: VBR write completed; C code continued. */
    for (;;) __asm__ volatile("nop");
}

int main(void) {
    pvr_init_defaults();
    draw_frame(0x5c00u); /* Red-tinted: verified KOS handoff. */
    thd_sleep(1000);
    __asm__ volatile("ldc %0,sr" : : "r"(0x500000f0u) : "memory");
    init_native_video();
    draw_frame(0x001fu); /* Blue: raw PVR mode works before transition. */
    thd_sleep(1000);
    void (*target)(void) = vf3_after_stack_switch;
    uint32_t native_stack = 0x8c00f400u;
    __asm__ volatile(
        "mov %1,r15\n\t"
        "jmp @%0\n\t"
        "nop"
        : : "r"(target), "r"(native_stack) : "memory"
    );
    __builtin_unreachable();
}
