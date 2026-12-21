# TinyHome OS 0.13.21: compile-review milestone and tablet evidence
   
Build 26: [successful CI](https://github.com/becccbe-creator/TinyHome-OS/actions/runs/50872619563/job/157023181162), commit 0e9cdc3a9528ce255de0af0501b599704eefc34f. Canonical source/FDT equivalence, 18 disabled candidates and full ARM64 Image compile passed. The one PMI8950 child-schema diagnostic remains unresolved. The review is not boot approval; no device operation has been verified on Linux.

## Next gate: evidence from existing Android

The collector `hardware/tablet-server-evidence.sh` reads only allowlisted Device Tree properties and sysfs observations on TB-X704F. Run with `sh tablet-server-evidence.sh` in Termux on the existing tablet; no root, installation of drivers, firmware copying, writes, reboot, reset or flash. Review the terminal output before sharing. Missing/inaccessible files are UNAVAILABLE, not proof hardware is absent. Firmware visibility is not firmware compatibility. A one-time temperature reading is not thermal safety validation. Do not insert/remove cards or attach USB devices just for this collection.

Pinned legacy source [f21bb40](https://github.com/lukaspieper/android_kernel_lenovo_msm8953/tree/f21bb40e154a77e3e74da519e2477cf23a6fd261/arch/arm/boot/dts/qcom): `msm8953.dtsi` and `tbx704/tbx704-msm8953{,-qrd}.dtsi`. Pinned modern source [9e921a3](https://github.com/msm8953-mainline/linux/tree/9e921a3c1eeba9c9826824c8aad6b288227c2682).

| Area | Evidence to collect | Still unresolved |
| --- | --- | --- |
| WLAN | Legacy WLAN node, driver basename, selected known firmware filenames visible | Exact IRIS radio model, rails, matching modem firmware and NV/calibration; modern qcom_wcnss uses wcnss.mdt default and wcn36xx reads firmware-name for NV |
| USB | ssusb@7000000, FUSB302 at i2c@7af5000/fusb30x@22 and original interrupt/ID/VCONN bytes | Electrical polarity, connector role and charger VBUS path; no sourcing |
| Storage | sdhci@7824900, sdhci@7864900, original card-detect bytes, MMC type and sector count | RPM rail tree and effective card-detect polarity; no block I/O |
| Thermal and battery | tsens@4a8000, sensor count, reported thermal zones, battery status/temp/voltage/current/design charge, candidate couloMeter@55 | Correct thermal sensor mapping, battery profile, external gauge and charger wiring; no charging parameters guessed |

The fixture-only CI workflow checks this collector without another expensive kernel build. Both editions, board draft, kernel compile gate, firmware and physical tablet remain untouched. Fixture output is explicitly marked FIXTURE; do not treat it as live evidence.
