# VF3 NAOMI retail chainload test

This package contains a small NAOMI base ROM, the complete 411-entry FAD map,
and Windows packing helpers. It does not contain the commercial game payload.

## Build the complete image on Windows

1. Extract the compact-map-base ZIP from the GitHub Actions artifact.
2. Open PowerShell in the extracted package folder.
3. The simplest route is to run the builder with no arguments. It downloads the
   project's existing shared Dropbox asset ZIP and extracts only the 411 files
   listed in the manifest:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   .\build_vf3_netdimm_image.ps1
   ```

   The Dropbox ZIP is the same user-supplied asset pack already used by the
   project's CI packaging check. The download stays on your PC; no game assets
   are uploaded to GitHub or included in the base artifact.

4. Alternatively, pass a local original `.7z` archive, a ZIP archive, or the
   folder containing its extracted files:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass
   # Option A: point directly to the local 7z archive (requires 7-Zip)
   .\build_vf3_netdimm_image.ps1 -AssetsPath "D:\VF3\dc-vf3tb-usa.7z"

   # Option B: use an already-extracted local assets folder
   .\build_vf3_netdimm_image.ps1 -AssetsPath "D:\VF3\ExtractedAssets"
   ```

Automatic mode downloads the shared ZIP directly from Dropbox to your PC; the
game assets are never uploaded to GitHub. For a local `.7z` archive it extracts
with an installed 7-Zip; for a local ZIP it uses Python's ZIP support; for an
extracted folder it searches recursively. It verifies every asset against the
checked-in manifest, packs all 411 included files (excluding only
`MOVIE_A.SFD`), derives the payload offset from the base ROM's actual
sector-aligned end, and appends the payload. `MOVIE_B.SFD` and `RELOAD.BIN`
remain included.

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

## Reference bootstrap findings and current VF3 limitation

The v293 P1 handoff was a failed experiment: it produced the same red screen
as v287. It must not be described as a successful reproduction of the
Ikaruga/Daytona startup architecture.

The actual reference disassemblies show a larger bootstrap sequence:

- The NAOMI descriptor loads a block from file offset `0x1000` to
  `0x0C020000`, then enters at `0x0C028000`.
- The entry stub copies approximately `0x34F4` bytes (Ikaruga) or
  `0x43B8` bytes (Daytona) from the entry region to `0x8C001000`.
- It copies the `0x8000`-byte prefix from `0x0C020000` to
  `0x8C008000`. The sampled VBR/vector-area words at
  `0x8C00F400`, `0x8C00F500`, `0x8C00F800` and `0x8C00FA00`
  are zero in both references. Therefore the earlier VF3 assumption that
  those NAOMI-provided contents must be preserved was wrong.
- It sets a temporary stack at `0x8C00F400` and enters a custom startup
  routine at `0x8C00185C` (Ikaruga) or `0x8C001F34` (Daytona).
- That startup performs additional memory and board initialization,
  installs BIOS service vectors, configures NAOMI/Holly/TA registers,
  performs hardware waits and game-specific data transfer, and only then
  transfers control to the retail executable with the common final CPU state.

The shared final state alone is not the bootstrap. v293 only changed the
last handoff stage: it continued to use KOS as the first-stage runtime,
omitted the reference custom startup, and entered the retail executable
after copying it to `0x8C010000`. It also preserved the VBR region instead
of reproducing the references' zero-prefix copy. Its unchanged red-screen
result confirms that this partial approach has not solved startup.

The next implementation must be a genuine descriptor-loaded NAOMI bootstrap
with its own startup path. The Ikaruga/Daytona game-specific transfer from
`0xAD100000` to `0xFEF10000` must not be copied blindly into VF3; VF3
needs its own NetDIMM GD-ROM bridge, asset map and retail executable load.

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
