#include <stdint.h>

#define REG32(a) (*(volatile uint32_t *)(uintptr_t)(a))

#define PVR_FB_CFG_1      0xa05f8044u
#define PVR_FB_CFG_2      0xa05f8048u
#define PVR_RENDER_MODULO 0xa05f804cu
#define PVR_FB_ADDR       0xa05f8050u
#define PVR_FB_SIZE       0xa05f805cu
#define PVR_VPOS_IRQ      0xa05f80ccu
#define PVR_IL_CFG        0xa05f80d0u
#define PVR_BORDER_X      0xa05f80d4u
#define PVR_SCAN_CLK      0xa05f80d8u
#define PVR_BORDER_Y      0xa05f80dcu
#define PVR_VIDEO_CFG     0xa05f80e8u
#define PVR_BITMAP_X      0xa05f80ecu
#define PVR_BITMAP_Y      0xa05f80f0u
#define PVR_BORDER_COLOR  0xa05f8040u
#define PVR_VRAM          0xa5000000u

/*
 * This probe deliberately uses the same descriptor entry, relocated bootstrap
 * and raw PVR register sequence as the VF3 native startup, but omits VBR
 * changes, resident copying, exception installation, board setup and GD-ROM.
 * It tells us whether the bare-metal entry can initialize video by itself.
 */
static void init_naomi_video(void)
{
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

void native_start(void) __attribute__((section(".text.startup"), noreturn));
void native_start(void)
{
    init_naomi_video();

    volatile uint16_t *fb = (volatile uint16_t *)(uintptr_t)PVR_VRAM;
    for (uint32_t i = 0; i < 640u * 480u; ++i)
        fb[i] = 0x001fu;

    for (uint32_t y = 16u; y < 64u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * 640u + x] = 0xffffu;

    for (uint32_t y = 80u; y < 128u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * 640u + x] = 0x07e0u;

    for (;;) __asm__ volatile("nop");
}
