#include <stdint.h>
#include "gdrom_syscall.h"
#include "vf3_asset_map.h"
#include "retail_hash.h"
#include "resident_offsets.h"

#define REG32(a) (*(volatile uint32_t *)(uintptr_t)(a))
#define REG16(a) (*(volatile uint16_t *)(uintptr_t)(a))
#define RESIDENT_SOURCE_P2 0xac030000u
#define RESIDENT_DEST_P2   0xad000000u
#define RETAIL_STAGE_P1    0x8d100000u
#define RETAIL_STAGE_P2    0xad100000u
#define RETAIL_DEST_P1     0x8c010000u
#define POLL_LIMIT         0x000f4240u

typedef uint32_t (*resident_fn0)(void);
typedef void (*resident_fn1_void)(uint32_t);
typedef void (*resident_fn_void)(void);
typedef void (*resident_note_fn)(uint32_t,uint32_t,uint32_t,uint32_t);

/* Bare-metal equivalent of KOS vid_set_mode(DM_640x480_VGA, PM_RGB565).
   A descriptor-loaded NAOMI program does not inherit KOS's video setup. */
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
#define PVR_VRAM_32       0xa5000000u

static void init_naomi_video(void)
{
    /* Match KOS's VGA 640x480 / RGB565 mode table and register order. */
    REG32(PVR_VIDEO_CFG) |= 8u;
    REG32(PVR_FB_CFG_1) &= ~1u;
    REG32(PVR_BORDER_COLOR) = 0u;

    REG32(PVR_FB_CFG_1) = 0x00800004u;
    REG32(PVR_FB_CFG_2) = 9u;
    REG32(PVR_RENDER_MODULO) = 160u;
    REG32(PVR_FB_SIZE) = 0x00177d3fu;
    /* Exact DM_640x480_VGA timing fields from the pinned KOS vid_builtin table:
       scanint1/2 = 21/260, bitmap = 172/40, border X = 126/837,
       border Y = 36/516. Keep each field in its corresponding PVR register. */
    REG32(PVR_VPOS_IRQ) = 0x00150208u;
    REG32(PVR_IL_CFG) = 0x00000100u;
    REG32(PVR_BORDER_X) = 0x007e0345u;
    REG32(PVR_SCAN_CLK) = 0x020c0359u;
    REG32(PVR_BORDER_Y) = 0x00240204u;
    REG32(PVR_VIDEO_CFG) &= ~0x00000100u;
    REG32(PVR_BITMAP_X) = 172u;
    REG32(PVR_BITMAP_Y) = 0x00280028u;
    REG32(PVR_FB_ADDR) = 0u;

    /* NAOMI is treated as VGA by KOS's vid_check_cable(). */
    REG32(0xa0702c00u) &= 0xfffffcffu;

    REG32(PVR_VIDEO_CFG) &= ~8u;
    REG32(PVR_FB_CFG_1) |= 1u;
}

static void draw_boot_checkpoint(void)
{
    volatile uint16_t *fb = (volatile uint16_t *)(uintptr_t)PVR_VRAM_32;
    for (uint32_t i = 0; i < 640u * 480u; ++i)
        fb[i] = 0x001fu;
    for (uint32_t y = 16u; y < 64u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * 640u + x] = 0xffffu;
    for (uint32_t y = 80u; y < 128u; ++y)
        for (uint32_t x = 16u; x < 112u; ++x)
            fb[y * 640u + x] = 0x07e0u;
}

static void delay_short(void)
{
    volatile uint32_t n;
    for (n = 0; n < 100000u; ++n)
        __asm__ volatile("nop");
}

/*
 * Pause for approximately one second using TMU channel 1. KallistiOS uses
 * TMU0 for its primary scheduler timer and TMU2 for its one-second system
 * tick; TMU1 is not allocated by its timer core. This polled wait therefore
 * avoids both the scheduler and the system tick, and does not rely on IRQs.
 *
 * Preserve TMU1's prior configuration and running state. At PCK/4, one
 * second is 12,468,720 counts on the Dreamcast/NAOMI TMU.
 */
