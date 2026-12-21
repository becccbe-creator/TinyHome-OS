# Recovery preparation — TinyHome OS 0.13.23

**Preparation only. No installation, reboot, reset, unlock, flash or bootable image.**
This is separate from the existing compile-only Device Tree and both editions.

## Private off-device recovery kit

Lenovo provides [Software Fix (Rescue and Smart Assistant)](https://support.lenovo.com/dk/da/downloads/ds101291-rescue-and-smart-assistant-lmsa) and [documentation of its tablet rescue workflow](https://support.lenovo.com/us/en/solutions/ht102605).
The existence of the tool does **not** establish current support for this exact
TB-X704F or availability/authenticity of its stock firmware. Verify the match
with Lenovo on an independent Windows PC, without starting Rescue.
Never publish serials, firmware packages, backups or credentials in GitHub.

Before any physical migration, record the actual Android build and model
(`getprop ro.product.model`, `getprop ro.build.display.id`, and
`getprop ro.build.version.incremental` are read-only), keeping the result private.
Confirm exact stock firmware provenance and independently sourced digest or
vendor signature. Do not select the LTE TB-X704L or another region/build by guess.

Store the following on an independent host/storage location:
- Verified stock firmware package, with authoritative provenance and exact variant.
- Actual Home Assistant backup, including necessary configuration and data.
  Use an appropriate consistent backup method for the current Android/Termux
  installation; do not copy a live SQLite database and assume it is consistent.
  The existing small offline snapshot tool in `admin/` is not a full HA backup.
- A private report of an actual isolated restore rehearsal on another system,
  including HA start and configuration/integration checks; never run it against
  production actuators or duplicate network identities.
- Private device identity/build report from the actual tablet.

Keep at least one separately stored copy of each artifact. Record sizes and
SHA-256 digests in a private `manifest.json` using the example as a format guide.
A placeholder manifest must fail; the example is deliberately incomplete.
Do not place any private kit in the Git repository. The digest must be obtained
from the intended trusted copy or authoritative source, not invented or
recomputed to hide corruption. Use authenticated provenance independently.
A matching manifest cannot prove the evidence is genuine.

## Check the kit on a Linux host

Python 3 standard library only. Use a private, trusted directory (outside the
repository), with no concurrent changes.

```sh
python3 recovery/check_recovery.py /path/to/private-recovery-kit
```

The check reads only regular files in that directory, rejects symlinks,
path traversal, missing files, duplicate roles, inconsistent sizes/digests
and wrong model, and prints role names only. It never writes, extracts,
installs or transfers data. Firmware format and authenticity, real off-device
storage, contents of the restore report and successful physical restoration
still need independent verification. An integrity pass is NOT a readiness gate
or permission to restore or install. A rejection must be investigated locally.

## Remaining hardware gates

- Read-only collection from existing Android using
  `hardware/tablet-server-evidence.sh`.
- Exact WLAN IRIS/firmware, USB role and power wiring, storage rails and card
  detect, charger/gauge and thermal hardware evidence.
- Device-specific memory map, boot format and bootloader compatibility.
- Confirm recovery transport and restore route without erasing any data.
- Explicit owner approval and separate physical test plan before any changes.

## CI

`python3 recovery/test_recovery.py` tests only fabricated files. No real
firmware or user backup is required/uploaded. The workflow runs on relevant
pushes to hardware-integration, not on a schedule. Neither existing edition
nor the hardware compile workflow is modified.
