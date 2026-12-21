# TinyHome administration — 0.13.2

Headless server experiment using the existing Alpine userspace prototype. No installation or privileged operation is performed. `sh admin/tinyhome status` reports the executing host kernel and apk detection, not tablet capabilities.

Run `sh admin/test-admin.sh` (14 cases, fake apk executable must never be invoked). Example planning commands:

- `sh admin/tinyhome plan update`
- `sh admin/tinyhome plan install network-tools`
- `sh admin/tinyhome plan install ssh` (no service activation)
- GUI, board-specific drivers, general upgrades, kernel updates, backup and rollback deliberately return blocked until their prerequisites are verified.

The printed package commands are plans, not permission to execute them. The real package manager, package dependencies, repository authenticity, service configuration, backup/restore and update transaction behavior need further isolated tests. No boot image, tablet changes or release.

## Hardware prerequisite

Build #6 at commit 93562af150d1c8e4c94c84f6b4fa7c57b0279f45 passed compilation, static WLAN/USB/storage/CPU thermal topology, and the previous local binding proposal. 54 primary schema diagnostics remain; no physical hardware or firmware validation. https://github.com/becccbe-creator/TinyHome-OS/actions/runs/50732593327/job/156549702509.
