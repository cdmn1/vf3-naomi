#include <stddef.h>
#include <stdint.h>
#ifdef VF3_GD_HOST_TEST
#include <string.h>
#define VF3_RESIDENT_TEXT
#define VF3_RESIDENT_DATA
#define VF3_RESIDENT_RODATA
static volatile uint8_t vf3_fake_mmio[0x10000];
static uint8_t vf3_fake_guest[0x10000];
static void *vf3_guest_pointer(uint32_t address)
{
    uint32_t base;
    if (address >= 0x0c000000u && address < 0x0c010000u)
        base = 0x0c000000u;
    else if (address >= 0x8c000000u && address < 0x8c010000u)
        base = 0x8c000000u;
    else if (address >= 0xac000000u && address < 0xac010000u)
        base = 0xac000000u;
    else
        return 0;
    return &vf3_fake_guest[address - base];
}
#define REG16(a) (*(volatile uint16_t *)(void *)(vf3_fake_mmio + ((a) & 0xffffu)))
#define REG32(a) (*(volatile uint32_t *)(void *)(vf3_fake_mmio + ((a) & 0xffffu)))
#define GUEST_WORDS(a) ((volatile uint32_t *)vf3_guest_pointer(a))
#define GUEST_BYTES(a) ((uint8_t *)vf3_guest_pointer(a))
#else
#define VF3_RESIDENT_TEXT __attribute__((section(".vf3_resident_text"), noinline, used))
#define VF3_RESIDENT_DATA __attribute__((section(".vf3_resident_data"), used))
#define VF3_RESIDENT_RODATA __attribute__((section(".vf3_resident_rodata"), used))
#define GUEST_WORDS(a) ((volatile uint32_t *)(uintptr_t)(a))
#define GUEST_BYTES(a) ((uint8_t *)(uintptr_t)(a))
#endif
#include "gdrom_syscall.h"
#define VF3_ASSET_MAP_IMPLEMENTATION
#include "vf3_asset_map.h"

#ifdef VF3_GD_HOST_TEST
#define vf3_diag_note_operation(op, a, b, c) ((void)0)
#define vf3_diag_note_request(command, params) ((void)0)
#else
void vf3_diag_note_operation(uint32_t op, uint32_t a, uint32_t b, uint32_t c);
void vf3_diag_note_request(uint32_t command, const uint32_t params[4]);
#endif

#ifndef VF3_GD_HOST_TEST
#define REG16(a) (*(volatile uint16_t *)(uintptr_t)(a))
#define REG32(a) (*(volatile uint32_t *)(uintptr_t)(a))
#endif
#define NAOMI_DMA_OFFSETH 0x005f700cu
#define NAOMI_DMA_OFFSETL 0x005f7010u
#define SB_GDSTAR 0x005f7404u
#define SB_GDLEN 0x005f7408u
#define SB_GDDIR 0x005f740cu
#define SB_GDEN 0x005f7414u
#define SB_GDST 0x005f7418u
#define MAX_DMA_CHUNK_BYTES (1024u * 1024u)
#define MAX_REQUEST_BYTES (32u * 1024u * 1024u)

typedef struct {
    uint32_t request_id, next_request_id, command, params[4];
    uint32_t total_bytes, transferred_bytes, dma_status, status, started;
    uint32_t current_fad, remaining_sectors, current_dest, chunk_sectors, chunk_bytes;
} vf3_gd_state;

static uint32_t saved_service VF3_RESIDENT_DATA;
static vf3_gd_state gd VF3_RESIDENT_DATA = {0};
/* NAOMI's reference BIOS exposes a 128 KiB FlashROM map. Keep a volatile
   session-local copy so VF3 can read/write/delete settings without touching
   cabinet firmware storage. */
static uint8_t vf3_flashrom[0x20000] VF3_RESIDENT_DATA;
static uint32_t vf3_flashrom_initialized VF3_RESIDENT_DATA;
static volatile uint32_t vf3_bios_error_args[4] VF3_RESIDENT_DATA;
static const uint32_t vf3_flashrom_starts[5] VF3_RESIDENT_RODATA = {
    0x1a000u, 0x18000u, 0x1c000u, 0x10000u, 0x00000u
};
static const uint32_t vf3_flashrom_sizes[5] VF3_RESIDENT_RODATA = {
    0x02000u, 0x02000u, 0x04000u, 0x08000u, 0x10000u
};
extern uint32_t vf3_bios_font_vector(void);

static VF3_RESIDENT_TEXT void vf3_zero(void *memory, size_t bytes)
{
    volatile uint8_t *p = (volatile uint8_t *)memory;
    while (bytes--)
        *p++ = 0;
}