static void delay_progress_one_second(void)
{
    volatile uint8_t * const tstr = (volatile uint8_t *)(uintptr_t)0xffd80004u;
    volatile uint32_t * const tcor1 = (volatile uint32_t *)(uintptr_t)0xffd80014u;
    volatile uint32_t * const tcnt1 = (volatile uint32_t *)(uintptr_t)0xffd80018u;
    volatile uint16_t * const tcr1 = (volatile uint16_t *)(uintptr_t)0xffd8001cu;
    const uint8_t old_tstr = *tstr;
    const uint32_t old_tcor1 = *tcor1;
    const uint32_t old_tcnt1 = *tcnt1;
    const uint16_t old_tcr1 = *tcr1;

    /* Stop only TMU1; leave channels 0 and 2 untouched. */
    *tstr = (uint8_t)(old_tstr & (uint8_t)~0x02u);
    *tcr1 = 0u; /* PCK/4, no interrupt, and clear the underflow flag. */
    *tcor1 = 12468720u;
    *tcnt1 = 12468720u;
    *tstr = (uint8_t)(*tstr | 0x02u);

    while ((*tcr1 & 0x0100u) == 0u)
        __asm__ volatile("nop");

    /* Restore TMU1 exactly, including whether it had been running. */
    *tstr = (uint8_t)(*tstr & (uint8_t)~0x02u);
    *tcor1 = old_tcor1;
    *tcnt1 = old_tcnt1;
    *tcr1 = old_tcr1;
    if ((old_tstr & 0x02u) != 0u)
        *tstr = (uint8_t)(*tstr | 0x02u);
}

/* Persistent on-screen progress strip for the bare-metal startup. Each green
   block is a completed stage; a red block identifies the stage that failed.
   This uses only the framebuffer established by init_naomi_video(). */
static void draw_stage_marker(uint32_t completed, uint32_t failed_slot)
{
    volatile uint16_t *fb = (volatile uint16_t *)(uintptr_t)PVR_VRAM_32;
    /* Twelve slots separate retail copy, cache maintenance and final handoff. */
    for (uint32_t slot = 0; slot < 12u; ++slot) {
        uint16_t color = 0x2104u;
        if (failed_slot == slot + 1u)
            color = 0xf800u;
        else if (slot < completed)
            color = 0x07e0u;
        for (uint32_t y = 300u; y < 324u; ++y)
            for (uint32_t x = 16u + slot * 36u; x < 44u + slot * 36u; ++x)
                fb[y * 640u + x] = color;
    }
}

static uint32_t failed_stage_slot(uint32_t stage)
{
    switch (stage) {
    case 0x20u: return 5u; /* G1 DMA setup */
    case 0x22u: return 6u; /* board handshake */
    case 0x40u: return 8u; /* cartridge controller */
    case 0x50u: return 9u; /* retail DMA / SHA-256 */
    default: return 10u;
    }
}

static void note(uint32_t stage, uint32_t value, uint32_t detail)
{
    resident_note_fn fn = (resident_note_fn)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_NOTE_OPERATION;
    fn(0xe1u, stage, value, detail);
}

static void stop_with_error(uint32_t stage, uint32_t error)
{
    resident_note_fn fn = (resident_note_fn)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_NOTE_OPERATION;
    uint32_t slot = failed_stage_slot(stage);
    fn(0xeeu, stage, error, 0u);
    draw_stage_marker(slot - 1u, slot);
    for (;;) __asm__ volatile("nop");
}

/* Exact KallistiOS SH-4 cache synchronization, implemented in assembly. */
extern void vf3_icache_sync_range(uint32_t start, uint32_t bytes);

static void invalidate_code(uint32_t start, uint32_t bytes)
{
    vf3_icache_sync_range(start, bytes);
}

static void copy_resident_image(void)
{
    const volatile uint8_t *src = (const volatile uint8_t *)(uintptr_t)RESIDENT_SOURCE_P2;
    volatile uint8_t *dst = (volatile uint8_t *)(uintptr_t)RESIDENT_DEST_P2;
    for (uint32_t i = 0; i < VF3_RESIDENT_IMAGE_SIZE; ++i)
        dst[i] = src[i];
    invalidate_code(VF3_RESIDENT_IMAGE_BASE, VF3_RESIDENT_IMAGE_SIZE);
}

