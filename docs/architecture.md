# Architecture decision — headless server priority (2026-12-21)

Target: Lenovo TB-X704F, Snapdragon 625 (MSM8953), 4 GB RAM.

The owner has chosen the Linux-first TinyHome OS server path without requiring local APK installation. HomeServerManager remains an Android client on a separate device. Preserve existing server and hardware editions; Android-runtime and Android-derived experiments remain optional, separate paths, not acceptance gates for the headless server.

## Primary path

Minimal ARM64 Linux userspace and a device-specific maintained kernel. Prioritize proven Wi-Fi, storage, safe charging and thermal behavior, Home Assistant operation, automatic start, remote administration and backup. A local graphical interface is optional. Do not equate container or compile tests with physical hardware operation.

## Optional APK paths (preserved)

1. Prior Linux-first Android runtime experiment: Waydroid or equivalent, requiring Binder, namespaces, LXC, a suitable graphics/display stack and Android images. None are verified for TB-X704F.
2. Device-specific minimal Android/AOSP/LineageOS-derived system for native APK support, with Linux server services as feasible. This is not a guarantee of modern Android, updated kernel or official Home Assistant support.

APK compatibility, private app tests and simultaneous HA/Android operation are acceptance requirements only for an optional APK edition. Keep APKs private unless their owner explicitly publishes them.

## Evidence and acceptance gates

- Build 0.1: ARM64 Alpine userspace prototype, not a tablet boot image.
- Hardware build #5, commit bd486bd0dc9c1d4a255a11917e296f09ed7eff2a: 17 built-in driver candidates compiled; primary Device Tree diagnostics reduced from 59 to 54 by two local schema proposals, no new primary diagnostics. See https://github.com/becccbe-creator/TinyHome-OS/actions/runs/50728741057. The DTB is not approved for boot.
- Verify WLAN board-specific radio, firmware provenance and licensing; USB connector/role wiring; storage wiring and card-detect polarity; battery/charging and thermal policy. No guessed values or activation.
- Maintained kernel, stable Wi-Fi, storage, safe charging and thermal behavior confirmed on a controlled physical test only after a recoverable backup, verified restore procedure, and explicit owner approval.
- Test Home Assistant with an isolated configuration; prefer a supported Container installation where feasible. Verify discovery, local connectivity, restart, backup and resource usage.
- Seven-day stability test before considering migration; rollback plan and user approval required.
- No flash, reset, bootloader unlock, bootable release or physical device changes under current authorization. A rootfs archive is not an APK or a Lenovo boot image.