static VF3_RESIDENT_TEXT void vf3_fill(void *memory, uint8_t value, size_t bytes)
{
    volatile uint8_t *p = (volatile uint8_t *)memory;
    while (bytes--)
        *p++ = value;
}

static VF3_RESIDENT_TEXT void vf3_copy_bytes(void *destination,
                                              const void *source,
                                              size_t bytes)
{
    volatile uint8_t *d = (volatile uint8_t *)destination;
    const volatile uint8_t *s = (const volatile uint8_t *)source;
    while (bytes--)
        *d++ = *s++;
}

static VF3_RESIDENT_TEXT void invalidate_destination(uint32_t dest, uint32_t bytes)
{
#ifdef VF3_GD_HOST_TEST
    (void)dest;
    (void)bytes;
    return;
#else
    uint32_t physical = dest & 0x1fffffffu;
    uintptr_t p = (uintptr_t)(0x8c000000u | physical) & ~(uintptr_t)31u;
    uintptr_t end = ((uintptr_t)(0x8c000000u | physical) + bytes + 31u) & ~(uintptr_t)31u;
    for (; p < end; p += 32u)
        __asm__ volatile("ocbi @%0" : : "r"(p) : "memory");
#endif
}

static VF3_RESIDENT_TEXT const vf3_asset_range *find_asset_range(uint32_t fad)
{
#if VF3_ASSET_MAP_COUNT > 0
    unsigned lo = 0, hi = VF3_ASSET_MAP_COUNT;
    while (lo < hi) {
        unsigned mid = lo + (hi - lo) / 2u;
        const vf3_asset_range *e = &vf3_asset_map[mid];
        if (fad < e->fad_start) hi = mid;
        else if (fad - e->fad_start >= e->sectors) lo = mid + 1u;
        else return e;
    }
    return 0;
#else
    static const vf3_asset_range probe_range VF3_RESIDENT_RODATA = {
        VF3_GD_FAD_BASE, 0xffffffffu - VF3_GD_FAD_BASE, 0u
    };
    return fad >= probe_range.fad_start ? &probe_range : 0;
#endif
}

/* Start one contiguous part of the guest request. A request can span several
   packed assets; each asset boundary is handled as a separate Holly DMA. */
static VF3_RESIDENT_TEXT int start_cart_dma_chunk(void)
{
    const vf3_asset_range *entry;
    uint32_t sectors, bytes, source_offset, physical, delta_sectors;
    entry = find_asset_range(gd.current_fad);
    if (!entry || gd.remaining_sectors == 0u)
        return -1;

    sectors = entry->sectors - (gd.current_fad - entry->fad_start);
    if (sectors > gd.remaining_sectors) sectors = gd.remaining_sectors;
    if (sectors > MAX_DMA_CHUNK_BYTES / VF3_GD_SECTOR_BYTES)
        sectors = MAX_DMA_CHUNK_BYTES / VF3_GD_SECTOR_BYTES;
    if (sectors == 0u) return -1;

    /* Keep the resident handler free of 64-bit libgcc helpers: the packed
       NetDIMM image is below 512 MiB, so checked 32-bit arithmetic is enough. */
    delta_sectors = gd.current_fad - entry->fad_start;
#if VF3_ASSET_MAP_COUNT == 0
    if (gd.current_fad < VF3_GD_FAD_BASE ||
        delta_sectors > (0xffffffffu >> 11)) return -2;
    source_offset = delta_sectors << 11;
#else
    if (entry->payload_offset > 0xffffffffu - VF3_ASSET_PAYLOAD_BASE)
        return -2;
    source_offset = VF3_ASSET_PAYLOAD_BASE + entry->payload_offset;
    if (delta_sectors > (0xffffffffu - source_offset) / VF3_GD_SECTOR_BYTES)
        return -2;
    source_offset += delta_sectors * VF3_GD_SECTOR_BYTES;
#endif
    bytes = sectors * VF3_GD_SECTOR_BYTES;
    physical = gd.current_dest & 0x1fffffffu;
    if (physical < 0x0c000000u || physical + bytes < physical ||
        physical + bytes > 0x0e000000u)
        return -3;

    invalidate_destination(gd.current_dest, bytes);
    REG16(NAOMI_DMA_OFFSETH) = (uint16_t)(source_offset >> 16);
    REG16(NAOMI_DMA_OFFSETL) = (uint16_t)source_offset;
    REG32(SB_GDSTAR) = physical;
    REG32(SB_GDLEN) = bytes;
    REG32(SB_GDDIR) = 1u;
    REG32(SB_GDEN) = 1u;
    REG32(SB_GDST) = 1u;

    gd.chunk_sectors = sectors;
    gd.chunk_bytes = bytes;
    gd.started = 1u;
    gd.dma_status = 1u;
    gd.status = VF3_GDC_BUSY;
    return 0;
}

