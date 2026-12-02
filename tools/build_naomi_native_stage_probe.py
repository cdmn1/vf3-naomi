#!/usr/bin/env python3
"""Package a minimal bare-metal native-entry/PVR initialization probe."""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
import subprocess
from pathlib import Path

HEADER_BYTES = 0x1000
LOAD_ADDRESS = 0x0C020000
ENTRY_ADDRESS = 0x0C028000
PREFIX_BYTES = 0x8000
SECTOR_BYTES = 2048


def build(bootstrap: Path, naomibintool: Path, output: Path,
          payload_output: Path, version: str) -> dict:
    code = bootstrap.read_bytes()
    if not code or len(code) & 3:
        raise ValueError("bootstrap must be non-empty and 4-byte aligned")
    if len(code) > 0x7000:
        raise ValueError(f"bootstrap exceeds the reference copy window: {len(code)}")

    payload = bytearray(PREFIX_BYTES + len(code))
    payload[PREFIX_BYTES:] = code
    payload.extend(b"\\0" * ((-len(payload)) % SECTOR_BYTES))
    payload_output.parent.mkdir(parents=True, exist_ok=True)
    payload_output.write_bytes(payload)
    output.parent.mkdir(parents=True, exist_ok=True)

    subprocess.run([
        str(naomibintool), "build", str(output),
        "-d", "CDMN", "-t", f"VF3 NATIVE PVR {version}"[:32],
        "-b", f"{payload_output}:0x{LOAD_ADDRESS:08x}",
        "-s", f"0x{ENTRY_ADDRESS:08x}",
    ], check=True)

    # Work around naomibintool's file:address parsing bug.
    with output.open("r+b") as fp:
        fp.seek(0x364)
        fp.write(struct.pack("<I", LOAD_ADDRESS))
        fp.seek(0x3C4)
        fp.write(struct.pack("<I", LOAD_ADDRESS))

    image = output.read_bytes()
    expected = HEADER_BYTES + len(payload)
    if len(image) != expected or image[HEADER_BYTES:] != payload:
        raise ValueError("ROM payload/size verification failed")
    descriptor = struct.unpack_from("<III", image, 0x360)
    test_descriptor = struct.unpack_from("<III", image, 0x3C0)
    entries = struct.unpack_from("<II", image, 0x420)
    if descriptor != (HEADER_BYTES, LOAD_ADDRESS, len(payload)):
        raise ValueError(f"unexpected descriptor: {descriptor!r}")
    if test_descriptor != descriptor or entries != (ENTRY_ADDRESS, ENTRY_ADDRESS):
        raise ValueError("normal/test descriptor or entry mismatch")

    report = {
        "version": version,
        "rom": str(output),
        "rom_bytes": len(image),
        "rom_sha256": hashlib.sha256(image).hexdigest(),
        "descriptor_load_address": f"0x{LOAD_ADDRESS:08X}",
        "descriptor_entry": f"0x{ENTRY_ADDRESS:08X}",
        "prefix_bytes": PREFIX_BYTES,
        "bootstrap_copy_destination": "0x8C001000",
        "bootstrap_bytes": len(code),
        "video": "bare-metal PVR setup copied from native_startup.c",
        "excluded": ["VBR changes", "resident copy", "exception monitor",
                     "board initialization", "GD-ROM bridge", "retail executable"],
        "expected_display": "blue 640x480 background with white and green rectangles",
    }
    output.with_suffix(".build.json").write_text(json.dumps(report, indent=2) + "\\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bootstrap", type=Path, required=True)
    parser.add_argument("--naomibintool", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--payload-output", type=Path, required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    build(args.bootstrap, args.naomibintool, args.output, args.payload_output, args.version)


if __name__ == "__main__":
    main()
