# Applying the Ikaruga / Daytona NAOMI bootstrap lessons to VF3

## Why the v287 chainload is being replaced

The v287 path is still a KOS application loaded by the normal NAOMI executable descriptor. It installs the VF3 GD-ROM service bridge, stages and verifies the retail executable, then enters a resident chainloader. That chainloader switched execution to the P2 alias of the resident image and patched four literals/call targets in retail `1ST_READ.BIN` for diagnostic hooks.

That is not the same startup architecture as the successful Ikaruga and Daytona USA 2001 reference images. Their own bootstrap code prepares the environment and transfers directly to the original retail executable. The reference handoff does not need to rewrite the retail executable's startup instructions.

## Facts verified from both reference images

Both images use the same descriptor arrangement:

- source offset: `0x1000`
- load destination: `0x0C020000`
- entry point: `0x0C028000` (destination + `0x8000`)
- entry stub starts at file offset `0x9000`
- entry stub sets `SR=0x400000F0`
- it copies its startup code to `0x8C001000` (Ikaruga: `0x34F4`
  bytes; Daytona: `0x43B8` bytes)
- it copies the `0x8000`-byte prefix from the descriptor load base to
  `0x8C008000`
- it installs a temporary stack at `0x8C00F400`
- it jumps to a custom startup routine at `0x8C00185C` (Ikaruga) or
  `0x8C001F34` (Daytona)

The copied prefix is mostly zero (256 non-zero bytes in each image). In
particular, the sampled words at `0x8C00F400`, `0x8C00F500`,
`0x8C00F800` and `0x8C00FA00` are zero in both images. This directly
contradicts the earlier VF3 assumption that the NAOMI-provided VBR region
must be preserved. The reference startup deliberately replaces that region
with the copied prefix and establishes its own runtime afterward.

The custom startup routine is a substantial part of the boot architecture,
not merely a CPU-state epilogue. Both routines perform further memory and
board initialization, install BIOS service vectors, configure NAOMI/Holly/TA
registers, wait for hardware status, perform a game-specific transfer, and
then enter the retail executable.

Both references ultimately enter the retail executable with:

- `SR = 0x600000F0`
- `VBR = 0x8C00F400`
- `FPSCR = 0x00040001`
- `SP = 0x8C00F000`
- `r0-r7 = 0`

The common final CPU state is only the last step; reproducing it without the
preceding custom startup is not equivalent to reproducing the reference
bootstrap.

## What is and is not portable

Portable architectural lessons:

- use a deliberate NAOMI startup/handoff layer rather than trying to resume the retail Dreamcast Bootstrap 2 path
- mask interrupts before replacing the current stack
- install the BIOS service vectors expected by the retail program
- enter the original executable with the reference CPU register state
- keep the original retail executable intact unless a proven requirement demands patching

Not portable without further VF3-specific evidence:

- the game-specific data tables and memory initialization destinations
- their transfer of a cartridge payload from `0xAD100000` to `0xFEF10000`
- the reference games' cart PIO routines and game-specific transfer payloads

The common `A070` cart-controller register sequence is present in both
references and is now reimplemented in the native VF3 bootstrap; it is
distinguished below from those game-specific routines.

VF3 uses a packed NetDIMM asset image and the existing GD-ROM syscall/Holly DMA bridge. Its asset transport must remain VF3-specific.


## Reuse inventory: existing working components

The native VF3 bootstrap should reuse these existing project components rather
than reimplementing them:

| Existing component | Reuse in the native bootstrap |
|---|---|
| `tests/naomi_gdrom_syscall_probe/gdrom_syscall.c` | Keep the resident GD-ROM/NetDIMM service implementation. It already translates FAD ranges through the VF3 asset map, splits transfers into bounded Holly DMA chunks, validates destination RAM, tracks completion, and implements the BIOS-facing GD-ROM calls. It is freestanding apart from its three diagnostic/font hooks. |
| `tests/naomi_gdrom_syscall_probe/syscalls.S` | Reuse the SH-4 BIOS-vector call wrappers for BC service operations. |
| `tests/naomi_gdrom_syscall_probe/exception_diag.c` and its assembly helpers | Reuse the resident diagnostic renderer/exception monitor where it is useful; do not make successful boot depend on serial output. |
| `tests/naomi_gdrom_syscall_probe/gdrom_syscall_client.c` | Reuse its proven resident-blob placement convention: write through the P2 alias at `0xAD000000`, then invalidate the corresponding P1 D-cache and I-cache ranges. The native bootstrap needs a freestanding copy of this small operation, not the KOS client wrapper itself. |
| `tools/generate_resident_offsets.py` | Reuse symbol-derived resident function addresses; do not hardcode offsets that can change when the shim is rebuilt. |
| `tools/generate_vf3_asset_map_header.py`, `tools/pack_vf3_assets.py`, and `tools/append_vf3_assets_to_naomi_rom.py` | Keep the existing 411-entry FAD map and retail asset packing format unchanged. |
| `tests/naomi_gdrom_syscall_probe/RETAIL_LOADCHECK_README.md` and the existing load/hash checks | Preserve the verified 1ST_READ.BIN FAD/sector/size/hash contract. |

The retail executable is already identified by the existing map as FAD
548574, 576 sectors, 1,179,648 bytes. The native bootstrap should continue
loading it to safe staging RAM, verify the expected bytes, copy it to
`0x8C010000`, invalidate its instruction/data cache range, and only then
perform the retail handoff. This avoids changing the working transport path
while replacing only the failed KOS-first-stage architecture.

## Reference behaviour to reimplement, not transplant

The reference images establish a repeatable descriptor contract. KOS
`naomibintool` already knows the NAOMI header structure and can package a
raw payload at load address `0x0C020000` with entry `0x0C028000`; its
header writes the normal and test descriptors together. Use that tool rather
than maintaining a second hand-written header serializer.

The new payload should follow the reference entry sequence:

1. Start at `0x0C028000`.
2. Mask interrupts with `SR=0x400000F0`.
3. Copy the entry/bootstrap image to `0x8C001000`.
4. Copy the 0x8000-byte descriptor-loaded prefix to `0x8C008000`.
5. Establish the temporary stack at `0x8C00F400`.
6. Enter the copied startup code, which installs the VF3 BIOS/GD-ROM vectors,
   loads the resident bridge and original retail executable, and performs the
   final register-state handoff.

A separate requirement surfaced in the v325 black-screen test: a descriptor-loaded
bare-metal program cannot assume that KOS has already selected a display mode.
The old diagnostic renderer reads the PVR framebuffer registers and intentionally
draws nothing when those registers do not describe a valid mode. The native
bootstrap now performs the bare-metal equivalent of
`vid_set_mode(DM_640x480_VGA, PM_RGB565)` before calling the resident renderer.
It configures FB_CFG_1/2, render modulo, framebuffer size, vertical interrupt,
interlace, border, scan/clock, bitmap window, framebuffer base, and the NAOMI
VGA cable bits. It then paints a direct blue/white/green framebuffer checkpoint
before copying or invoking the resident bridge. This separates failure to enter
the descriptor-loaded bootstrap from failures later in the resident or GD-ROM
path.

The following hardware register operations are the same in the
Ikaruga and Daytona disassemblies and have been reimplemented in the independent VF3 bootstrap:

- G1 DMA setup: write 0 to `0xFFA00020`, `0x1201` to
  `0xFFA0002C`, and `0x8201` to `0xFFA00040`; poll the final register
  for `0x8201` with the reference's bounded wait.
- Board handshake: write `0x6155405F` to `0xA05F6C8C`, zero to
  `0xA05F6C10`, `0xC3500000` to `0xA05F6C80`, then 1 to
  `0xA05F6C14`; wait until bit 0 of `0xA05F6C18` clears, with a bounded wait.
- Common cart-controller setup: clear `0xA05F7414`, write `0x4000` to
  `0xA05F6900`, set bit 0 at `0xA0702C00`, write `0x8000` to 64
  `0xA0700000 + n*0x80` locations, initialize `0xA070289C`,
  `0xA07028A4`, `0xA07028B4`, and `0xA07028BC`, wait for bits
  `0x11` at `0xA05F688C` to clear, then write `0x20F` to
  `0xA0702800`.
