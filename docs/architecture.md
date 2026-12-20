# Architecture decision — Build 0.1

Target: Lenovo TB-X704F, Snapdragon 625 (MSM8953), 4 GB RAM.

Mandatory: locally install and run our own Android APKs on the tablet, in addition to hosting Home Assistant. APKs must remain private unless their owner explicitly publishes them.

## Two paths

1. Linux-first experiment: minimal Alpine ARM64 userspace with a device-specific maintained Linux kernel, then evaluate an Android runtime (Waydroid or equivalent). Waydroid requires Android binder support, suitable shared-memory support, namespaces, LXC, a compatible graphics/display stack, and available Android images. None are verified for TB-X704F. Alpine compatibility and memory footprint also require testing.
2. Fallback: a device-specific minimal Android/AOSP/LineageOS-derived system for native APK support, with Linux server services as feasible. This is not a guarantee of modern Android, updated kernel, or official Home Assistant support.

Do not choose permanent installation until the APK and server acceptance criteria pass. A rootfs archive is not an Android APK or a Lenovo boot image.

## Build 0.1 scope

Build and exercise an ARM64 Alpine userspace on a public standard GitHub runner. Produce a compressed root filesystem for investigation only. This does not emulate Lenovo hardware, boot a tablet, run Waydroid, or start Home Assistant. The diagnostic script reports runner/container kernel information, which cannot establish the tablet's capabilities.

## Acceptance gates

- Recoverable backup, verified restore procedure, no bootloader unlocking or flashing until explicit approval.
- Maintained kernel, stable Wi-Fi, storage, safe charging and thermal behavior.
- APK install, launch, touch input, network, persistent data, suspend/wake and restart verified with at least one of our real apps (private test, no personal data uploaded).
- Home Assistant on an isolated test configuration; supported Container installation preferred where feasible; verify discovery, local connectivity and restart.
- Simultaneous HA and Android app operation measured for RAM, responsiveness and stability.
- Seven-day test before considering migration; rollback plan and user approval required.
