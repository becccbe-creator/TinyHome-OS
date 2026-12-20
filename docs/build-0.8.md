# Build 0.8 — integration experiment

Combine the pinned TinyHome experimental ARM64 kernel with the reDroid Android
12 image successfully used in Build 0.7. Run the entire stack inside an offline
QEMU ARM64 virtual guest with 4096 MiB RAM. Debian Bookworm is selected solely
as the integration-test host because it has packaged Docker and systemd; it
does not determine the final OS distribution. The guest has no external NIC,
no forwarded ADB port and no physical tablet access.

The kernel is rebuilt from the same commit, with extra generic virtual machine
and container configuration; its module set differs from Build 0.6. Test the
same original APK's installation and Activity log marker. Kernel and disk are
temporary CI files; reports only are retained. The official reDroid digest
observed in Build 0.7 is pinned for reproducibility.

Success would demonstrate one generic virtual ARM64 integration, not the
Lenovo board, GPU, battery safety, bootloader, Waydroid, real performance, or
Home Assistant migration. Failure is possible due to QEMU acceleration,
kernel configuration, Docker/Android interaction, storage or CI time limits.

No changes to the existing HA server or actual TB-X704F.
