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
2. Copies the verified 1,179,648-byte retail executable from staging RAM to
   its Dreamcast load address, `0x8C010000`.
3. Invalidates cached lines covering both the IP.BIN boot area and the retail
   executable.
4. Masks interrupts and transfers control directly to IP.BIN Bootstrap 2 at
   `0x8C00E000`. Bootstrap 2 performs its own cache, stack, SR, VBR, and FPSCR
   setup, then transfers control to retail `1ST_READ.BIN` at `0x8C010000`.
   Bootstrap 1 is deliberately bypassed: the replacement template's Bootstrap
   1 includes extra Dreamcast BIOS-vector calls (including `0x8C0000E0`), while
   this target is running under the NAOMI BIOS and supplies only the GD-ROM
   service bridge needed by the retail executable.

**Important handoff correction:** the previous chainload builds installed an
exception-monitor vector at `0x8C00F500` / `0x8C00F800`, which overlaps
Dreamcast IP.BIN Bootstrap 2 at `0x8C00E000–0x8C00FFFF`. That overwrote part
of Bootstrap 2 before it could run and explains the repeated red-screen
results. The current handoff path no longer calls that monitor setup and
preserves Bootstrap 2 intact. The on-screen diagnostic now labels this
`BOOTSTRAP 2: PRESERVED`.

A successful GitHub build only confirms that the image compiled and packaged;
it does not prove that the bootstrap or game will run. There is no on-screen
checkpoint after the final jump, so a black/red screen still means the retail
handoff has not been verified. This is the first build with the identified
Bootstrap 2 overwrite removed; the next Flycast run is the decisive test of
whether the IP.BIN bootstrap reaches the retail executable.

The resident GD-ROM bridge remains in `0x8D000000–0x8D030000` so subsequent
retail GD-ROM requests can be serviced if startup reaches them. Even a
successful transition into the game executable would not yet prove later GDFS,
audio, input, or full runtime compatibility.

No serial connection is required. No commercial game assets are committed to
the repository or included in GitHub Actions artifacts.

The embedded replacement IP template is from Dreamcast-Projects/makeip and is
distributed under the BSD 2-Clause License. See `THIRD_PARTY_NOTICES.txt`.
