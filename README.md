# TinyHome OS

Minimal ARM64 Linux OS research for Lenovo TB-X704F (Snapdragon 625, 4 GB RAM) and Home Assistant.

**Primary goal:** a headless Linux Home Assistant server. Local Android APK support is optional and is not required for the server edition. HomeServerManager can monitor the server from another Android device. Existing APK experiments are preserved. See [architecture and acceptance gates](docs/architecture.md).

## Initial prototype — Build 0.1

This repository is a userspace prototype, not a bootable or flashable OS. The first CI job builds an ARM64 Alpine container, runs a smoke test, exports the root filesystem and records its SHA-256 checksum. Kernel diagnostics in CI describe the runner, not the tablet.

No tablet changes, bootloader unlock, recovery installation or flash commands are permitted at this stage. No production Home Assistant configuration, APKs, keys or firmware backups belong in this public repository.

## Running the prototype on an ARM64 Linux development host

```sh
docker build -f prototype/Dockerfile -t tinyhome-os:0.1 .
docker run --rm tinyhome-os:0.1
```

The test confirms ARM64 userspace only. Device boot, graphics, APK installation, charging, Wi-Fi and Home Assistant remain unverified.

## References

- https://wiki.postmarketos.org/wiki/Lenovo_TAB4_10_Plus_(lenovo-tb-x704f)
- https://github.com/lukaspieper/android_kernel_lenovo_msm8953
- https://github.com/msm8953-mainline/linux
- https://docs.waydro.id/
- https://www.home-assistant.io/installation/linux/
