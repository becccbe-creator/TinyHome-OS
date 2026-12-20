# TinyHome OS 0.12.1 — headless hardware integration review

This is a non-bootable, compile-only revision. The running Android/Termux Home Assistant remains unchanged. Prior results: [0.12](results-0.12.md).

## Evidence and translation

- Physical observations: [TB-X704F identity](../hardware-reference/physical-identity.md).
- Legacy reference: [Lenovo kernel f21bb40](https://github.com/lukaspieper/android_kernel_lenovo_msm8953/tree/f21bb40e154a77e3e74da519e2477cf23a6fd261/arch/arm/boot/dts/qcom). Entry file tbx704-msm8953-qrd.dts includes msm8953-qrd-sku3.dtsi (which includes msm8953-qrd.dtsi) and tbx704/tbx704-overlay.dtsi. Relevant overlays: tbx704-msm8953.dtsi, tbx704-msm8953-qrd.dtsi, tbx704-msm8953-regulator.dtsi.
- Modern reference: [msm8953-mainline Linux 9e921a3](https://github.com/msm8953-mainline/linux/tree/9e921a3c1eeba9c9826824c8aad6b288227c2682). Modern driver bindings and SoC pin labels come from this tree; do not copy other phone board power topology.

| Subsystem | Translation / evidence | Still blocked |
| --- | --- | --- |
| Internal eMMC | Legacy SDC1 core L8 2.90 V and IO L5 1.80 V mapped to vmmc/vqmmc; CMD pull-up | RPM supplier topology, live confirmation, safe read-only test |
| SD card | Legacy SDC2 core L11 2.95 V and IO L12 1.80–2.95 V; CMD/data 12mA; GPIO133 pinctrl states | Overlay flags differ from base: do not infer polarity; no cd-gpios until verified |
| Reserved memory | Legacy other_ext_mem 0x83b00000..0x86800000; modern existing regions cover 0x85b00000..0x86800000. Add uncovered prefix and reserve the legacy ramoops area 0x8ee00000..0x8ee80000, no driver. | Live full memory map, firmware and bootloader compatibility |
| USB | Legacy FUSB302 i2c_5 at 0x22, TLMM interrupt GPIO46, VCONN GPIO87, PMIC GPIO8 USB ID; L15 and L6 supplies. Modern USB controller and PHY candidate configs. | Active polarity, IRQ mode, role switching, connector topology, actual power path; no VBUS sourcing |
| WLAN | Android wcnss_wlan observed; modern PRONTO/WCNSS candidate | Exact IRIS chip variant, firmware files, rails and calibration |
| Battery/thermal | Legacy PMIC fuel gauge thermal parameters and additional i2c_2 qcom,couloMeter@55 node | Identify external coulometer and battery profile, charger/thermal safety; do not reuse arbitrary charging values |

The four storage rail nodes live under a disabled partial RPM provider, without guessed upstream supplies. No regulator is activated by this review. All selected hardware controllers remain disabled. Firmware is not distributed.

## CI gates

1. Build 17 candidate Kconfig symbols into ARM64 kernel Image, including USB controller/PHY, RPM regulator and pinctrl.
2. Compile DTB, verify identity and disabled hardware nodes.
3. Check actual DTB phandle connections, regulator bounds, pinctrl, reserved-memory geometry and no-map coverage.
4. Run dtschema diagnostic review. The Lenovo model compatible is not in the pinned Qualcomm board schema; other inherited diagnostics may exist. Record diagnostics explicitly; schema approval is NOT claimed even on green compilation. The dtschema package version is logged but not locked yet.
5. No boot image is published. No physical boot or hardware functionality is claimed.

## Recovery gate before any installation

- Validate archive integrity AND copy backups outside tablet internal storage. A Termux tar archive alone is not stock firmware or a complete tablet recovery.
- Obtain and verify exact TB-X704F stock recovery firmware and a restoration route. Confirm host USB connectivity/device identification without unlock or flashing.
- Confirm Home Assistant configuration and backup are recoverable on another system.
- Verify live reserved memory, card-detect wiring, full RPM supply topology, WLAN firmware, charger/thermal safety and boot format. Establish a non-destructive test route only if the bootloader actually permits it.
- Bootloader state is locked/green. No unlock, factory reset, partition writes or flash is authorized by this build. A green build means static source/compile checks, NOT a boot-ready OS.
