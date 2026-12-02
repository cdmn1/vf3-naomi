#!/usr/bin/env python3
"""Download the user's shared VF3tb asset ZIP and extract manifest-listed files.

Only files named by the checked-in GD-ROM manifest are extracted. The normal
packer then verifies each extracted file's exact size and SHA-1.
"""
from __future__ import annotations

import argparse
import csv
import shutil
import tempfile
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

DROPBOX_ASSET_ZIP_URL = (
    "https://www.dropbox.com/scl/fo/l47sloq9477lxnotdix35/"
    "AFbQ2trl_xczZdgC9fHZgZg?rlkey=uriqyifyb3igd74a31iijz92h&dl=1"
)


def manifest_assets(manifest: Path) -> dict[str, dict[str, str]]:
    with manifest.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    required = {"asset_name", "size_bytes"}
    if not rows or not required.issubset(rows[0]):
        raise ValueError("manifest is missing asset_name or size_bytes")
    result: dict[str, dict[str, str]] = {}
    for row in rows:
        name = row["asset_name"].strip()
        key = name.upper()
        if not name or key in result:
            raise ValueError(f"empty or duplicate manifest filename: {name!r}")
        result[key] = {"name": name, "size_bytes": row["size_bytes"]}
    return result


def extract_assets_from_zip(zip_path: Path, manifest: Path, output_dir: Path) -> int:
    wanted = manifest_assets(manifest)
    output_dir.mkdir(parents=True, exist_ok=True)
    seen: set[str] = set()
    with zipfile.ZipFile(zip_path) as archive:
        for info in archive.infolist():
            if info.is_dir():
                continue
            basename = PurePosixPath(info.filename.replace("\\", "/").lstrip("/")).name
            key = basename.upper()
            if key not in wanted:
                continue
            if key in seen:
                raise ValueError(f"duplicate asset in Dropbox ZIP: {basename}")
            expected = int(wanted[key]["size_bytes"])
            if info.file_size != expected:
                raise ValueError(
                    f"{basename}: ZIP size {info.file_size} != manifest size {expected}"
                )
            target = output_dir / wanted[key]["name"]
            with archive.open(info) as src, target.open("wb") as dst:
                shutil.copyfileobj(src, dst, length=1024 * 1024)
            seen.add(key)
    missing = sorted(set(wanted) - seen)
    if missing:
        raise ValueError("Dropbox ZIP is missing manifest assets: " + ", ".join(missing))
    return len(seen)


def download_zip(destination: Path) -> None:
    request = urllib.request.Request(
        DROPBOX_ASSET_ZIP_URL,
        headers={"User-Agent": "Mozilla/5.0 VF3-NAOMI asset builder"},
    )
    last_error: Exception | None = None
    for attempt in range(1, 4):
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                with destination.open("wb") as output:
                    shutil.copyfileobj(response, output, length=1024 * 1024)
            return
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_error = exc
            if attempt < 3:
                time.sleep(attempt * 2)
    raise RuntimeError(f"could not download the Dropbox asset ZIP after 3 attempts: {last_error}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--zip", type=Path, help="Use an already-downloaded ZIP file")
    source.add_argument("--download-dropbox", action="store_true", help="Download the shared Dropbox ZIP")
    args = parser.parse_args()

    if args.zip:
        count = extract_assets_from_zip(args.zip, args.manifest, args.output_dir)
    else:
        with tempfile.TemporaryDirectory(prefix="vf3-assets-") as temp:
            archive = Path(temp) / "vf3-assets.zip"
            print("Downloading the VF3tb asset ZIP from the project's Dropbox folder...")
            download_zip(archive)
            print(f"Downloaded {archive.stat().st_size:,} bytes.")
            count = extract_assets_from_zip(archive, args.manifest, args.output_dir)
    print(f"Extracted {count} manifest assets to: {args.output_dir}")


if __name__ == "__main__":
    main()