static VF3_RESIDENT_TEXT void poll_cart_dma(void)
{
    if (gd.status != VF3_GDC_BUSY || !gd.started)
        return;
    gd.dma_status = REG32(SB_GDST);
    if ((gd.dma_status & 1u) == 0u) {
        REG32(SB_GDEN) = 0u;
        gd.transferred_bytes += gd.chunk_bytes;
        gd.current_fad += gd.chunk_sectors;
        gd.current_dest += gd.chunk_bytes;
        gd.remaining_sectors -= gd.chunk_sectors;
        gd.started = 0u;
        gd.chunk_sectors = 0u;
        gd.chunk_bytes = 0u;
        if (gd.remaining_sectors == 0u) {
            gd.status = VF3_GDC_COMPLETE;
        } else if (start_cart_dma_chunk() != 0) {
            gd.status = (uint32_t)VF3_GDC_ERR;
        }
    }
}

static VF3_RESIDENT_TEXT uint32_t remaining_sectors(void)
{
    return gd.remaining_sectors;
}

static VF3_RESIDENT_TEXT uint32_t vf3_gd_syscall_handler(uint32_t r4, uint32_t r5,
                                       uint32_t r6, uint32_t r7)
{
    volatile uint32_t *words;
    vf3_diag_note_operation(r7, r4, r5, r6);
    if (r6 != 0u) {
        if (r6 == 0xffffffffu && (r7 == 0u || r7 == 1u))
            return 0u;
        return (uint32_t)-1;
    }

    switch (r7) {
    case VF3_GD_REQ_CMD: {
        uint32_t next = gd.next_request_id ? gd.next_request_id : 2u;
        if (gd.status != VF3_GDC_OK)
            return 0u;
        vf3_zero(&gd, sizeof gd);
        gd.next_request_id = next + 1u;
        gd.request_id = next;
        gd.command = r4;
        gd.status = VF3_GDC_BUSY;
        if (r5) {
            words = GUEST_WORDS(r5);
            for (unsigned i = 0; i < 4; ++i)
                gd.params[i] = words[i];
        }
        vf3_diag_note_request(gd.command, gd.params);
        if (gd.command == VF3_GD_CMD_DMAREAD || gd.command == VF3_GD_CMD_PIOREAD) {
            if (gd.params[1] == 0u ||
                gd.params[1] > MAX_REQUEST_BYTES / VF3_GD_SECTOR_BYTES ||
                gd.params[0] > 0xffffffffu - gd.params[1]) {
                gd.status = (uint32_t)VF3_GDC_ERR;
            } else {
                gd.total_bytes = gd.params[1] * VF3_GD_SECTOR_BYTES;
                gd.current_fad = gd.params[0];
                gd.remaining_sectors = gd.params[1];
                gd.current_dest = gd.params[2];
            }
        }
        return gd.request_id;
    }

    case VF3_GD_GET_CMD_STAT: {
        uint32_t result[4];
        uint32_t ret;
        /* The DMA may complete during this poll. Snapshot the byte count
           only afterwards, so the terminal status carries the final size. */
        poll_cart_dma();
        ret = gd.status;
        result[0] = 0u;
        result[1] = 0u;
        result[2] = gd.transferred_bytes;
        result[3] = 0u;
        if (r5) {
            words = GUEST_WORDS(r5);
            if (words)
                for (unsigned i = 0; i < 4; ++i)
                    words[i] = result[i];
        }
        /* Idle and BUSY are visible regardless of request ID. Terminal
           completion/error belongs only to the request being queried. */
        if (ret == VF3_GDC_OK || ret == VF3_GDC_BUSY)
            return ret;
        if (r4 != gd.request_id)
            return VF3_GDC_OK;
        if (ret == VF3_GDC_COMPLETE || ret == (uint32_t)VF3_GDC_ERR) {
            gd.status = VF3_GDC_OK;
            gd.request_id = 0xffffffffu;
        }
        return ret;
    }

    case VF3_GD_EXEC_SERVER:
        if (gd.status == VF3_GDC_BUSY && !gd.started) {
            if (gd.command == VF3_GD_CMD_DMAREAD || gd.command == VF3_GD_CMD_PIOREAD) {
                if (start_cart_dma_chunk() != 0)
                    gd.status = (uint32_t)VF3_GDC_ERR;
            } else {
                gd.status = VF3_GDC_COMPLETE;
            }
        }
        return 0u;

    case VF3_GD_INIT_SYSTEM:
    case VF3_GD_G1_DMA_END:
    case VF3_GD_CHANGE_DATA_TYPE:
    case VF3_GD_SET_PIO_CALLBACK:
        return 0u;

    case VF3_GD_GET_DRV_STAT:
        if (r4) {
            words = GUEST_WORDS(r4);
            words[0] = 1u;
            words[1] = 0x80u;
        }
        return 0u;

    case VF3_GD_REQ_DMA_TRANS:
    case VF3_GD_REQ_PIO_TRANS:
        if (r4 != gd.request_id)
            return (uint32_t)-1;
        if (r5 && GUEST_WORDS(r5))
            *GUEST_WORDS(r5) = remaining_sectors();
        return 0u;

    case VF3_GD_CHECK_DMA_TRANS:
    case VF3_GD_CHECK_PIO_TRANS:
        poll_cart_dma();
        if (r5 && GUEST_WORDS(r5))
            *GUEST_WORDS(r5) = remaining_sectors();
        return gd.status == VF3_GDC_BUSY ? 0u : 1u;

    case VF3_GD_READ_ABORT:
        if (r4 != gd.request_id)
            return (uint32_t)-1;
        REG32(SB_GDEN) = 0u;
        gd.started = 0u;
        gd.remaining_sectors = 0u;
        gd.status = VF3_GDC_OK;
        gd.request_id = 0xffffffffu;
        return 0u;

    case VF3_GD_RESET:
        REG32(SB_GDEN) = 0u;
        vf3_zero(&gd, sizeof gd);
        gd.next_request_id = 2u;
        gd.status = VF3_GDC_OK;
        gd.request_id = 0xffffffffu;
        return 0u;

    default:
        return (uint32_t)-1;
    }
}

