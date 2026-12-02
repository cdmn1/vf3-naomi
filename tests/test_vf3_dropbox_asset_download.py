import csv
import tempfile
import unittest
import zipfile
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from download_vf3_assets_from_dropbox import extract_assets_from_zip


class DropboxAssetZipTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.manifest = self.root / "manifest.csv"
        self.archive = self.root / "assets.zip"
        self.output = self.root / "out"
        rows = [
            {"asset_name": "1ST_READ.BIN", "gd_lba": "1", "size_bytes": "4", "manifest_sha1": ""},
            {"asset_name": "RELOAD.BIN", "gd_lba": "2", "size_bytes": "3", "manifest_sha1": ""},
        ]
        with self.manifest.open("w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=rows[0].keys())
            writer.writeheader()
            writer.writerows(rows)

    def tearDown(self):
        self.temp.cleanup()

    def make_zip(self, entries):
        with zipfile.ZipFile(self.archive, "w", compression=zipfile.ZIP_DEFLATED) as z:
            for name, data in entries:
                z.writestr(name, data)

    def test_extracts_only_manifest_assets_from_nested_zip(self):
        self.make_zip([
            ("vf3/1ST_READ.BIN", b"abcd"),
            ("vf3/sub/RELOAD.BIN", b"xyz"),
            ("unrelated.txt", b"ignore"),
        ])
        count = extract_assets_from_zip(self.archive, self.manifest, self.output)
        self.assertEqual(count, 2)
        self.assertEqual((self.output / "1ST_READ.BIN").read_bytes(), b"abcd")
        self.assertEqual((self.output / "RELOAD.BIN").read_bytes(), b"xyz")
        self.assertEqual(len(list(self.output.iterdir())), 2)

    def test_missing_manifest_asset_fails(self):
        self.make_zip([("vf3/1ST_READ.BIN", b"abcd")])
        with self.assertRaisesRegex(ValueError, "missing manifest assets"):
            extract_assets_from_zip(self.archive, self.manifest, self.output)

    def test_duplicate_manifest_asset_fails(self):
        self.make_zip([
            ("vf3/1ST_READ.BIN", b"abcd"),
            ("other/1ST_READ.BIN", b"abcd"),
            ("vf3/RELOAD.BIN", b"xyz"),
        ])
        with self.assertRaisesRegex(ValueError, "duplicate asset"):
            extract_assets_from_zip(self.archive, self.manifest, self.output)

    def test_size_mismatch_fails(self):
        self.make_zip([
            ("vf3/1ST_READ.BIN", b"bad"),
            ("vf3/RELOAD.BIN", b"xyz"),
        ])
        with self.assertRaisesRegex(ValueError, "ZIP size"):
            extract_assets_from_zip(self.archive, self.manifest, self.output)


if __name__ == "__main__":
    unittest.main()
