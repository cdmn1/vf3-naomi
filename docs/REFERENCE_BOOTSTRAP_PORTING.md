# Applying the Ikaruga / Daytona NAOMI bootstrap lessons to VF3

## Why the v287 chainload is being replaced

The v287 path is still a KOS application loaded by the normal NAOMI executable descriptor. It installs the VF3 GD-ROM service bridge, stages and verifies the retail executable, then enters a resident chainloader. That chainloader switched execution to the P2 alias of the resident image and patched four literals/call targets in retail `1ST_READ.BIN` for diagnostic hooks.

That is not the same startup architecture as the successful Ikaruga and Daytona USA 2001 reference images. Their own bootstrap code prepares the environment and transfers directly to the original retail executable. The reference handoff does not need to rewrite the retail executable's startup instructions.

## Facts verified from both reference images

Both images use the same descriptor arrangement:

- source offset: `0x1000`
- load destination: `0x0C020000`
- entry point: `0x0C028000` (destination + `0x8000`)
- the entry stub begins at file offset `0x9000`
- the entry stub sets `SR=0x400000F0` before its copy/setup work
- it copies its bootstrap code to P1 RAM at `0x8C001000`
- it copies the first `0x8000` loaded bytes to `0x8C008000`
- it installs a temporary stack at `0x8C00F400` and enters its custom startup routine

The copied `0x8000`-byte prefix is **not** an exception-vector table. The structural comparison found only 256 non-zero bytes in each prefix. The two prefixes differ in 42 bytes, concentrated in the early header area. The words sampled at `0x8C00F400`, `0x8C00F500`, `0x8C00F800` and `0x8C00FA00` are all zero in both references.

Both custom startup routines install BIOS service vectors before entering the game. Both ultimately use the same final SH-4 state:

- `SR = 0x600000F0`
- `VBR = 0x8C00F400`
- `FPSCR = 0x00040001`
- `SP = 0x8C00F000`
- `r0-r7 = 0`
- entry at `0x8C010000`

The detailed byte-level comparison is generated as `COPIED_PREFIX_COMPARISON.md` by the reference-analysis workflow.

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

## First implementation change

`reference_handoff.S` is now the active `vf3_gd_chainload` implementation. It:

1. executes from the resident P1 mapping at `0x8D000000`, like the reference bootstrap's P1 execution model, rather than jumping into the resident P2 alias
2. masks interrupts with `SR=0x400000F0` **before** replacing the KOS stack
3. installs the reference temporary stack at `0x8C00F400`
4. copies the already verified retail executable from the staging buffer to `0x8C010000`
5. invalidates the executable's data and instruction cache lines
6. preserves the existing NAOMI VBR/vector region; it does not copy the generic Dreamcast IP prefix
7. jumps directly to the unmodified retail `1ST_READ.BIN` using the common reference final register state

The previous P2 chainloader is retained as `vf3_gd_chainload_legacy_p2` for comparison and rollback. It is no longer the function called by the KOS client.

## Scope of this first revision

This is the first reference-aligned handoff revision, not yet a fully standalone `0x0C020000` descriptor-loaded VF3 bootstrap. KOS remains the proven first-stage loader and asset staging environment. The immediate change removes the unsupported P2 execution transition and all diagnostic patches to the retail executable while adopting the verified reference interrupt/stack/register ordering.

A separate descriptor-loaded bootstrap should only replace KOS after its startup requirements and VF3-specific hardware initialization have been established from the reference comparisons and VF3 executable analysis. No Ikaruga/Daytona game-specific transfer code is to be copied into VF3.