- Final retail CPU state: `SR=0x600000F0`, `VBR=0x8C00F400`,
  `FPSCR=0x00040001`, `SP=0x8C00F000`, and `r0-r7=0`.

These common register sequences are implemented in
`tests/naomi_gdrom_syscall_probe/native_startup.c`. All hardware status waits
are bounded in the VF3 version. The surrounding startup still contains
game-specific data tables and transfer work; those are not transplanted.

Do not reuse the reference games' cart PIO transfer functions, their
`A070` payload transfer to `0xFEF10000`, or their game-specific register
tables as VF3 code. VF3 has its own NetDIMM asset map and already-tested GD-DMA
transport. KOS remains the build toolchain, but is no longer the descriptor's
first-stage runtime.

## Native bootstrap implementation

The standalone implementation now lives alongside the proven VF3 resident
bridge:

- `tests/naomi_gdrom_syscall_probe/native_entry.S`: descriptor entry stub, protected interrupt state, code
  relocation to `0x8C001000`, 0x8000-byte prefix copy to `0x8C008000`, and
  temporary stack setup.
- `tests/naomi_gdrom_syscall_probe/native_startup.c`: freestanding VF3 startup, shared reference hardware
  initialization, resident bridge placement, retail FAD DMA read, SHA-256
  verification, and copy to the original retail entry address.
- `tests/naomi_gdrom_syscall_probe/native_enter_retail.S`: final CPU-state handoff matching both references.
- `tests/naomi_gdrom_syscall_probe/native_bootstrap.ld`: constrains the copied code to the available
  `0x7000`-byte window and rejects BSS that would need an uninitialized
  runtime.
- `tools/build_naomi_native_bootstrap.py`: builds the descriptor-loaded
  payload and verifies both duplicated descriptors, entry points, payload
  bytes, and resident image placement.
- `tests/naomi_gdrom_syscall_probe/retail_hash.c`: the same SHA-256 verifier used by the earlier KOS
  load-check probe, now shared with the native bootstrap.

The descriptor payload places a zero-filled 0x8000-byte prefix first,
the bootstrap at payload offset 0x8000, and the existing resident bridge at
payload offset 0x10000 (source address `0x0C030000`). The prefix is still
copied to `0x8C008000`, matching the reference entry path. The VF3 retail
disassembly directly references the exception/vector area beginning at
`0x8C00E000`, which its own startup initializes; it has no direct references
to the lower `0x8C008000`-`0x8C00DFFF` prefix data. The Ikaruga-only
`0x8C008800` scratch buffer is not used by VF3.

The bridge is copied to its existing reserved P2 destination at
`0xAD000000`; its FAD table remains the generated 411-entry VF3 map. The
original `1ST_READ.BIN` is read from FAD 548574 for 576 sectors into
`0x8D100000`, hash-checked, copied through an explicit SH-4 P2-to-P2 routine
from `0xAD100000` to `0xAC010000` (the uncached alias of
`0x8C010000`), then cache-invalidated at `0x8C010000` before entry.

The CI build is two-pass: it first measures the native base image, then
rebuilds the resident map with the exact sector-aligned append offset for that
native image and asserts that the ROM length is unchanged. The resulting
native base package contains no commercial game assets; the existing local
PowerShell asset packer selects it automatically and appends the user's local
VF3 files.

CI run 325 compiled the first native-bootstrap draft, but the user tested
both its asset-appended image and its standalone base and reported an immediate
black screen. That result exposed the missing standalone video-mode setup; v325
is rejected as a bootable image.

CI run 326 compiled the corrected bootstrap, confirmed an empty
undefined-symbol list, verified the normal and test descriptors both load at
`0x0C020000` with entry `0x0C028000`, and checked the generated code and
descriptor layout. The copied bootstrap is 2,516 bytes; the resident bridge is
266,428 bytes; the base ROM is 337,920 bytes, with the asset payload base fixed
at `0x52800`. The v326 image now initializes the NAOMI VGA framebuffer and
draws its early checkpoint before touching the resident bridge.

This remains build and structural validation, not a boot-success claim. The
standalone v326 base is the next required Flycast test; it contains no
commercial game assets, so a later GD-ROM/retail-load failure is expected.
Only after its initial diagnostic screen is visible should the full local VF3
asset image be assembled and tested.
