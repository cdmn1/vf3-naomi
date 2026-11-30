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
#define RETAIL_DEST_P2     0xac010000u
#define POLL_LIMIT         0x000f4240u

typedef uint32_t (*resident_fn0)(void);
typedef void (*resident_fn1_void)(uint32_t);
typedef void (*resident_note_fn)(uint32_t,uint32_t,uint32_t,uint32_t);

static void delay_short(void)
{
    volatile uint32_t n;
    for (n = 0; n < 100000u; ++n)
        __asm__ volatile("nop");
}

static void note(uint32_t stage, uint32_t value, uint32_t detail)
{
    resident_note_fn fn = (resident_note_fn)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_NOTE_OPERATION;
    fn(0xe1u, stage, value, detail);
}

static void stop_with_error(uint32_t stage, uint32_t error)
{
    resident_note_fn fn = (resident_note_fn)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_NOTE_OPERATION;
    fn(0xeeu, stage, error, 0u);
    for (;;) __asm__ volatile("nop");
}

static void invalidate_code(uint32_t start, uint32_t bytes)
{
    uint32_t end = start + bytes;
    uint32_t line = start & ~31u;
    for (; line < end; line += 32u) {
        uint32_t index = 0xf0000000u | (line & 0x00001fe0u);
        uint32_t tag = line & 0xfffffc00u;
        __asm__ volatile("ocbi @%0" : : "r"(line) : "memory");
        *(volatile uint32_t *)(uintptr_t)index = tag;
    }
    __asm__ volatile("nop\nnop\nnop\nnop\nnop\nnop\nnop\nnop" ::: "memory");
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
    REG32(0xffa0002cu) = 0x1201u;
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

static void copy_retail_to_entry(void)
{
    const volatile uint32_t *src = (const volatile uint32_t *)(uintptr_t)RETAIL_STAGE_P2;
    volatile uint32_t *dst = (volatile uint32_t *)(uintptr_t)RETAIL_DEST_P2;
    for (uint32_t i = 0; i < (VF3_RETAIL_EXEC_BYTES / 4u); ++i)
        dst[i] = src[i];
    invalidate_code(RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);
}

extern void vf3_native_enter_retail(void) __attribute__((noreturn));

void native_start(void) __attribute__((section(".text.startup"), noreturn));
void native_start(void)
{
    /* Match the descriptor-loaded reference startup's protected execution
       state and its 0x8C00F400 temporary stack. */
    __asm__ volatile("ldc %0,vbr" : : "r"(0x8c00f400u) : "memory");

    copy_resident_image();
    ((resident_fn0)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_INSTALL_EXCEPTION_MONITOR)();
    ((resident_fn1_void)(uintptr_t)VF3_RESIDENT_ADDR_DIAG_BEGIN)(0u);
    note(0x10u, VF3_RESIDENT_IMAGE_SIZE, 0u);

    if (!init_reference_g1_dma())
        stop_with_error(0x20u, 1u);
    note(0x21u, 0x8201u, 0u);

    if (!init_reference_board_handshake())
        stop_with_error(0x22u, 2u);
    note(0x23u, 0x6155405fu, 0u);

    ((resident_fn0)(uintptr_t)VF3_RESIDENT_ADDR_GD_INSTALL)();
    note(0x30u, 0x8c0000bcu, 0u);

    if (!init_reference_cart_controller())
        stop_with_error(0x40u, REG32(0xa05f688cu));
    note(0x41u, REG32(0xa0702800u), 0u);

    if (!load_and_verify_retail())
        stop_with_error(0x50u, 0x1a570001u);
    note(0x51u, VF3_RETAIL_EXEC_BYTES, VF3_ASSET_TEST_FAD);

    copy_retail_to_entry();
    note(0x60u, RETAIL_DEST_P1, VF3_RETAIL_EXEC_BYTES);

    vf3_native_enter_retail();
}
