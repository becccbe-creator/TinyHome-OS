# TinyHome OS 0.10 — Linux Server Edition

The server edition removes the Android runtime and keeps the previous Android experiment in the original history. It uses a pinned ARM64 kernel source and a minimal Debian Bookworm test root filesystem with Home Assistant Container 2026.12.2 (matching the existing server version as closely as possible). Docker provides a maintained Home Assistant distribution without Termux or Android.

The test is a generic ARM64 QEMU virtual machine with 4 GiB RAM and no network adapter. It validates automatic systemd startup, the HA frontend, authenticated API behavior, version, resource usage and persistent storage after a controlled container restart. Results are in the Actions logs only. The test config is synthetic; it never receives real backups, tokens or smart-home data. No production device is modified.

This is not a Lenovo-flashable image. Physical boot, display, touch, Wi-Fi, battery/charging, thermal and storage drivers, a secure network setup, long-running performance and restore of the real Home Assistant data remain unverified. A lightweight local Linux touch dashboard is planned only after those prerequisites are met. HomeServerManager remains a separate phone client; any Linux-specific monitoring endpoint will require separate design and authentication.

Do not unlock, erase or flash the Lenovo until a complete recovery plan has been verified. The test image deliberately binds Home Assistant to loopback and must not be used as a production deployment configuration.
