# Selected stock DTB reference (TB-X704F)

Scope: offline research only. No driver activation, installation image, device access or flash authorization.

## Provenance and limitations

- Device-reported build: S000060_220916_ROW; Android 7.1.1, legacy kernel 3.18.31.
- Downloaded package candidate: TB-X704F_USR_S000060_2209161824_Q14000_ROW_JP.zip.
  ZIP integrity passed; original publisher authenticity and JP/ROW compatibility are not established.
- Candidate 37 of 55 scanned FDT headers in boot.img, offset 0x102abf1, length 243401 bytes.
  Root model: Qualcomm Technologies, Inc. MSM8953 QRD SKU3.
  Board ID (11, 0); MSM IDs (293, 0, 304, 0); no root PMIC ID.
- Candidate is not a byte-for-byte verified dump of the running tablet's device tree.
- The private binary is not distributed here. The audit pins its SHA-256 and checks selected facts.
  Run locally against your own saved file:
  `python3 hardware-reference/stock_dtb_audit.py /path/to/Lenovo-TB-X704F-DTB37.dtb`
- CI uses synthetic FDT data only. Neither CI nor an offline PASS proves physical operation.

## Hardware observations and next gates

| Area | Stock observation | Before enabling in mainline |
| --- | --- | --- |
| eMMC | 8-bit, nonremovable, PM8953 L8/L5 | Real RPM provider, voltage and pinctrl validation; safe read-only hardware test |
| microSD | 4-bit, L11/L12, detect GPIO 133 | Confirm live polarity, pinctrl and voltage switching |
| Touch | Goodix generic gt9xx, I2C 0x5d, GPIO 64/65, L10/L6 | Identify exact IC and live panel variant; translate bindings |
| Type-C | FUSB302 at 0x22, GPIO 46/87, PMIC GPIO 8, L15/L6 | Verify GPIO controller, polarity, connector and USB role graph |
| USB | DWC3, OTG supply linked to PMI8950 charger | Confirm safe VBUS control and role switching |
| Wi-Fi | WCNSS Pronto v3, RPM rails S7/S2/L5/L7/L19/L9 | Mainline remoteproc, RF calibration, legal firmware availability and regulators |
| GPU | KGSL chip ID 0x05000600 | Match mainline Adreno support, clocks, firmware and IOMMU |
| Thermal | Legacy TSENS declares 16 sensors | Match calibrated mainline thermal zones and throttling |
| Battery | Gauge node at I2C 0x55 | Identify IC, charger, protection and real battery profile |
| Display | Preferred NT51021B INX 1200x1920, 60 Hz; alternate BOE listed | Confirm actual fitted panel, power sequence, DSI timing and driver |

The storage rail identities agree with the existing disabled integration board
review. Its dummy review supplies are not electrically usable. Keep all existing
disabled candidates disabled. Old binding names, GPIO numbers, phandles and
display defaults cannot be blindly translated into a modern device tree.

## Recovery gate remains closed

The stock archive contains boot/recovery images, an MSM8953 eMMC Firehose loader
and GPT templates. ZIP CRC and GPT template checks passed, but the GPT template
does not establish the tablet's actual storage extent. No genuine matching
regional rescue image, verified working recovery route or device-local partition
backup has been established by this audit. Preserve original backups privately,
especially calibration and device-specific partitions. Do not execute bundled
Windows tools or issue fastboot/EDL write commands during this review.

Next: compare candidate facts against the previous live hardware inventory and
resolve real RPM supplies and exact chip/panel variants before modifying the
compile-only board review. Home Assistant stays running on the existing Android installation.
