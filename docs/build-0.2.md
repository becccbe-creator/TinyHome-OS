# Build 0.2 — generic ARM64 virtual boot

The virtual machine uses QEMU's generic virt board and a Cortex-A53 CPU model. It boots a stock Alpine ARM64 virtualization kernel and a TinyHome initramfs, not the Lenovo device tree or Lenovo firmware. The CI test must see a success marker from guest PID 1; a Docker-only test is not sufficient.

## Device research

- Original device port: https://wiki.postmarketos.org/wiki/Lenovo_TAB4_10_Plus_(lenovo-tb-x704f)
- Legacy kernel (3.18.140): https://github.com/lukaspieper/android_kernel_lenovo_msm8953
- MSM8953 mainline development: https://github.com/msm8953-mainline/linux
- Upstream SoC definition: https://github.com/torvalds/linux/blob/master/arch/arm64/boot/dts/qcom/msm8953.dtsi
- Recovery reference: https://twrp.me/lenovo/lenovo_X704F.html

A SoC definition is not a complete board port. Locate/derive exact display, storage, wireless, regulator, charging, thermal and USB configuration before any physical boot. Do not treat legacy Android kernel availability as proof of modern device support.

## Android compatibility gate

Check Binder IPC, BinderFS or appropriate Binder devices, memfd/ashmem, namespaces, cgroups and graphics/Wayland/LXC support against runtime requirements. Enable and test these on a maintained device kernel when feasible; a VM configuration cannot establish tablet support. The virtual test reports visible features but does not install or run APKs. See https://docs.waydro.id/debugging/getting-essential-information.

## Safety

No flashing or bootloader commands are provided here. No production data is used. Virtual boot files are not tablet installation images.
