# Build 0.12.1 results

Run: https://github.com/becccbe-creator/TinyHome-OS/actions/runs/50680289343/job/156384076765
Commit: 5123ad678672766177988d1f5b868619be567d37

All workflow steps completed successfully. 17/17 candidate driver symbols resolved as built-in. DTB compiled; board identity, disabled hardware nodes, four storage regulator constraints, supply phandles, SD pinctrl, reserved-memory bounds, no overlaps and legacy secure-range coverage passed. Static DTB marker TINYHOME_0121_DTB_REVIEW_PASS and linked ARM64 Image marker TINYHOME_0121_COMPILE_PASS emitted.

Schema diagnostics with dtschema 2026.12: exit status 0 but SCHEMA_REVIEW_REQUIRED was emitted. 59 diagnostic lines beginning with the review DTB path (not necessarily 59 independent defects). Board compatible not listed, disabled RPM regulator provider status rejected by schema, inherited PMIC and remoteproc bindings among others. DTC still reports inherited display address/size and shared I2C/SPI unit-address warnings; schema generator also reported a duplicate haptics schema ID. Do not equate green CI with full schema compliance. No physical tests, no flashable artifact, no boot approval.

Next: classify diagnostics against a baseline DTB, address board-specific binding issues without enabling hardware or masking inherited errors. Continue evidence-based recovery and backup verification, WLAN/USB topology, charger/thermal and storage review. Existing Android Home Assistant unchanged.