static VF3_RESIDENT_TEXT uint32_t vf3_bios_sysinfo_handler(
    uint32_t r4, uint32_t r5, uint32_t r6, uint32_t r7)
{
    uint8_t *id = GUEST_BYTES(0x8c000068u);
    (void)r4; (void)r5; (void)r6;
    if (r7 == 0u) {
        if (!id) return (uint32_t)-1;
        id[0]=0x11u; id[1]=0x22u; id[2]=0x33u; id[3]=0x44u;
        id[4]=0x55u; id[5]=0x66u; id[6]=0x77u; id[7]=0x88u;
        return 0u;
    }
    if (r7 == 3u)
        return 0x8c000068u;
    /* The working Ikaruga bootstrap returns -1 for the optional icon
       operation (selector 2); VF3's observed caller continues regardless. */
    return (uint32_t)-1;
}

static VF3_RESIDENT_TEXT uint32_t vf3_bios_flashrom_handler(
    uint32_t r4, uint32_t r5, uint32_t r6, uint32_t r7)
{
    uint8_t *buffer;
    if (r7 == 0u) {
        volatile uint32_t *info;
        if (r4 > 4u) return (uint32_t)-1;
        info = GUEST_WORDS(r5);
        if (!info) return (uint32_t)-1;
        info[0] = vf3_flashrom_starts[r4];
        info[1] = vf3_flashrom_sizes[r4];
        return 0u;
    }
    if (r7 == 1u) {
        if (r4 > sizeof vf3_flashrom ||
            r6 > sizeof vf3_flashrom - r4)
            return (uint32_t)-1;
        if (r6 == 0u) return 0u;
        buffer = GUEST_BYTES(r5);
        if (!buffer) return (uint32_t)-1;
        vf3_copy_bytes(buffer, &vf3_flashrom[r4], r6);
        /* Naomi BIOS FlashROM calls return status, not a byte count. */
        return 0u;
    }
    if (r7 == 2u) {
        const uint8_t *source;
        if (r4 > sizeof vf3_flashrom ||
            r6 > sizeof vf3_flashrom - r4)
            return (uint32_t)-1;
        if (r6 == 0u) return 0u;
        source = GUEST_BYTES(r5);
        if (!source) return (uint32_t)-1;
        for (uint32_t i=0; i<r6; ++i)
            vf3_flashrom[r4+i] &= source[i];
        return 0u;
    }
    if (r7 == 3u) {
        for (uint32_t i=0; i<5u; ++i) {
            if (r4 == vf3_flashrom_starts[i]) {
                vf3_fill(&vf3_flashrom[r4], 0xffu, vf3_flashrom_sizes[i]);
                return 0u;
            }
        }
        return (uint32_t)-1;
    }
    return (uint32_t)-1;
}

