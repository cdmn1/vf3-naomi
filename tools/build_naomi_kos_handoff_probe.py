#!/usr/bin/env python3
"""Package a KOS Naomi application behind the verified v338 descriptor-entry wrapper."""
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
APP_DESTINATION = 0x8C020000
STUB_OFFSET = 0x8000
APP_OFFSET = 0x9000
SECTOR_BYTES = 2048


def descriptor(image: bytes, offset: int) -> tuple[int, int, int]:
    return struct.unpack_from("<III", image, offset)


def build(app_rom: Path, stub: Path, naomibintool: Path,
          output: Path, payload_output: Path, version: str) -> dict:
    app_image = app_rom.read_bytes()
    stub_bytes = stub.read_bytes()

    if len(app_image) <= HEADER_BYTES:
        raise ValueError("KOS app image has no executable payload")
    expected_app = (HEADER_BYTES, APP_DESTINATION, len(app_image) - HEADER_BYTES)
    if descriptor(app_image, 0x360) != expected_app:
        raise ValueError(
            "KOS app normal descriptor is not the expected "
            f"0x{APP_DESTINATION:08X} image: {descriptor(app_image, 0x360)!r}"
        )
    if descriptor(app_image, 0x3C0) != descriptor(app_image, 0x360):
        raise ValueError("KOS app test descriptor differs from normal descriptor")
    if struct.unpack_from("<II", app_image, 0x420) != (APP_DESTINATION, APP_DESTINATION):
        raise ValueError("KOS app entry points are not 0x8C020000")

    app = app_image[HEADER_BYTES:]
    if len(app) & 3:
        raise ValueError("KOS app payload must be a multiple of four bytes")
    if not stub_bytes or len(stub_bytes) & 3 or len(stub_bytes) > 0x1000:
        raise ValueError(f"entry wrapper must be 4-byte aligned and <= 0x1000 bytes; got {len(stub_bytes)}")

    payload = bytearray(APP_OFFSET)
    payload[STUB_OFFSET:STUB_OFFSET + len(stub_bytes)] = stub_bytes
    payload.extend(app)
    payload.extend(b"\\0" * ((-len(payload)) % SECTOR_BYTES))

    payload_output.parent.mkdir(parents=True, exist_ok=True)
    payload_output.write_bytes(payload)
    output.parent.mkdir(parents=True, exist_ok=True)

    title = f"VF3 KOS GD {version}"[:32]
    subprocess.run([
        str(naomibintool), "build", str(output),
        "-d", "CDMN", "-t", title,
        "-b", f"{payload_output}:0x{LOAD_ADDRESS:08x}",
        "-s", f"0x{ENTRY_ADDRESS:08x}",
    ], check=True)

    # Work around naomibintool's -b file:addr parser bug, as in the native builder.
    with output.open("r+b") as fp:
        fp.seek(0x364)
        fp.write(struct.pack("<I", LOAD_ADDRESS))
        fp.seek(0x3C4)
        fp.write(struct.pack("<I", LOAD_ADDRESS))

    image = output.read_bytes()
    expected_size = HEADER_BYTES + len(payload)
    if len(image) != expected_size or image[HEADER_BYTES:] != payload:
        raise ValueError("NAOMI wrapper image size or payload verification failed")
    expected = (HEADER_BYTES, LOAD_ADDRESS, len(payload))
    if descriptor(image, 0x360) != expected or descriptor(image, 0x3C0) != expected:
        raise ValueError("normal/test descriptors do not match the wrapper payload")
    if struct.unpack_from("<II", image, 0x420) != (ENTRY_ADDRESS, ENTRY_ADDRESS):
        raise ValueError("wrapper entry points are incorrect")
    if payload[STUB_OFFSET:STUB_OFFSET + len(stub_bytes)] != stub_bytes:
        raise ValueError("entry wrapper bytes are not at the expected descriptor entry offset")
    if payload[APP_OFFSET:APP_OFFSET + len(app)] != app:
        raise ValueError("KOS app payload is not at the expected source offset")

    report = {
        "version": version,
        "rom": str(output),
        "rom_bytes": len(image),
        "rom_sha256": hashlib.sha256(image).hexdigest(),
        "descriptor_load_address": f"0x{LOAD_ADDRESS:08X}",
        "descriptor_entry": f"0x{ENTRY_ADDRESS:08X}",
        "entry_wrapper_source": f"0x{ENTRY_ADDRESS:08X}",
        "entry_wrapper_bytes": len(stub_bytes),
        "entry_wrapper_copy_destination": "0x8C001000",
        "prefix_copy": False,
        "kos_app_source": "0x0C029000",
        "kos_app_destination": f"0x{APP_DESTINATION:08X}",
        "kos_app_bytes": len(app),
        "kos_app_entry": f"0x{APP_DESTINATION:08X}",
        "wrapper_source": "tests/naomi_fb_probe/native_entry_wrapper.S (v338-proven)",
        "contains_game_assets": False,
        "expected_initial_display": "KOS MAIN STARTED",
        "expected_progress": [
            "READING NAOMI CART PIO",
            "CART PIO READ COMPLETE",
            "INSTALLING GD-ROM SERVICE",
            "RUNNING DMAREAD TEST",
            "RUNNING PIOREAD BRIDGE TEST",
            "LOADING RETAIL 1ST_READ",
        ],
    }
    output.with_suffix(".build.json").write_text(json.dumps(report, indent=2) + "\\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-rom", type=Path, required=True)
    parser.add_argument("--stub", type=Path, required=True)
    parser.add_argument("--naomibintool", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--payload-output", type=Path, required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()
    build(args.app_rom, args.stub, args.naomibintool,
          args.output, args.payload_output, args.version)


if __name__ == "__main__":
    main()