static int init_reference_g1_dma(void)
{
    REG32(0xffa00020u) = 0u;
    REG16(0xffa0002cu) = 0x1201u;
    REG32(0xffa00040u) = 0x8201u;
    for (uint32_t i = 0; i < POLL_LIMIT; ++i)
        if (REG32(0xffa00040u) == 0x8201u)
            return 1;
    return 0;
}

static int init_reference_board_handshake(void)
{
    REG32(0xa05f6c8cu) = 0x6155405fu;
    REG32(0xa05f6c10u) = 0u;
    REG32(0xa05f6c80u) = 0xc3500000u;
    REG32(0xa05f6c14u) = 1u;
    for (uint32_t i = 0; i < POLL_LIMIT; ++i)
        if ((REG32(0xa05f6c18u) & 1u) == 0u)
            return 1;
    return 0;
}

/* Shared Ikaruga/Daytona NAOMI cart-controller setup; game-specific PIO and
   AD100000->FEF10000 transfers are intentionally not carried over. */
static int init_reference_cart_controller(void)
{
    REG32(0xa05f7414u) = 0u;
    REG16(0xa05f6900u) = 0x4000u;
    REG32(0xa0702c00u) |= 1u;

    for (uint32_t i = 0; i < 64u; ++i)
        REG32(0xa0700000u + (i << 7)) = 0x8000u;

    REG32(0xa070289cu) = 0u;
    REG32(0xa07028a4u) = 0x7ffu;
    REG32(0xa07028b4u) = 0u;
    REG32(0xa07028bcu) = 0x7ffu;

    /* Both references wait for status bits 0 and 4 to clear. */
    for (uint32_t i = 0; i < POLL_LIMIT; ++i)
        if ((REG32(0xa05f688cu) & 0x11u) == 0u) {
            REG32(0xa0702800u) = 0x20fu;
            return 1;
        }
    return 0;
}

static int load_and_verify_retail(void)
{
    uint32_t params[4] = { VF3_ASSET_TEST_FAD, 576u, RETAIL_STAGE_P1, 0u };
    uint32_t remaining = 0xffffffffu;
    uint32_t ext[4] = { 0u, 0u, 0u, 0u };
    uint32_t request = vf3_gd_req_cmd(VF3_GD_CMD_DMAREAD, params);
    uint32_t complete = 0u;

    if (!request) return 0;
    vf3_gd_exec_server();

    /* Match the tested KOS load-check request/status sequence, with a
       bounded bare-metal delay in place of thd_sleep(1). */
    for (uint32_t wait = 0; wait < 5000u; ++wait) {
        if (vf3_gd_check_dma_trans(request, &remaining)) {
            complete = 1u;
            break;
        }
        delay_short();
    }

    uint32_t status = vf3_gd_get_cmd_stat(request, ext);
    if (!complete || status != VF3_GDC_COMPLETE || remaining != 0u ||
        ext[2] != VF3_RETAIL_EXEC_BYTES)
        return 0;

    return vf3_retail_hash_matches((const uint8_t *)(uintptr_t)RETAIL_STAGE_P2);
}

extern void vf3_native_copy_retail(void);

static void copy_retail_to_entry(void)
{
    /* Slot 10: the full RAM copy returned successfully. */
    vf3_native_copy_retail();
    note(0x61u, RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);
    draw_stage_marker(10u, 0u);
    delay_progress_one_second();

    /* Slot 11: cache maintenance completed; executable is ready to enter. */
    invalidate_code(RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);
    note(0x62u, RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);
    draw_stage_marker(11u, 0u);
    delay_progress_one_second();
}

extern void vf3_native_enter_retail(void) __attribute__((noreturn));

