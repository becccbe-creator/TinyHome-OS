# 0.11.1 — legacy hardware reference audit

The 0.11 exact-board gate correctly failed at run 50674238831: no TB-X704F board description at the pinned modern kernel revision. Do not bypass it.

The archived LineageOS device repository identifies a Lenovo-specific vendor kernel:
- https://github.com/lukaspieper/android_device_lenovo_tb_x704f/tree/lineage-18.1
- https://github.com/lukaspieper/android_kernel_lenovo_msm8953/tree/f21bb40e154a77e3e74da519e2477cf23a6fd261
- Kernel Makefile: Linux 3.18.140; BoardConfig selects lineageos_tbx704_defconfig.

This source is for hardware reference, not a production server kernel. The historical defconfig explicitly disables PID namespaces; current Docker / Home Assistant support is not established, and the old kernel is not an acceptable production security baseline.

The separate reference-only workflow reads the pinned source and lists candidate DTS and board paths, enabled kernel options and hardware bindings to guide a future modern port. It never builds, flashes, executes source scripts or uploads boot images. Passing this audit means only that the reference can be examined, not that any driver or boot works. The modern gate remains red until actual board support exists.

Next: compare candidate board files with a read-only inventory of Claus's exact tablet. Confirm board revisions, power and thermal controls, storage, wireless firmware and touch before authoring a modern DTS. Keep production Home Assistant untouched and validate an independent recovery route before any physical boot experiment.
