# TinyHome OS 0.12 — compile-only Hardware Integration

Based on actual read-only TB-X704F identity and live driver observations in hardware-reference/physical-identity.md. The server-edition and hardware-edition branches are preserved.

The draft board describes the exact model and observed selector cells. It uses the modern msm8953, pm8953 and pmi8950 includes, rather than copying the old Android device tree or another device's regulator settings. MMC aliases, legacy Goodix bus (not exact chip), and disabled FUSB302 candidate are initial translation work. The old root IDs are not unique; never use them alone to identify the tablet.

Candidate drivers checked against the pinned modern Kconfig:
- eMMC/SD: MMC_SDHCI_MSM
- WLAN: WCN36XX, QCOM_WCNSS_PIL, QCOM_WCNSS_CTRL (firmware and actual compatible pending)
- Touch: TOUCHSCREEN_GOODIX (exact variant, interrupt and config pending)
- Display: DRM_MSM, DRM_MSM_MDP5 (panel variant and sequencing pending)
- USB-C: TYPEC_FUSB302 (role, VBUS, connector and interrupt pending)
- Power/thermal: QCOM_TSENS, QCOM_SPMI_TEMP_ALARM, CHARGER_QCOM_SMBCHG, BATTERY_PMI8994_FG (exact charging/fuel gauge setup and protections pending)

CI requires each candidate to resolve as built-in, compiles the draft DTB, verifies observed IDs and that the potentially unsafe device nodes are disabled, then compiles a kernel Image. It deletes all outputs and never uploads flashable images. A green build establishes source compilation only. Actual device support, firmware selection, modern bindings/schema coverage, charging safety, storage, wireless operation, physical boot, migration and recovery are unverified. The original source gate is not bypassed.

Next: translate verified board pinctrl, reserved memory and regulators, validate device-tree schema and bootloader/recovery route. Never flash this compile-only draft, even if it builds.
