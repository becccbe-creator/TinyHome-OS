# TinyHome OS 0.11 — TB-X704F hardware gate

Status: source audit, not a flashable release. The validated 0.10.1 server edition is preserved separately.

## Correct hardware identity

Lenovo identifies the Wi-Fi TB-X704F as Snapdragon 625 / APQ8053, unlike the LTE TB-X704L (MSM8953). It has an Adreno 506, up to 4 GB LPDDR3 and 64 GB storage. The shared SoC family does not establish device-tree compatibility.

Sources:
- https://psref.lenovo.com/syspool/Sys/PDF/Lenovo_Tablets/TAB4_10_Plus/TAB4_10_Plus_Spec.PDF
- https://gitlab.com/postmarketOS/pmaports/-/tree/master/device/testing/device-lenovo-tb-x704f
- https://github.com/msm8953-mainline/linux

Historical postmarketOS packaging exists; it is not proof of support in our pinned modern kernel. No third-party boot image or proprietary firmware is redistributed.

## CI gate

The workflow checks the exact same pinned mainline fork revision used by the passing server test. It rejects unrelated models, compiles only matching board DTBs if present, and reports their root properties. If there is no match, the workflow deliberately fails with HARDWARE_GATE_BLOCKED rather than pretending a generic ARM64 image is a device port. No flashed images are built or uploaded.

## Actual-device requirements (all pending)

- Read-only identity and bootloader state inventory, using tablet-inventory.sh later when the user is ready.
- Exact device tree, eMMC/SD, USB, power/charging, thermal protections, networking including firmware, touchscreen/display; Bluetooth optional for server use.
- Verified recovery firmware for the exact variant, independent backup/checksums and recovery transport. No unlock, erase, flashing or reboot is authorized by this branch.
- Test boot only if the existing bootloader and recovery plan allow a non-destructive method. Otherwise stop and assess.
- Confirm Home Assistant LAN access, local discovery and secure authentication before migration.
- Real hardware resource and stability tests; the generic VM measurements do not transfer directly.

A green source audit would not prove hardware function. Physical measurements and restoration remain separate gates.
