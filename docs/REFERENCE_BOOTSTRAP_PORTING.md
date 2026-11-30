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

- Ikaruga's or Daytona's game-specific `A070` register programming
- their transfer of a cartridge payload from `0xAD100000` to `0xFEF10000`
- their different memory initialization routines and game-specific hardware setup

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

The following hardware sequences are byte-for-byte equivalent in the
Ikaruga and Daytona disassemblies and are candidates for a small, independent
VF3 implementation:

- G1 DMA setup: write 0 to `0xFFA00020`, `0x1201` to
  `0xFFA0002C`, and `0x8201` to `0xFFA00040`; poll the final register
  for `0x8201` with the reference's bounded wait.
- Board handshake: write `0x6155405F` to `0xA05F6C8C`, zero to
  `0xA05F6C10`, `0xC3500000` to `0xA05F6C80`, then 1 to
  `0xA05F6C14`; poll bit 0 of `0xA05F6C18` with a bounded wait.
- Final retail CPU state: `SR=0x600000F0`, `VBR=0x8C00F400`,
  `FPSCR=0x00040001`, `SP=0x8C00F000`, and `r0-r7=0`.

These sequences are supported by both references, but their use in VF3 still
requires integration validation. The surrounding startup contains additional
game-specific work; it must not be reduced to only these three sequences.

Do not reuse the reference games' cart PIO transfer functions, their
`A070` payload transfer to `0xFEF10000`, or their game-specific register
tables as VF3 code. VF3 has its own NetDIMM asset map and already-tested GD-DMA
transport. Likewise, do not use the KOS application as the descriptor's
first-stage runtime: KOS remains useful as the build toolchain and as a source
of tested components, but v293 demonstrated that a KOS-first-stage
chainloader is not the reference architecture.

## v293 result and next implementation

v293 used a P1-resident handoff and matched the references' final CPU state,
but it still entered through the KOS application. It did not perform the
reference descriptor-loaded entry stub, did not copy the 0x8000-byte prefix,
and did not run the custom startup routine before entering VF3. The user
reported the same red screen as v287.

The v293 attempt also preserved the VBR region, based on the earlier
incorrect assumption that the references relied on NAOMI-provided vectors.
The actual reference images overwrite that region with the copied prefix.
This must be corrected in the next architecture.

The next implementation is therefore a standalone descriptor-loaded VF3
bootstrap. It must:

1. use a NAOMI descriptor at `0x360`/`0x3C0` with source `0x1000`,
   destination `0x0C020000`, and entry `0x0C028000`
2. copy its own startup code to `0x8C001000` and a deliberate prefix to
   `0x8C008000`
3. establish a bare-metal VF3 startup environment, including the BIOS
   vectors and required NAOMI board initialization
4. install/load the VF3-specific GD-ROM/NetDIMM bridge and asset map
5. load the original retail `1ST_READ.BIN` and enter it with the verified
   final CPU state

The reference transfer from `0xAD100000` to `0xFEF10000` is
game-specific and must not be transplanted into VF3 without evidence.
