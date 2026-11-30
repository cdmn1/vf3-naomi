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
