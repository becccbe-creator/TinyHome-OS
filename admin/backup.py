#!/usr/bin/env python3
"""TinyHome 0.13.4: small offline configuration snapshot experiment."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import tempfile
import stat
import sys

MAX_FILES = 256
MAX_FILE = 1024 * 1024
MAX_TOTAL = 8 * MAX_FILE
MAX_ARCHIVE = 16 * MAX_FILE

def digest(data):
    return hashlib.sha256(data).hexdigest()

def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()

def name_parts(name):
    if not isinstance(name, str) or len(name) > 512 or "\\" in name:
        raise ValueError("invalid file path")
    parts = name.split("/")
    if any(p in ("", ".", "..") or any(ord(c) < 32 for c in p) for p in parts):
        raise ValueError("invalid file path")
    return parts

def bounded_read(path, limit):
    if not stat.S_ISREG(path.lstat().st_mode):
        raise ValueError("not a regular file: " + str(path))
    with path.open("rb") as f:
        data = f.read(limit + 1)
    if len(data) > limit:
        raise ValueError("file exceeds size limit")
    return data

def create(source, archive):
    if source.is_symlink() or not source.is_dir():
        raise ValueError("source must be an ordinary directory")
    source = source.resolve()
    target = archive.parent.resolve() / archive.name
    if target.is_relative_to(source):
        raise ValueError("archive must be outside source")
    entries, total = [], 0
    def fail_walk(error):
        raise error
    for root, dirs, files in os.walk(source, followlinks=False, onerror=fail_walk):
        dirs.sort()
        files.sort()
        for d in dirs:
            if not stat.S_ISDIR((Path(root) / d).lstat().st_mode):
                raise ValueError("symlink or special directory")
        for f in files:
            path = Path(root) / f
            name = path.relative_to(source).as_posix()
            name_parts(name)
            data = bounded_read(path, MAX_FILE)
            total += len(data)
            if len(entries) >= MAX_FILES or total > MAX_TOTAL:
                raise ValueError("snapshot exceeds limits")
            entries.append({"path": name, "sha256": digest(data),
                            "data": base64.b64encode(data).decode("ascii")})
    entries.sort(key=lambda e: e["path"])
    blob = canonical({"format": 1, "files": entries, "manifest_sha256": digest(canonical(entries))})
    if len(blob) > MAX_ARCHIVE:
        raise ValueError("archive exceeds size limit")
    # Publish only a completely written snapshot. Hard link fails on existing target.
    with tempfile.NamedTemporaryFile(dir=target.parent, prefix=".tinyhome-", delete=True) as f:
        f.write(blob)
        f.flush()
        os.fsync(f.fileno())
        os.link(f.name, target)
    print("CREATED", len(entries), "files")

def read_snapshot(archive):
    doc = json.loads(bounded_read(archive, MAX_ARCHIVE))
    if not isinstance(doc, dict) or set(doc) != {"format", "files", "manifest_sha256"} or doc["format"] != 1:
        raise ValueError("unsupported snapshot format")
    entries = doc["files"]
    if not isinstance(entries, list) or len(entries) > MAX_FILES or digest(canonical(entries)) != doc["manifest_sha256"]:
        raise ValueError("invalid manifest")
    decoded, total = {}, 0
    for entry in entries:
        if not isinstance(entry, dict) or set(entry) != {"path", "sha256", "data"}:
            raise ValueError("invalid entry")
        name = entry["path"]
        name_parts(name)
        if name in decoded or not isinstance(entry["data"], str):
            raise ValueError("duplicate or invalid entry")
        data = base64.b64decode(entry["data"], validate=True)
        total += len(data)
        if len(data) > MAX_FILE or total > MAX_TOTAL or digest(data) != entry["sha256"]:
            raise ValueError("invalid file checksum or size")
        decoded[name] = data
    for name in decoded:
        parts = name_parts(name)
        if any("/".join(parts[:i]) in decoded for i in range(1, len(parts))):
            raise ValueError("file/directory path conflict")
    return decoded

def restore(archive, destination):
    files = read_snapshot(archive)  # Verify ALL bytes before touching destination.
    destination.mkdir(mode=0o700, exist_ok=False)
    for name, data in files.items():
        path = destination.joinpath(*name_parts(name))
        path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as f:
            f.write(data)
    print("RESTORED", len(files), "files into a new directory")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    for action, args in (("create", ("source", "archive")), ("verify", ("archive",)), ("restore", ("archive", "destination"))):
        command = sub.add_parser(action)
        for arg in args:
            command.add_argument(arg, type=Path)
    args = parser.parse_args()
    try:
        if args.action == "create":
            create(args.source, args.archive)
        elif args.action == "verify":
            print("VERIFIED", len(read_snapshot(args.archive)), "files")
        else:
            restore(args.archive, args.destination)
    except (OSError, ValueError, TypeError, RecursionError) as error:
        print("REFUSED:", error, file=sys.stderr)
        return 2
    return 0

if __name__ == "__main__":
    sys.exit(main())
