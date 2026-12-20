# Build 0.6 — ARM64 Android kernel runtime smoke test

Goal: compile the pinned experimental kernel, boot it on QEMU's generic ARM64
virt machine and run a small static PID 1 program that exercises real kernel
interfaces. It does not boot the TB-X704F DTB or a full Android system.

The program checks process namespace creation, memfd creation/mapping/readback,
binderfs mount, binder-control, dynamic binder device allocation, opening that
device, and Binder protocol version. This is not a Binder transaction test, a
Waydroid launch, or an APK installation.

The kernel and initramfs are used only inside CI. Publish text logs only.
No physical device or Home Assistant server is touched.

Fixed source: https://github.com/msm8953-mainline/linux/commit/9e921a3c1eeba9c9826824c8aad6b288227c2682

If successful, the next gate is a minimal Android userspace boot and APK smoke
test in an isolated virtual environment. Board-level boot and peripheral safety
remain independent gates.
