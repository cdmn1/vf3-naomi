#!/usr/bin/env python3
"""Package the descriptor-loaded VF3 bare-metal bootstrap as a NAOMI ROM."""
from __future__ import annotations

import argparse
import json
import re
import struct
import subprocess
from pathlib import Path

HEADER_BYTES = 0x1000
LOAD_ADDRESS = 0x0C020000
ENTRY_ADDRESS = 0x0C028000
PREFIX_BYTES = 0x8000
BOOTSTRAP_LIMIT = 0x7000
RESIDENT_OFFSET = 0x10000
RESIDENT_SOURCE = 0x0C030000
SECTOR_BYTES = 2048


def macro_value(header: Path, name: str) -> int:
    text = header.read_text(encoding="utf-8")
    match = re.search(rf"^#define {re.escape(name)} (\d+)u$", text, re.M)
    if not match:
        raise ValueError(f"missing generated macro {name} in {header}")
    return int(match.group(1))


def build(bootstrap: Path, resident: Path, header: Path, resident_offsets: Path, naomibintool: Path,
          output: Path, payload_output: Path, version: str,
          allow_map_base_mismatch: bool = False) -> dict:
    code = bootstrap.read_bytes()
    blob = resident.read_bytes()
    if not code or len(code) > BOOTSTRAP_LIMIT:
        raise ValueError(f"bootstrap size {len(code)} exceeds the 0x7000-byte copy window")
    if len(code) & 3:
        raise ValueError("bootstrap binary size must be a multiple of four")
    if len(blob) != macro_value(resident_offsets, "VF3_RESIDENT_IMAGE_SIZE"):
        raise ValueError("resident blob size differs from generated resident offsets")
    if len(blob) <= 0x20000 or len(blob) > 0x50000:
        raise ValueError(f"unexpected resident blob size: {len(blob)}")
    if macro_value(header, "VF3_ASSET_MAP_COUNT") != 411:
        raise ValueError("native bootstrap requires the generated 411-entry VF3 retail map")
    if macro_value(header, "VF3_ASSET_TEST_FAD") != 548574:
        raise ValueError("generated VF3 map does not point the retail executable at FAD 548574")

    payload = bytearray(RESIDENT_OFFSET + len(blob))
    payload[PREFIX_BYTES:PREFIX_BYTES + len(code)] = code
    payload[RESIDENT_OFFSET:RESIDENT_OFFSET + len(blob)] = blob
    payload.extend(b"\0" * ((-len(payload)) % SECTOR_BYTES))
    payload_output.parent.mkdir(parents=True, exist_ok=True)
    payload_output.write_bytes(payload)

    output.parent.mkdir(parents=True, exist_ok=True)
    title = f"VF3 NATIVE {version}"[:32]
    subprocess.run([
        str(naomibintool), "build", str(output),
        "-d", "CDMN", "-t", title,
        "-b", f"{payload_output}:0x{LOAD_ADDRESS:08x}",
        "-s", f"0x{ENTRY_ADDRESS:08x}",
    ], check=True)

    # KOS naomibintool currently has a bug in its -b file:addr parser:
    # it NUL-terminates the address at ':' and then calls strtoul() on that
    # NUL byte, leaving ram_offset zero. Keep naomibintool responsible for
    # the standard header/descriptors, then correct the two duplicated
    # RAM-load fields here.
    with output.open("r+b") as fp:
        fp.seek(0x364)
        fp.write(struct.pack("<I", LOAD_ADDRESS))
        fp.seek(0x3C4)
        fp.write(struct.pack("<I", LOAD_ADDRESS))

    image = output.read_bytes()
    expected_size = HEADER_BYTES + len(payload)
    if len(image) != expected_size:
        raise ValueError(f"NAOMI image size {len(image)} != expected {expected_size}")
    if image[HEADER_BYTES:] != payload:
        raise ValueError("naomibintool output payload differs from the packaged descriptor data")

    segment = struct.unpack_from("<III", image, 0x360)
    test_segment = struct.unpack_from("<III", image, 0x3C0)
    entry, test_entry = struct.unpack_from("<II", image, 0x420)
    if segment != (HEADER_BYTES, LOAD_ADDRESS, len(payload)):
        raise ValueError(f"unexpected normal descriptor: {segment!r}")
    if test_segment != segment:
        raise ValueError(f"test descriptor differs from normal descriptor: {test_segment!r}")
    if entry != ENTRY_ADDRESS or test_entry != ENTRY_ADDRESS:
        raise ValueError(f"unexpected descriptor entry points: {entry:#x}, {test_entry:#x}")
    if struct.unpack_from("<I", image, 0x36C)[0] != 0xFFFFFFFF:
        raise ValueError("normal descriptor list is missing its terminator")
    if struct.unpack_from("<I", image, 0x3CC)[0] != 0xFFFFFFFF:
        raise ValueError("test descriptor list is missing its terminator")

    payload_base = macro_value(header, "VF3_ASSET_PAYLOAD_BASE")
    aligned_image_end = (len(image) + SECTOR_BYTES - 1) & ~(SECTOR_BYTES - 1)
    if not allow_map_base_mismatch and payload_base != aligned_image_end:
        raise ValueError(
            f"VF3_ASSET_PAYLOAD_BASE 0x{payload_base:X} does not match "
            f"sector-aligned native ROM end 0x{aligned_image_end:X}"
        )

    report = {
        "rom": str(output),
        "rom_bytes": len(image),
        "rom_mib": round(len(image) / 1048576, 3),
        "payload_bytes": len(payload),
        "descriptor_load_address": f"0x{LOAD_ADDRESS:08X}",
        "descriptor_entry": f"0x{ENTRY_ADDRESS:08X}",
        "bootstrap_copy_destination": "0x8C001000",
        "bootstrap_copy_bytes": len(code),
        "prefix_copy_source": "0x0C020000",
        "prefix_copy_destination": "0x8C008000",
        "prefix_copy_bytes": PREFIX_BYTES,
        "resident_payload_offset": f"0x{RESIDENT_OFFSET:08X}",
        "resident_source_address": f"0x{RESIDENT_SOURCE:08X}",
        "resident_destination_p2": "0xAD000000",
        "resident_bytes": len(blob),
        "asset_map_entries": 411,
        "asset_payload_base": f"0x{payload_base:08X}",
        "asset_payload_base_matches_rom_end": payload_base == aligned_image_end,
        "retail_1st_read_fad": 548574,
        "retail_1st_read_sectors": 576,
        "retail_1st_read_bytes": 1179648,
    }
    output.with_suffix(".build.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, indent=2))
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bootstrap", type=Path, required=True)
    parser.add_argument("--resident", type=Path, required=True)
    parser.add_argument("--header", type=Path, required=True)
    parser.add_argument("--resident-offsets", type=Path, required=True)
    parser.add_argument("--naomibintool", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--payload-output", type=Path, required=True)
    parser.add_argument("--version", required=True)
    parser.add_argument("--allow-map-base-mismatch", action="store_true")
    args = parser.parse_args()
    build(args.bootstrap, args.resident, args.header, args.resident_offsets, args.naomibintool,
          args.output, args.payload_output, args.version,
          args.allow_map_base_mismatch)


if __name__ == "__main__":
    main()
