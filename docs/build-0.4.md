# Build 0.4 — TB-X704F board description, compile-only

**No device changes, no boot image, no flash.** This is a preliminary source
audit and Device Tree Compiler test, not proof of working hardware.

## Evidence

- Legacy: [Lenovo MSM8953 Android kernel](https://github.com/lukaspieper/android_kernel_lenovo_msm8953/tree/f21bb40e154a77e3e74da519e2477cf23a6fd261/arch/arm/boot/dts/qcom/tbx704).
- Modern experimental SoC tree: [pinned MSM8953 source](https://github.com/msm8953-mainline/linux/tree/9e921a3c1eeba9c9826824c8aad6b288227c2682/arch/arm64/boot/dts/qcom). It is not a verified TB-X704F kernel.

| Subsystem | Legacy source observation | Modern target / open questions |
|---|---|---|
| Touch | Goodix family, I2C 0x78b7000, address 0x5d, GPIO64 reset, GPIO65 interrupt | i2c_3, exact IC, polarity, pinmux and supplies need verification |
| eMMC | Controller 0x7824900 | sdhc_1; voltage, timing and partition safety unknown |
| microSD | GPIO133 card detect | sdhc_2; polarity and power unknown |
| USB-C | FUSB302 at 0x22, GPIO46 interrupt | USB and Type-C topology must be matched by physical addresses, not legacy bus labels |
| Display | NT51021B INX and BOE variant files; GPIO16 and 17 power/level shifts | MDSS, panel variants and regulators need validation |
| Wi-Fi | WCNSS | wcnss; firmware, calibration and regulator requirements unknown |
| GPU | Snapdragon 625 / Adreno 506 | gpu; firmware and reserved memory validation required |
| Battery | Huaqin 7000 mAh profiles, PMI8950 charger | exact battery profile, charging and thermal controls must be safe |

Legacy findings are source observations, not live readings from Claus's tablet.
The draft does not enable any of these peripherals. No device-specific voltage,
clock, GPIO drive or charger configuration has been added. The SoC include
itself is not a restricted hardware sandbox; **never boot this draft**.

## Validation gates

1. Preprocess and compile the draft against the pinned source.
2. Check board compatible, touch address and disabled status of selected nodes.
3. Publish only text logs, never a DTB or installation image.
4. Next: review memory reservations, PMIC, USB, boot protocol, recovery
   strategy, and Android Binder/Wayland support. Live testing is deferred until
   a separate backup/recovery plan and explicit permission exist.

APK compatibility remains a mandatory future gate, not established here.
Existing Home Assistant stays unchanged.

Build 0.4.2 omits the unresolved `sound_card` node from the compile-only tree.
The SoC sound-card references a codec from the PM8953 include; we intentionally
leave that include and audio out until the PMIC mapping is reviewed.
