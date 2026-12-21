# TinyHome OS 0.13.4: offline configuration snapshot experiment

For small, trusted, offline configuration directories only. Python 3.9+
standard library; no extra packages. Run from the repository root:

```sh
python3 admin/backup.py create /path/to/offline-config /path/to/snapshot.json
python3 admin/backup.py verify /path/to/snapshot.json
python3 admin/backup.py restore /path/to/snapshot.json /path/to/new-directory
```

The archive and destination must not exist; their parent directories must
exist and be controlled by the operator. Restore validates all contents
before creating its destination. Limits: 256 files, 1 MiB per file, 8 MiB
unencoded total, 16 MiB archive. Symlinks and special files are refused.
File content is protected by SHA-256 checksums (not signatures); the archive
is not encrypted and may contain secrets. Keep it private.
No concurrent source or destination changes are supported. A restore I/O
failure can leave a partial new directory; discard it before retrying.
This does not preserve owners, modes, empty directories, or timestamps,
and is not a live Home Assistant/database backup or kernel rollback system.

Test: `python3 admin/test-backup.py`. No real configuration, filesystem
mount, tablet hardware, or boot partition is accessed by the tests.
Neither edition is changed.
