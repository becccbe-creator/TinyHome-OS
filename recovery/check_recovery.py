#!/usr/bin/env python3
"""Read-only integrity check for an operator's PRIVATE recovery evidence kit.

This never approves restoration, verifies firmware signatures or touches a tablet.
Only regular files directly inside the specified directory are read.
"""
import argparse
import hashlib
import json
import os
import re
import stat
import sys
from pathlib import Path
from urllib.parse import urlsplit

ROLES = {"stock_firmware", "ha_backup", "restore_rehearsal", "device_identity"}
HEX = re.compile(r"[0-9a-f]{64}")
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}")
MAX_MANIFEST = 64 * 1024


class InvalidKit(ValueError):
    pass


def strict_object(pairs):
    out = {}
    for key, value in pairs:
        if key in out:
            raise InvalidKit("duplicate JSON key")
        out[key] = value
    return out


def require(condition, message):
    if not condition:
        raise InvalidKit(message)


def matches(value, pattern):
    return isinstance(value, str) and pattern.fullmatch(value) is not None


def nonempty(value):
    return isinstance(value, str) and 0 < len(value.strip()) <= 500


def open_regular(directory_fd, name):
    require(matches(name, NAME) and name not in {".", ".."}, "unsafe filename")
    # O_NONBLOCK prevents waiting on a FIFO before the regular-file check.
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=directory_fd)
    try:
        info = os.fstat(fd)
        require(stat.S_ISREG(info.st_mode), "non-regular file rejected")
        return os.fdopen(fd, "rb")
    except BaseException:
        os.close(fd)
        raise


def stable_signature(info):
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)


def verify_manifest(directory_fd):
    with open_regular(directory_fd, "manifest.json") as f:
        before = os.fstat(f.fileno())
        raw = f.read(MAX_MANIFEST + 1)
        require(len(raw) <= MAX_MANIFEST, "manifest too large")
        require(stable_signature(before) == stable_signature(os.fstat(f.fileno())),
                "manifest changed during read")
    m = json.loads(raw, object_pairs_hook=strict_object)
    require(isinstance(m, dict) and set(m) == {
        "schema", "model", "android_build", "firmware_source", "firmware_digest_reference", "files"
    }, "unexpected or missing manifest fields")
    require(type(m["schema"]) is int and m["schema"] == 1, "unsupported manifest schema")
    require(m["model"] == "TB-X704F", "wrong tablet model")
    require(nonempty(m["android_build"]), "record actual Android build")
    require(nonempty(m["firmware_source"]), "record firmware source")
    source = urlsplit(m["firmware_source"])
    require(source.scheme == "https" and source.hostname and not source.username
            and not source.password and not source.fragment, "invalid firmware source URL")
    require(nonempty(m["firmware_digest_reference"]), "record independent digest provenance")
    files = m["files"]
    require(isinstance(files, dict) and set(files) == ROLES, "required recovery evidence missing")
    names = set()
    hashes = set()
    for role in sorted(ROLES):
        item = files[role]
        require(isinstance(item, dict) and set(item) == {"name", "bytes", "sha256"},
                "invalid artifact fields: " + role)
        name, size, digest = item["name"], item["bytes"], item["sha256"]
        require(matches(name, NAME) and name.lower() != "manifest.json", "unsafe artifact filename")
        require(name.casefold() not in names, "reused artifact filename")
        names.add(name.casefold())
        require(type(size) is int and size > 0, "invalid artifact size: " + role)
        require(matches(digest, HEX), "invalid digest: " + role)
        require(digest not in hashes, "same content assigned to different roles")
        hashes.add(digest)

    identities = set()
    results = []
    for role in sorted(ROLES):
        item = files[role]
        with open_regular(directory_fd, item["name"]) as f:
            before = os.fstat(f.fileno())
            identity = (before.st_dev, before.st_ino)
            require(identity not in identities, "aliased artifact files")
            identities.add(identity)
            require(before.st_size == item["bytes"], "size mismatch: " + role)
            h = hashlib.sha256()
            count = 0
            while True:
                chunk = f.read(1024 * 1024)
                if not chunk:
                    break
                count += len(chunk)
                require(count <= item["bytes"], "artifact grew during read: " + role)
                h.update(chunk)
            require(stable_signature(before) == stable_signature(os.fstat(f.fileno())),
                    "artifact changed during read: " + role)
            require(count == item["bytes"] and h.hexdigest() == item["sha256"],
                    "digest mismatch: " + role)
            results.append(role)
    return results


def check(directory):
    # The operator controls the private directory and its parents. Refuse a
    # directory symlink and reject symlinks/special files inside it.
    fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        return verify_manifest(fd)
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path, help="private local directory (NOT the repository)")
    args = parser.parse_args()
    try:
        roles = check(args.directory)
    except (InvalidKit, OSError, UnicodeError, ValueError, RecursionError):
        # Do not echo private paths, URLs, filenames, contents or hashes.
        print("RECOVERY_KIT_REJECTED (invalid, inaccessible or inconsistent evidence)", file=sys.stderr)
        return 2
    for role in roles:
        print("INTEGRITY_OK " + role)
    print("RECOVERY_KIT_INTEGRITY_PASS — NOT RESTORE OR INSTALL APPROVAL")
    print("UNVERIFIED: vendor authenticity, device match, backup restorability, off-device storage, physical recovery")
    return 0


if __name__ == "__main__":
    sys.exit(main())