static VF3_RESIDENT_TEXT uint32_t vf3_bios_system_error_handler(
    uint32_t r4, uint32_t r5, uint32_t r6, uint32_t r7)
{
    vf3_bios_error_args[0]=r4;
    vf3_bios_error_args[1]=r5;
    vf3_bios_error_args[2]=r6;
    vf3_bios_error_args[3]=r7;
#ifdef VF3_GD_HOST_TEST
    return (uint32_t)-1;
#else
    vf3_diag_note_operation(0xe0u, r4, r5, r6);
    for (;;) __asm__ volatile("nop");
    return (uint32_t)-1;
#endif
}

VF3_RESIDENT_TEXT uint32_t vf3_gd_install(void)
{
#ifndef VF3_GD_HOST_TEST
    volatile uint32_t *vector_b0 = (volatile uint32_t *)(uintptr_t)0x8c0000b0u;
    volatile uint32_t *vector_b4 = (volatile uint32_t *)(uintptr_t)0x8c0000b4u;
    volatile uint32_t *vector_b8 = (volatile uint32_t *)(uintptr_t)0x8c0000b8u;
    volatile uint32_t *vector_bc = (volatile uint32_t *)(uintptr_t)0x8c0000bcu;
    volatile uint32_t *vector_c0 = (volatile uint32_t *)(uintptr_t)0x8c0000c0u;
    volatile uint32_t *vector_e0 = (volatile uint32_t *)(uintptr_t)0x8c0000e0u;
    saved_service = *vector_bc;
    *vector_b0 = (uint32_t)(uintptr_t)vf3_bios_sysinfo_handler;
    *vector_b4 = (uint32_t)(uintptr_t)vf3_bios_font_vector;
    *vector_b8 = (uint32_t)(uintptr_t)vf3_bios_flashrom_handler;
    *vector_bc = (uint32_t)(uintptr_t)vf3_gd_syscall_handler;
    *vector_c0 = (uint32_t)(uintptr_t)vf3_gd_syscall_handler;
    *vector_e0 = (uint32_t)(uintptr_t)vf3_bios_system_error_handler;
#else
    saved_service = 0u;
#endif
    vf3_zero(&gd, sizeof gd);
    gd.next_request_id = 2u;
    gd.request_id = 0xffffffffu;
    gd.status = VF3_GDC_OK;
    if (!vf3_flashrom_initialized) {
        vf3_fill(vf3_flashrom, 0xffu, sizeof vf3_flashrom);
        vf3_flashrom_initialized = 1u;
    }
    return saved_service;
}

VF3_RESIDENT_TEXT uint32_t vf3_gd_original_service(void) { return saved_service; }

VF3_RESIDENT_TEXT uint32_t vf3_gd_last_dma_status(void)
{
    poll_cart_dma();
    return gd.dma_status;
}

VF3_RESIDENT_TEXT uint32_t vf3_gd_last_bytes(void)
{
    poll_cart_dma();
    return gd.transferred_bytes;
}

#ifdef VF3_GD_HOST_TEST
void vf3_gd_host_reset(void)
{
    memset((void *)vf3_fake_mmio, 0, sizeof vf3_fake_mmio);
    memset(vf3_fake_guest, 0, sizeof vf3_fake_guest);
    memset(&gd, 0, sizeof gd);
    memset(vf3_flashrom, 0xff, sizeof vf3_flashrom);
    vf3_flashrom_initialized = 1u;
    memset((void *)vf3_bios_error_args, 0, sizeof vf3_bios_error_args);
    gd.next_request_id = 2u;
    gd.request_id = 0xffffffffu;
    gd.status = VF3_GDC_OK;
}

volatile uint32_t *vf3_gd_host_words(uint32_t address)
{
    return GUEST_WORDS(address);
}

uint32_t vf3_gd_host_call(uint32_t r4, uint32_t r5, uint32_t r6, uint32_t r7)
{
    return vf3_gd_syscall_handler(r4, r5, r6, r7);
}

void vf3_gd_host_complete_dma(void)
{
    REG32(SB_GDST) = 0u;
}

uint32_t vf3_gd_host_bios_call(uint32_t vector, uint32_t r4, uint32_t r5,
                               uint32_t r6, uint32_t r7)
{
    switch (vector) {
    case 0xb0u: return vf3_bios_sysinfo_handler(r4,r5,r6,r7);
    case 0xb4u: return r4 == 0u ? 0xa0100020u : 0u;
    case 0xb8u: return vf3_bios_flashrom_handler(r4,r5,r6,r7);
    case 0xe0u: return vf3_bios_system_error_handler(r4,r5,r6,r7);
    default: return (uint32_t)-1;
    }
}
#endif
