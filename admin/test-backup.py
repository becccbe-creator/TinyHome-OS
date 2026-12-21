import hashlib
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("backup.py")

class BackupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / "source"
        self.source.mkdir()
        (self.source / "config").mkdir()
        (self.source / "config" / "home.yaml").write_bytes(b"home: test\n")
        (self.source / "binary").write_bytes(bytes(range(256)))
        self.archive = self.root / "backup.json"
        self.dest = self.root / "restored"

    def run_cli(self, *args, success=True):
        result = subprocess.run([sys.executable, str(SCRIPT), *map(str, args)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0 if success else 2, result.stdout + result.stderr)
        return result

    def snapshot(self):
        self.run_cli("create", self.source, self.archive)

    def rewrite(self, edit, rehash=True):
        doc = json.loads(self.archive.read_text())
        edit(doc["files"])
        if rehash:
            payload = json.dumps(doc["files"], sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()
            doc["manifest_sha256"] = hashlib.sha256(payload).hexdigest()
        self.archive.write_text(json.dumps(doc))

    def reject_archive(self):
        self.run_cli("verify", self.archive, success=False)
        self.run_cli("restore", self.archive, self.dest, success=False)
        self.assertFalse(self.dest.exists())

    def test_roundtrip(self):
        self.snapshot()
        self.run_cli("verify", self.archive)
        self.run_cli("restore", self.archive, self.dest)
        for file in ("config/home.yaml", "binary"):
            self.assertEqual((self.source / file).read_bytes(), (self.dest / file).read_bytes())
            self.assertEqual(stat.S_IMODE((self.dest / file).stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(self.dest.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(self.archive.stat().st_mode), 0o600)

    def test_refuse_overwrite_archive(self):
        self.snapshot()
        before = self.archive.read_bytes()
        self.run_cli("create", self.source, self.archive, success=False)
        self.assertEqual(before, self.archive.read_bytes())

    def test_refuse_overwrite_destination(self):
        self.snapshot()
        self.dest.mkdir()
        marker = self.dest / "marker"
        marker.write_text("unchanged")
        self.run_cli("restore", self.archive, self.dest, success=False)
        self.assertEqual(marker.read_text(), "unchanged")
        self.assertEqual(list(self.dest.iterdir()), [marker])

    def test_manifest_corruption(self):
        self.snapshot()
        self.rewrite(lambda files: files[0].update(path="other"), rehash=False)
        self.reject_archive()

    def test_payload_corruption(self):
        self.snapshot()
        self.rewrite(lambda files: files[0].update(data="AAAA"))
        self.reject_archive()

    def test_unsafe_paths(self):
        for name in ("../escape", "/absolute", "a/../b", "a\\b", "a//b", "./a"):
            with self.subTest(name=name):
                self.archive.unlink(missing_ok=True)
                self.snapshot()
                self.rewrite(lambda files: files[0].update(path=name))
                self.reject_archive()
        self.assertFalse((self.root / "escape").exists())

    def test_duplicate_path(self):
        self.snapshot()
        self.rewrite(lambda files: files.append(files[0].copy()))
        self.reject_archive()

    def test_path_conflict(self):
        self.snapshot()
        self.rewrite(lambda files: files[0].update(path="config"))
        self.reject_archive()

    def test_source_file_symlink(self):
        (self.source / "link").symlink_to(self.source / "binary")
        self.run_cli("create", self.source, self.archive, success=False)
        self.assertFalse(self.archive.exists())

    def test_source_directory_symlink(self):
        (self.source / "link").symlink_to(self.source / "config", target_is_directory=True)
        self.run_cli("create", self.source, self.archive, success=False)
        self.assertFalse(self.archive.exists())

    def test_large_file(self):
        (self.source / "large").write_bytes(b"x" * (1024 * 1024 + 1))
        self.run_cli("create", self.source, self.archive, success=False)
        self.assertFalse(self.archive.exists())

    def test_archive_inside_source(self):
        target = self.source / "backup.json"
        self.run_cli("create", self.source, target, success=False)
        self.assertFalse(target.exists())

if __name__ == "__main__":
    unittest.main(verbosity=2)
