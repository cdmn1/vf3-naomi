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
ROM's actual sector-aligned end, and appends the payload. `MOVIE_B.SFD` remains
included.

Python 3 is required. The completed image is written to the current PowerShell
folder as `vf3-naomi-chainload-vNN.bin` (unless `-OutputPath` is supplied).
The complete image is approximately 306.76 MiB, within the 512 MiB NetDIMM
capacity. Temporary extraction and payload files are removed automatically.

## Flycast test

Load the resulting combined image as a NAOMI NetDIMM image. The diagnostic
screen should first show the existing DMA/PIO checks passing, followed by:

- `IP.BIN BOOT AREA: PASS`
- `RETAIL 1ST_READ LOAD: PASS`
- `1ST_READ SHA256: MATCH`

After displaying the successful result for approximately three seconds, the
resident high-RAM chainloader:

1. Installs and verifies a BSD-licensed replacement Dreamcast IP.BIN template
   at `0x8C008000`.
2. Masks interrupts **before overwriting the running NAOMI application**, so
   timer/IRQ handlers cannot return into code replaced by the retail image.
3. Copies the verified 1,179,648-byte retail executable from staging RAM to
   its Dreamcast load address, `0x8C010000`, and copies a position-independent
   checkpoint shim into the unused IP.BIN gap at `0x8C00E200`.
4. Invalidates cached lines covering both the IP.BIN boot area and the retail
   executable, then jumps to the copied shim. The shim marks its entry and
   jumps to IP.BIN Bootstrap 2 at `0x8C00E000`. Bootstrap 2 performs its own
   cache, stack, SR, VBR, and FPSCR setup, then transfers control to retail
   `1ST_READ.BIN` at `0x8C010000`.
   Bootstrap 1 is deliberately bypassed: the replacement template's Bootstrap
   1 includes extra Dreamcast BIOS-vector calls (including `0x8C0000E0`), while
   this target is running under the NAOMI BIOS and supplies only the GD-ROM
   service bridge needed by the retail executable.

**Handoff findings:** the earlier exception-monitor vector at
`0x8C00F500` / `0x8C00F800` overlapped Bootstrap 2 and has been removed.
That correction alone did not resolve the red screen in v239.

The exact SH-4 disassembly of the pinned IP template is included as
`ip-template-bootstrap-disassembly.txt`. It shows that Bootstrap 1 contains
additional initialization code and a conditional indirect call through the
Dreamcast BIOS vector at `0x8C0000E0`. The NAOMI target does not provide the
Dreamcast BIOS environment that this path expects. The chainloader therefore
enters Bootstrap 2 directly. Bootstrap 2 independently establishes the
cache, stack, SR, VBR, and FPSCR state before calling retail `1ST_READ.BIN`.

A successful GitHub build confirms compilation and packaging, not execution.
The chainload screen uses assembly-only markers; no serial connection is
required. Each marker occupies a separate framebuffer offset:

- Red at offset 0: resident chainloader entered.
- White at 256: temporary stack pointer installed.
- Yellow at 320: interrupts masked.
- Green at 384: first word read from the retail staging buffer.
- Cyan at 448: first word written to the retail load destination.
- Magenta at 512: destination read-back matched the source word.
- Red at 1024: first-word read-back mismatch.
- White at 640: full 1,179,648-byte retail executable copy completed.
- Yellow at 576: shim copied and Bootstrap 2 entry pointer patched.
- Green at 704: Bootstrap 2 reached the retail-entry wrapper.
- Cyan at 768: IP.BIN cache invalidation completed.
- Magenta at 832: retail executable cache invalidation completed.
- White at 896: copied shim began executing.
- Blue at 960: immediately before jumping to the copied shim.

The first-word checkpoints use fixed RAM scratch rather than the temporary
stack, so they do not depend on stack pushes to preserve registers. The full
copy has a single completion marker; if it is absent after the first-word
checkpoints pass, the remaining fault is inside the bulk copy itself.

The resident GD-ROM bridge remains in `0x8D000000–0x8D030000` so subsequent
retail GD-ROM requests can be serviced if startup reaches them. Even a
successful transition into the game executable would not yet prove later GDFS,
audio, input, or full runtime compatibility.

No serial connection is required. No commercial game assets are committed to
the repository or included in GitHub Actions artifacts.

The embedded replacement IP template is from Dreamcast-Projects/makeip and is
distributed under the BSD 2-Clause License. See `THIRD_PARTY_NOTICES.txt`.
