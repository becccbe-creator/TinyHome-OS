# Build 0.5 — Android compatibility kernel prerequisites

No device is connected or modified. No boot image is built.

Pinned experimental source: https://github.com/msm8953-mainline/linux/tree/9e921a3c1eeba9c9826824c8aad6b288227c2682

## Android candidate

Test a candidate ARM64 configuration through the kernel's own Kconfig resolver:
Binder IPC, binderfs, memfd, namespaces, cgroups, tmpfs, seccomp and basic
container networking. All 20 requested settings must remain enabled after
olddefconfig. This is a prerequisite test, not a complete Waydroid validation,
not a kernel compilation, and not an Android application test. Graphics,
hardware acceleration, Android image, compositor, audio, LXC userspace,
security and runtime tests remain open. Alpine musl compatibility with
Waydroid userspace needs separate investigation; a Debian-based or minimal
Android base remains a fallback.

## Board findings

- USB: modern source has TYPEC_TCPM and TYPEC_FUSB302 options; the legacy
  board source describes FUSB302 at 0x22. Need verify bus wiring, role switch,
  VBUS, regulator and OTG behavior on the TB-X704F. No USB node enabled.
- PMIC: modern pm8953.dtsi includes the audio codec; pmi8950.dtsi defines
  a disabled PMI8950 charger node. drivers/power/supply/qcom-smbchg.c has
  an explicit matching qcom,pmi8950-smbchg entry. This is promising source
  evidence only; battery pack, thermal monitoring, charging limits and
  board integration still require expert validation. Do not copy settings
  from other devices or enable charging yet.
- Bootloader: status and temporary boot support unknown; boot protocol,
  image format, stock recovery resources and verified backup plan are gates
  before any physical boot attempt. Never unlock or flash the running HA tablet
  as part of this CI test.

The original Home Assistant server remains unchanged.
