# PM8953 regulator translation review

The private stock DTB candidate 37 was checked offline against the pinned
MSM8953 Linux driver's PM8953 regulator table and our existing compile-only
board review. This is not a measurement, electrical approval or boot gate.

Pinned source: [qcom_smd-regulator.c](https://github.com/msm8953-mainline/linux/blob/9e921a3c1eeba9c9826824c8aad6b288227c2682/drivers/regulator/qcom_smd-regulator.c).
The modern driver implements the PM8953 LDOA resources below. Each stock
minimum and maximum is exactly representable in its modern voltage table.

| Rail | Stock range (V) | Observed consumers in candidate |
| --- | --- | --- |
| L5 | 1.80 | eMMC IO, WLAN |
| L6 | 1.80 | touch and Type-C IO |
| L7 | 1.80–1.90 | WLAN |
| L8 | 2.90 | eMMC core |
| L9 | 3.00–3.30 | WLAN |
| L10 | 2.85 | touch |
| L11 | 2.95 | SD core |
| L12 | 1.80–2.95 | SD IO |
| L15 | 1.80–3.30 | Type-C |
| L19 | 1.20–1.35 | WLAN |

The existing disabled storage review L8/L5 and L11/L12 matches both the
stock regulator bounds and the separate consumer voltage requests.
No change to the review DTS is needed for those four values.

The modern driver has three shared input-supply groups for these ten LDOs.
The actual board-level upstream supplies are still unknown: the selected
legacy nodes encode resource identity and constraints but do not expose
equivalent upstream supply links. Do not copy upstream connections from a
different phone. The legacy WLAN S2/S7 level votes (16–384) use level
semantics, not microvolts, despite the old property names. Do not feed
those values into a modern voltage regulator. A proper power-domain and
active/sleep-vote translation remains blocked.

## Testing

The source check parses modern driver resource IDs, input groups and voltage
selectors and compares the disabled board draft. CI fetches only the pinned
public driver source; synthetic tests exercise deliberate mismatches. To
also verify the real stock candidate, locally execute:

`python3 hardware-reference/regulator_review.py /path/to/qcom_smd-regulator.c integration/board-review.dts --private-stock /path/to/Lenovo-TB-X704F-DTB37.dtb`

No binaries, private calibration, or user data are checked into the repository.
The existing compile-only board and full kernel build remain unchanged.
Next gate: identify actual upstream power topology and reconcile GPIO/panel
variants; no hardware enabling until independently verified.
