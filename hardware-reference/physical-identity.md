# Physical identity, 2026-12-20

Read-only tablet Termux output supplied by owner, no serials, MAC addresses or credentials.

- ro.product.model: Lenovo TB-X704F
- ro.product.device: X704F
- ro.product.board: LenovoTB-X704F
- ro.board.platform: msm8953
- ABI: arm64-v8a; Android 7.1.1; kernel 3.18.31
- Bootloader state properties: flash.locked=1, verifiedbootstate=green. Do not unlock or flash.
- Device tree model: Qualcomm Technologies, Inc. MSM8953 QRD SKU3
- Root compatible: qcom,msm8953-qrd-sku3; qcom,msm8953-qrd; qcom,msm8953; qcom,qrd
- qcom,board-id (big endian cells): <0x0000000b 0x00000000>
- qcom,msm-id (big endian cells): <293 0>, <304 0>

The board-id and entire root compatible list match arch/arm/boot/dts/qcom/tbx704-msm8953-qrd.dts in the archived Lenovo reference. The full msm-id list matches arch/arm/boot/dts/qcom/tbx704/tbx704-msm8953.dtsi in the same revision f21bb40e154a77e3e74da519e2477cf23a6fd261. The model strings differ slightly (reference includes PMI8950), and generic root IDs are not necessarily unique. Combined with Android model, this is strong corroboration of the reference, not proof of identical peripherals, firmware, power rails or physical boot.

Modern device-specific board support remains blocked. Collect targeted live node compatible/status and driver evidence, then compare modern bindings. Safe read-only collection only; no bootloader unlocking, flashing or reset.

## Additional live diagnostics

- /sys/class/net/wlan0/device/driver resolves to platform driver wcnss_wlan.
- Framebuffer name: mdssfb_80000.
- /proc/bus/input/devices lists qpnp_pon, goodix-ts, goodix-pen, gf3206, hbtp_vm, gpio-keys and msm8953-snd-card-mtp headset/button jack. Goodix touch family confirmed; precise controller revision still unverified. gf3206 is an input name only, not definitive sensor identification.
- Battery status Discharging, health Good, temperature value 277 (27.7 C in standard power_supply units). This is one snapshot, not an electrical safety or battery capacity test.
- Existing Home Assistant loopback HTTP 200 after diagnostics.
- Directory enumeration of /proc/device-tree and /sys/class/power_supply restricted; individual known properties readable. No privilege escalation attempted.

Read-only tablet phase sufficient for initial modern source mapping. No physical changes were made.
