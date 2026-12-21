#!/usr/bin/env python3
"""Tests use synthetic data only. No devices, firmware or user backups."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from check_recovery import check, InvalidKit


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.manifest = {
            "schema": 1, "model": "TB-X704F", "android_build": "fixture",
            "firmware_source": "https://example.invalid/fixture",
            "firmware_digest_reference": "synthetic fixture only",
            "files": {},
        }
        for role in ("stock_firmware", "ha_backup", "restore_rehearsal", "device_identity"):
            content = ("FIXTURE ONLY: " + role).encode()
            name = role + ".bin"
            (self.root / name).write_bytes(content)
            self.manifest["files"][role] = {"name": name, "bytes": len(content),
                "sha256": hashlib.sha256(content).hexdigest()}
        self.write()

    def write(self):
        (self.root / "manifest.json").write_text(json.dumps(self.manifest))

    def reject(self):
        self.write()
        with self.assertRaises((InvalidKit, OSError, ValueError)):
            check(self.root)

    def test_valid_fixture_integrity_only(self):
        before = {p.name: p.read_bytes() for p in self.root.iterdir()}
        self.assertEqual(set(check(self.root)), set(self.manifest["files"]))
        after = {p.name: p.read_bytes() for p in self.root.iterdir()}
        self.assertEqual(before, after)
        run = subprocess.run([sys.executable, str(Path(__file__).with_name("check_recovery.py")),
                              str(self.root)], text=True, capture_output=True)
        self.assertEqual(run.returncode, 0)
        self.assertIn("NOT RESTORE OR INSTALL APPROVAL", run.stdout)
        self.assertNotIn(str(self.root), run.stdout)

    def test_wrong_model(self):
        self.manifest["model"] = "TB-X704L"
        self.reject()

    def test_missing_role(self):
        del self.manifest["files"]["ha_backup"]
        self.reject()

    def test_missing_artifact(self):
        (self.root / "stock_firmware.bin").unlink()
        self.reject()

    def test_same_size_corruption(self):
        path = self.root / "ha_backup.bin"
        path.write_bytes(b"X" * path.stat().st_size)
        self.reject()

    def test_truncation(self):
        (self.root / "stock_firmware.bin").write_bytes(b"X")
        self.reject()

    def test_traversal(self):
        self.manifest["files"]["ha_backup"]["name"] = "../outside"
        self.reject()

    def test_symlink(self):
        path = self.root / "ha_backup.bin"
        data = path.read_bytes()
        path.unlink()
        (self.root / "target.bin").write_bytes(data)
        path.symlink_to("target.bin")
        self.reject()

    def test_fifo_rejected_without_waiting(self):
        path = self.root / "ha_backup.bin"
        path.unlink()
        os.mkfifo(path)
        self.reject()

    def test_duplicate_roles_using_same_file(self):
        self.manifest["files"]["ha_backup"] = self.manifest["files"]["stock_firmware"].copy()
        self.reject()

    def test_missing_provenance(self):
        self.manifest["firmware_digest_reference"] = ""
        self.reject()

    def test_wrong_source_scheme(self):
        self.manifest["firmware_source"] = "file:///tmp/fixture"
        self.reject()

    def test_duplicate_json_key(self):
        (self.root / "manifest.json").write_text('{"schema":1,"schema":1}')
        with self.assertRaises(InvalidKit):
            check(self.root)

    def test_bool_not_byte_count(self):
        self.manifest["files"]["ha_backup"]["bytes"] = True
        self.reject()

    def test_bad_kit_cli_fails_closed(self):
        (self.root / "ha_backup.bin").unlink()
        run = subprocess.run([sys.executable, str(Path(__file__).with_name("check_recovery.py")),
                              str(self.root)], text=True, capture_output=True)
        self.assertEqual(run.returncode, 2)
        self.assertNotIn("INTEGRITY_PASS", run.stdout)
        self.assertIn("RECOVERY_KIT_REJECTED", run.stderr)
        self.assertNotIn(str(self.root), run.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
