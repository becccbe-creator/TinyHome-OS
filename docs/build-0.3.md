# Build 0.3 — device kernel research

Build 0.2.2 booted the generic QEMU ARM64 guest and reached its success marker, but guest Binder devices were not visible and the running kernel configuration was unavailable. That result cannot determine Lenovo compatibility.

The source audit retrieves the exact legacy TB-X704 board configuration, its defconfig, and the MSM8953 mainline default branch's tree inventory, with immutable commit IDs recorded on each run. It is not a kernel build.

Known legacy platform: MSM8953, ARM64, Image.gz-dtb, Android boot image page size 2048. Legacy defconfig enables Binder IPC and ashmem, but explicitly disables UTS and PID namespaces. A supported Android container cannot be assumed from Binder alone. Use a maintained kernel and check all runtime requirements; never deploy an old Android kernel simply because source code exists.

Next: identify candidate maintained branch and real board DTS or derive a port from upstream SoC support and the legacy board device tree, compile in CI, compare hardware nodes, then test in a disposable environment. No physical tablet action before a verified rollback plan and express approval.

Sources:
- https://github.com/lukaspieper/android_device_lenovo_tb_x704f
- https://github.com/lukaspieper/android_kernel_lenovo_msm8953
- https://github.com/msm8953-mainline/linux
- https://docs.waydro.id/debugging/getting-essential-information