void native_start(void) __attribute__((section(".text.startup"), noreturn));
void native_start(void)
{
    /* Match the descriptor-loaded reference startup's protected execution
       state and its 0x8C00F400 temporary stack. */
    __asm__ volatile("ldc %0,vbr" : : "r"(0x8c00f400u) : "memory");

    /* Establish the video mode before any resident diagnostic tries to use
       framebuffer MMIO. The blue/white/green marker is deliberately drawn
       before copying or calling the resident bridge. */
    init_naomi_video();
    draw_boot_checkpoint();
    draw_stage_marker(1u, 0u); /* PVR mode and first visible checkpoint */

    copy_resident_image();
    draw_stage_marker(2u, 0u); /* resident image relocated to 0x8D000000 */
    ((resident_fn0)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_INSTALL_EXCEPTION_MONITOR)();
    draw_stage_marker(3u, 0u); /* resident exception vectors installed */

    /*
     * The entry wrapper held SH-4 BL=1 through relocation and video setup.
     * The resident monitor has now populated the general/TLB exception
     * vectors, so clear BL while keeping IMASK=15. This permits the bridge's
     * TRAPA-based BIOS service calls without enabling maskable interrupts.
     */
    {
        const uint32_t runtime_sr = 0x400000f0u;
        __asm__ volatile("ldc %0,sr" : : "r"(runtime_sr) : "memory");
    }
    /* This call paints the resident handoff screen, so place the fourth
       checkpoint afterwards rather than letting it erase the progress strip. */
    ((resident_fn1_void)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_BEGIN)(0u);
    note(0x10u, VF3_RESIDENT_IMAGE_SIZE, 0u);
    draw_stage_marker(4u, 0u); /* protected runtime SR enabled */

    if (!init_reference_g1_dma())
        stop_with_error(0x20u, 1u);
    note(0x21u, 0x8201u, 0u);
    draw_stage_marker(5u, 0u); /* G1 DMA initialized */

    if (!init_reference_board_handshake())
        stop_with_error(0x22u, 2u);
    note(0x23u, 0x6155405fu, 0u);
    draw_stage_marker(6u, 0u); /* board handshake completed */

    ((resident_fn0)(uintptr_t)VF3_RESIDENT_ADDR_GD_INSTALL)();
    note(0x30u, 0x8c0000bcu, 0u);
    draw_stage_marker(7u, 0u); /* GD-ROM BIOS service installed */

    if (!init_reference_cart_controller())
        stop_with_error(0x40u, REG32(0xa05f688cu));
    note(0x41u, REG32(0xa0702800u), 0u);
    draw_stage_marker(8u, 0u); /* cartridge controller initialized */

    if (!load_and_verify_retail())
        stop_with_error(0x50u, 0x1a570001u);
    note(0x51u, VF3_RETAIL_EXEC_BYTES, VF3_ASSET_TEST_FAD);
    draw_stage_marker(9u, 0u); /* real retail executable loaded and hashed */
    delay_progress_one_second();

    copy_retail_to_entry();

    /*
     * Add a one-shot marker to the retail first-stage transition. This only
     * changes the in-RAM destination literal at 0xAC010024; the resident hook
     * restores its original value (0xAC004000) before continuing. The retail
     * asset on the NetDIMM image and its verified SHA-256 remain untouched.
     */
    ((resident_fn_void)(uintptr_t)VF3_RESIDENT_ADDR_INSTALL_RETAIL_STAGE1_TRACE)();
    /* The patched jump and its hook pointer are written through the uncached
       P2 alias. Synchronise only the small modified entry-stub range. */
    invalidate_code(RETAIL_DEST_P1 + 0x14u, 0x18u);
    note(0x63u, 0xac010014u, 0xac010028u);

    /*
     * v413: enter the byte-for-byte retail executable.
     * v412 proved that the CPU reaches 0x8C010000 and that the resident
     * exception monitor can capture the first-instruction TRAPA. Do not
     * patch the executable now: let its genuine first-stage startup run.
     * If it raises an SH-4 exception, the resident monitor records SPC,
     * SSR, SGR, EXPEVT and TEA on screen and halts for diagnosis.
     */
    note(0x60u, RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);
    /* Slot 12: all preparation is complete, immediately before resident handoff. */
    draw_stage_marker(12u, 0u);
    delay_progress_one_second();

    /*
     * The retail executable is already copied to 0x8C010000 and its D/I
     * cache range has already been synchronised above. Enter it directly.
     * The legacy resident chainloader would repeat the full copy and cache
     * invalidation, then patch retail loader literals; that second path is
     * unnecessary here and obscures which stage is failing.
     */
    vf3_native_enter_retail();
}
