# VF3 NAOMI retail chainload test

This package contains a small NAOMI base ROM, the complete 411-entry FAD map,
and Windows packing helpers. It does not contain the commercial game payload.

## Build the complete image on Windows

1. Extract the compact-map-base ZIP from the GitHub Actions artifact.
2. Open PowerShell in the extracted package folder.
3. Pass either your local original `.7z` archive or the folder containing its
   extracted files:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   # Option A: point directly to the local 7z archive (requires 7-Zip)
   .\build_vf3_netdimm_image.ps1 -AssetsPath "D:\VF3\dc-vf3tb-usa.7z"

   # Option B: use an already-extracted local assets folder
   .\build_vf3_netdimm_image.ps1 -AssetsPath "D:\VF3\ExtractedAssets"
   ```

The script uses only files already on your PC. For a 7z archive it extracts
locally using an installed 7-Zip; for a folder it searches recursively. It
verifies every asset against the checked-in manifest, packs all 411 included
files (excluding only `MOVIE_A.SFD`), derives the payload offset from the base
ROM's actual sector-aligned end, and appends the payload. `MOVIE_B.SFD` and
`RELOAD.BIN` remain included.

Python 3 is required. The completed image is written to the current PowerShell
folder as `vf3-naomi-chainload-vNN.bin` (unless `-OutputPath` is supplied).
The complete image is approximately 306.76 MiB and requires the 512 MiB
NetDIMM; it will not fit on the 256 MiB module. Temporary extraction and
payload files are removed automatically.

## Expected pre-handoff screen

Load the resulting combined image as a NAOMI NetDIMM image. The diagnostic
screen should first show the existing DMA/PIO checks passing, followed by:

- `BIOS SERVICE VECTORS: B0/B4/B8/BC/C0/E0`
- `NAOMI VBR VECTOR AREA: PRESERVED`
- `RETAIL 1ST_READ LOAD: PASS`
- `1ST_READ SHA256: MATCH`

After displaying the successful result for approximately three seconds, the
resident chainloader takes over. A successful GitHub build confirms
compilation and packaging, not execution.

## Reference-style NAOMI handoff

The v293 handoff is a first reference-aligned revision. It keeps KOS as the
proven first-stage loader and asset staging environment, but replaces the
legacy P2 chainloader with a P1-resident handoff modelled on the successful
Ikaruga and Daytona startup sequence.

Reference-image analysis confirmed that both use a NAOMI descriptor with
source `0x1000`, destination `0x0C020000`, and entry `0x0C028000`.
Their entry stubs set `SR=0x400000F0` before their startup work, then run
custom startup code from P1 RAM. Both ultimately enter the original retail
executable with `SR=0x600000F0`, `VBR=0x8C00F400`,
`FPSCR=0x00040001`, and `SP=0x8C00F000`.

The reference images also copy a 0x8000-byte prefix to
`0x8C008000`. Analysis shows that prefix contains only 256 non-zero bytes
and its VBR-relative exception/IRQ slots are zero in both images. It is not
a populated exception-vector table. Their full custom startup sequence is
responsible for establishing the runtime before game entry. VF3 does not
copy a generic Dreamcast IP prefix as a partial step; this KOS-stage path
keeps the existing NAOMI vector area intact until VF3's own startup code
initializes its vectors.

The active VF3 handoff now:

- executes from the resident P1 mapping at `0x8D000000`; it does not jump
  into the resident P2 alias
- sets `SR=0x400000F0` to mask interrupts **before** replacing the KOS stack
- installs the reference temporary stack at `0x8C00F400`
- copies the verified 1,179,648-byte retail executable from staging RAM
  `0xAD100000` to `0x8C010000`
- does not patch the retail executable's first-stage or second-stage
  literals/call targets; `1ST_READ.BIN` is entered unmodified
- invalidates the retail executable's data and instruction cache lines
- sets the common final SH-4 state and jumps directly to
  `1ST_READ.BIN` at `0x8C010000`

BIOS services are installed before handoff:
  - **B0:** synthetic eight-byte system ID, matching the working Ikaruga
    reference strategy. The optional icon selector returns unsupported.
  - **B4:** Naomi ROM-font pointer `0xA0100020`; lock/unlock selectors are
    no-op success.
  - **B8:** RAM-backed 128 KiB FlashROM with partition info, read, one-way
    writes, and erase operations.
  - **BC/C0:** resident GD-ROM-to-NetDIMM Holly DMA bridge.
  - **E0:** fatal system-error trap.

This is not yet a standalone descriptor-loaded VF3 bootstrap. A separate
`0x0C020000` VF3 bootstrap would require porting the remaining shared startup
requirements without transplanting Ikaruga/Daytona-specific cart-transfer
code. That work remains separate from this first P1 handoff change.

**FlashROM limitation:** B8 storage is currently a session-local RAM
emulation. VF3 can read, write, and erase it during the session, but saved
settings will not persist across power cycles. The system ID is synthetic,
not the cabinet's unique ID.

## On-screen handoff markers

The chainloader uses assembly-only markers; no serial connection is required.
Each marker occupies a separate framebuffer offset:

- Red at offset 0: resident P1 handoff entered.
- Yellow at 320: interrupts masked with the reference startup SR.
- White at 256: immediately before replacing the KOS stack.
- Cyan at 288: temporary reference stack at `0x8C00F400` installed.
- Green at 384: first word read from retail staging RAM.
- Cyan at 448: first word written to the retail load destination.
- Magenta at 512: destination read-back matched the source word.
- White at 640: full 1,179,648-byte retail executable copy completed.
- Yellow at 576: NAOMI VBR/vector area left untouched.
- Cyan at 768: retail executable cache invalidation completed.
- Magenta at 832: cache-array instruction-fetch delay completed.
- Blue at 960: immediately before installing the final CPU state and
  transferring directly to unmodified retail `1ST_READ.BIN`.

The resident image now spans the 128 KiB FlashROM backing store in addition to
its code and diagnostic data. The GD-ROM bridge and FlashROM state remain in
reserved high RAM; the KOS heap is capped below `0x8D000000`.

No commercial game assets are committed to the repository or included in
GitHub Actions artifacts. The base artifact is intentionally compact; append
your own local asset pack using the supplied PowerShell helper.

The build no longer embeds or copies a Dreamcast IP template. The original
Naomi VBR/vector area is preserved for the retail handoff.
