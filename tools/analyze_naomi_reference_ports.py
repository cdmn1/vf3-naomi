#!/usr/bin/env python3
"""Read-only structural reconnaissance (SH-4 little-endian disassembly workflow) and NAOMI boot-header decoding for known-working ROM images.

The tool emits metadata, boot-header decoding, and string/signature inventories.
The companion workflow also extracts and disassembles a 0x2000-byte window at the declared SH-4 entry point.
It does not modify, repack, or redistribute the supplied ROM images.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import math
import pathlib
import struct
from typing import Iterable

SIGNATURES = {
    "ELF": b"\x7fELF",
    "NAOMI": b"NAOMI",
    "SEGA": b"SEGA",
    "KATANA": b"KATANA",
    "GDFS": b"GDFS",
    "GD-ROM": b"GD-ROM",
    "IP.BIN": b"IP.BIN",
    "1ST_READ": b"1ST_READ",
    "KOS": b"KOS",
    "AFS": b"AFS\x00",
    "ADX": b"\x80\x00",
    "CRI": b"CRI",
    "PVRT": b"PVRT",
    "GBIX": b"GBIX",
    "GCIX": b"GCIX",
    "RSD": b"RSD",
    "POL": b".POL",
    "TEX": b".TEX",
    "SFD": b"SFD",
    "MPEG": b"\x00\x00\x01\xba",
    "RIFF": b"RIFF",
    "WAVE": b"WAVE",
    "OggS": b"OggS",
    "ZIP": b"PK\x03\x04",
    "GZIP": b"\x1f\x8b",
}

def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def entropy(data: bytes) -> float:
    if not data:
        return 0.0
    counts = collections.Counter(data)
    n = len(data)
    return -sum((c / n) * math.log2(c / n) for c in counts.values())

def printable_strings(data: bytes, minimum: int = 5) -> list[tuple[int, str]]:
    found: list[tuple[int, str]] = []
    start = None
    for i, b in enumerate(data):
        if 32 <= b <= 126:
            if start is None:
                start = i
        else:
            if start is not None and i - start >= minimum:
                found.append((start, data[start:i].decode("ascii", "replace")))
            start = None
    if start is not None and len(data) - start >= minimum:
        found.append((start, data[start:].decode("ascii", "replace")))
    return found

def signature_hits(data: bytes, sig: bytes, limit: int = 100) -> list[int]:
    hits = []
    pos = 0
    while len(hits) < limit:
        pos = data.find(sig, pos)
        if pos < 0:
            break
        hits.append(pos)
        pos += 1
    return hits

def fmt_offset(n: int) -> str:
    return f"0x{n:08X} ({n:,})"

def inspect_elf(data: bytes, offset: int) -> str:
    if offset + 52 > len(data):
        return f"ELF at {fmt_offset(offset)}: truncated header"
    ident = data[offset:offset + 16]
    elf_class, encoding = ident[4], ident[5]
    endian = "big" if encoding == 2 else "little" if encoding == 1 else "unknown"
    if elf_class != 1 or encoding not in (1, 2):
        return f"ELF at {fmt_offset(offset)}: class={elf_class}, encoding={encoding} (not ELF32)"
    prefix = ">" if encoding == 2 else "<"
    machine = struct.unpack_from(prefix + "H", data, offset + 18)[0]
    entry = struct.unpack_from(prefix + "I", data, offset + 24)[0]
    phoff = struct.unpack_from(prefix + "I", data, offset + 28)[0]
    shoff = struct.unpack_from(prefix + "I", data, offset + 32)[0]
    ehsize, phentsize, phnum = struct.unpack_from(prefix + "HHH", data, offset + 40)
    names = {3: "Intel 80386", 42: "Hitachi SH", 40: "ARM", 20: "PowerPC"}
    lines = [
        f"ELF32 at {fmt_offset(offset)}: endian={endian}, machine={machine} ({names.get(machine, 'unknown')}), entry=0x{entry:08X}",
        f"  e_phoff=0x{phoff:X}, e_shoff=0x{shoff:X}, e_ehsize={ehsize}, e_phentsize={phentsize}, e_phnum={phnum}",
    ]
    if phentsize >= 32 and phnum <= 256 and offset + phoff + phentsize * phnum <= len(data):
        for i in range(phnum):
            p = offset + phoff + i * phentsize
            p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align = struct.unpack_from(prefix + "IIIIIIII", data, p)
            lines.append(
                f"  PHDR[{i}]: type=0x{p_type:X} file={fmt_offset(p_offset)} vaddr=0x{p_vaddr:08X} "
                f"paddr=0x{p_paddr:08X} filesz=0x{p_filesz:X} memsz=0x{p_memsz:X} flags=0x{p_flags:X} align=0x{p_align:X}"
            )
    return "\n".join(lines)

def inspect(path: pathlib.Path, label: str, outdir: pathlib.Path) -> tuple[str, int, str]:
    data = path.read_bytes()
    size = len(data)
    digest = hashlib.sha256(data).hexdigest()
    strings = printable_strings(data)
    report: list[str] = [
        f"# {label}",
        "",
        f"- File: {path.name}",
        f"- Size: {size:,} bytes ({size / (1024 * 1024):.2f} MiB)",
        f"- SHA-256: {digest}",
        f"- 16-byte aligned: {'yes' if size % 16 == 0 else 'no'}",
        f"- 0x1000 aligned: {'yes' if size % 0x1000 == 0 else 'no'}",
        "",
        "## Header bytes",
        "",
        "First 0x200 bytes:",
        "",
        "```",
    ]
    for i in range(0, min(0x200, size), 16):
        chunk = data[i:i + 16]
        report.append(f"{i:08X}: " + " ".join(f"{b:02X}" for b in chunk).ljust(47) + "  " + "".join(chr(b) if 32 <= b <= 126 else "." for b in chunk))
    report.extend(["```", "", "## NAOMI boot-header decode", ""])
    if size < 0x500:
        report.append(f"Image is too short for a 0x500-byte NAOMI header: {size} bytes.")
    else:
        report.append("Raw header words from 0x300 through 0x43F (32-bit little-endian):")
        report.append("")
        report.append("```")
        for off in range(0x300, 0x440, 4):
            value = struct.unpack_from("<I", data, off)[0]
            report.append(f"{off:08X}: {value:08X}")
        report.append("```")
        report.append("")
        # Publicly documented NAOMI ROM conversion notes identify the three
        # little-endian words at 0x360 as executable source offset, load
        # destination, and byte length; 0x420 is the executable entry point.
        src, dst, length = struct.unpack_from("<III", data, 0x360)
        entry = struct.unpack_from("<I", data, 0x420)[0]
        report.extend([
            "### Main executable descriptor (0x360)",
            "",
            f"- Source file offset: 0x{src:08X} ({src:,})",
            f"- Destination RAM address: 0x{dst:08X}",
            f"- Length: 0x{length:08X} ({length:,} bytes)",
            f"- Entry point (0x420): 0x{entry:08X}",
        ])
        if length == 0:
            report.append("- Validation: zero length; descriptor is not a usable executable range.")
        elif src + length > size:
            report.append(f"- Validation: INVALID file range; end 0x{src + length:X} exceeds image size 0x{size:X}.")
        else:
            report.append(f"- File range: 0x{src:08X}..0x{src + length - 1:08X} (within image)")
            report.append(f"- Destination range: 0x{dst:08X}..0x{dst + length - 1:08X}")
            report.append(f"- Entry point inside destination range: {'yes' if dst <= entry < dst + length else 'NO'}")
            exe = data[src:src + length]
            report.append(f"- Extracted executable SHA-256: {hashlib.sha256(exe).hexdigest()}")
            report.append(f"- Extracted executable entropy: {entropy(exe):.3f} bits/byte")
            report.append("- First 128 executable bytes:")
            report.append("")
            report.append("```")
            for i in range(0, min(128, len(exe)), 16):
                chunk = exe[i:i + 16]
                report.append(f"{src + i:08X}: " + " ".join(f"{b:02X}" for b in chunk).ljust(47) + "  " + "".join(chr(b) if 32 <= b <= 126 else "." for b in chunk))
            report.append("```")
        # The second descriptor appears at 0x3C0 in both references; report it
        # independently so its relationship to the primary descriptor is explicit.
        src2, dst2, len2 = struct.unpack_from("<III", data, 0x3C0)
        report.extend([
            "### Secondary descriptor (0x3C0)",
            "",
            f"- Source offset: 0x{src2:08X}",
            f"- Destination: 0x{dst2:08X}",
            f"- Length: 0x{len2:08X}",
            f"- Identical to primary descriptor: {'yes' if (src2, dst2, len2) == (src, dst, length) else 'no'}",
            "",
        ])
        if length and src + length <= size and dst <= entry < dst + length:
            entry_file_offset = src + (entry - dst)
            entry_bytes = data[entry_file_offset:entry_file_offset + 0x100]
            report.extend([
                "### Bytes at declared entry point",
                "",
                f"- Entry RAM address: 0x{entry:08X}",
                f"- Corresponding file offset: 0x{entry_file_offset:08X}",
                f"- Offset within loaded block: 0x{entry - dst:08X}",
                "- First 256 bytes at entry point:",
                "",
                "```",
            ])
            for i in range(0, len(entry_bytes), 16):
                chunk = entry_bytes[i:i + 16]
                report.append(f"{entry_file_offset + i:08X}: " + " ".join(f"{b:02X}" for b in chunk).ljust(47) + "  " + "".join(chr(b) if 32 <= b <= 126 else "." for b in chunk))
            report.extend(["```", ""])
    report.extend(["## Embedded signatures", ""])
    for name, sig in SIGNATURES.items():
        hits = signature_hits(data, sig)
        if hits:
            report.append(f"- **{name}**: {', '.join(fmt_offset(x) for x in hits[:24])}" + (f" (+{len(hits)-24} more)" if len(hits) > 24 else ""))
    elf_offsets = signature_hits(data, SIGNATURES["ELF"], limit=256)
    report.extend(["", "## ELF candidates", ""])
    if elf_offsets:
        for off in elf_offsets:
            report.append(inspect_elf(data, off))
    else:
        report.append("No ELF magic found.")
    report.extend(["", "## Entropy by 64 KiB window", "", "| Offset | Bytes | Shannon entropy |", "|---:|---:|---:|"])
    window = 0x10000
    for off in range(0, size, window):
        chunk = data[off:off + window]
        report.append(f"| {fmt_offset(off)} | {len(chunk):,} | {entropy(chunk):.3f} bits/byte |")
    report.extend(["", "## Printable ASCII strings (first 400 by file offset)", ""])
    for off, value in strings[:400]:
        report.append(f"- {fmt_offset(off)}: `{value[:180]}`")
    if len(strings) > 400:
        report.append(f"- … {len(strings) - 400:,} additional strings omitted from this report.")
    report.extend([
        "",
        "## Initial interpretation checklist",
        "",
        "- The file is treated as a raw Naomi ROM image; no assumed header format is imposed.",
        "- Embedded ELF records are reported with machine type, entry point, and program-header layout when structurally valid.",
        "- Signature and string offsets are evidence for follow-up, not proof that a subsystem is active.",
        "- High-entropy spans may be compressed/encrypted data or packed assets; entropy alone does not identify a codec.",
        "",
    ])
    out = outdir / f"{path.stem}.analysis.md"
    out.write_text("\n".join(report), encoding="utf-8")
    return label, size, digest

def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ikaruga", required=True, type=pathlib.Path)
    ap.add_argument("--daytona", required=True, type=pathlib.Path)
    ap.add_argument("--out", required=True, type=pathlib.Path)
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    results = [
        inspect(args.ikaruga, "Ikaruga Dreamcast-to-Naomi reference", args.out),
        inspect(args.daytona, "Daytona USA 2001 homebrew-to-Naomi reference", args.out),
    ]
    lines = [
        "# Naomi reference port comparison",
        "",
        "| Reference | Raw image size | SHA-256 |",
        "|---|---:|---|",
    ]
    for label, size, digest in results:
        lines.append(f"| {label} | {size:,} bytes ({size / (1024 * 1024):.2f} MiB) | `{digest}` |")
    lines.extend([
        "",
        "## Comparison notes",
        "",
        "Read the two per-image reports before drawing conclusions. In particular, compare:",
        "",
        "1. Whether either image contains a Dreamcast/Katana ELF or other embedded executable container.",
        "2. The location and structure of the first executable-looking region relative to the Naomi ROM header.",
        "3. Whether either port retains Dreamcast disc-oriented strings, GDFS/ISO metadata, or instead uses a Naomi-native asset layout.",
        "4. Whether the image is mostly executable code, embedded files, or high-entropy packed data.",
        "",
        "This report is structural reconnaissance only. It does not claim that a particular boot path or runtime mechanism is proven until the bytes support it.",
        "",
    ])
    (args.out / "REFERENCE_COMPARISON.md").write_text("\n".join(lines), encoding="utf-8")

if __name__ == "__main__":
    main()
