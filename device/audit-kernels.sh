#!/usr/bin/env bash
# Read-only source audit. Run on a disposable GitHub runner, not the tablet.
set -euo pipefail
mkdir -p out
legacy=lukaspieper/android_kernel_lenovo_msm8953
board=lukaspieper/android_device_lenovo_tb_x704f
modern=msm8953-mainline/linux
resolve() { gh api "repos/$1/commits/$2" --jq .sha; }
raw() { gh api -H 'Accept: application/vnd.github.raw+json' "repos/$1/contents/$2?ref=$3"; }
legacy_sha="$(resolve "$legacy" android-11)"
board_sha="$(resolve "$board" lineage-18.1)"
modern_branch="$(gh api "repos/$modern" --jq .default_branch)"
modern_sha="$(resolve "$modern" "$modern_branch")"
raw "$board" BoardConfig.mk "$board_sha" > out/legacy-boardconfig.txt
raw "$legacy" arch/arm64/configs/lineageos_tbx704_defconfig "$legacy_sha" > out/legacy-defconfig.txt
raw "$legacy" Makefile "$legacy_sha" > out/legacy-makefile.txt
raw "$modern" Makefile "$modern_sha" > out/modern-makefile.txt
gh api --paginate "repos/$modern/branches?per_page=100" --jq '.[].name' > out/modern-branches.txt
# List actual tracked files without downloading a multi-gigabyte repository.
# Missing directories are explicitly unknown, never treated as proof of absence.
for spec in "legacy:$legacy:$legacy_sha:arch/arm/boot/dts/qcom" "legacy:$legacy:$legacy_sha:arch/arm64/boot/dts/qcom" "modern:$modern:$modern_sha:arch/arm64/boot/dts/qcom"; do
  IFS=: read -r label repository sha path <<< "$spec"
  file="out/${label}-${path//\//_}.txt"
  if ! gh api "repos/$repository/contents/$path?ref=$sha" --jq '.[].name' > "$file"; then
    printf 'UNAVAILABLE: %s\n' "$path" > "$file"
  fi
done
{
  echo '# TinyHome OS Build 0.3 — kernel source audit'
  echo 'No hardware access, no firmware builds, no flashing, no APK compatibility claim.'
  echo "Legacy: $legacy@$legacy_sha"
  echo "Board: $board@$board_sha"
  echo "Modern default branch: $modern $modern_branch@$modern_sha"
  echo
  echo '## Kernel versions'
  for f in out/{legacy,modern}-makefile.txt; do echo "$f"; grep -m 4 -E '^(VERSION|PATCHLEVEL|SUBLEVEL|EXTRAVERSION) *=' "$f"; done
  echo '## Device configuration'
  grep -E '^(TARGET_BOARD_PLATFORM|TARGET_ARCH |TARGET_KERNEL_CONFIG|TARGET_KERNEL_SOURCE|BOARD_KERNEL_IMAGE_NAME|BOARD_KERNEL_PAGESIZE|BOARD_WLAN_DEVICE|TARGET_TAP_TO_WAKE_NODE)' out/legacy-boardconfig.txt
  echo '## Selected legacy defconfig features'
  for name in ANDROID_BINDER_IPC ANDROID_BINDERFS ANDROID_BINDER_DEVICES ASHMEM MEMFD_CREATE NAMESPACES UTS_NS PID_NS NET_NS USER_NS CGROUPS OVERLAY_FS TUN SECCOMP WCNSS_CORE PRONTO_WLAN MMC_SDHCI_MSM THERMAL QPNP_SMBCHARGER; do
    grep -E "^(CONFIG_$name=|# CONFIG_$name is not set)" out/legacy-defconfig.txt || echo "CONFIG_$name: not explicit in defconfig (unknown until resolved)"
  done
  echo '## Device-tree filenames matching Lenovo / MSM8953'
  for f in out/*boot_dts_qcom.txt; do
    echo "$f"; grep -Ei 'lenovo|tbx704|tb-x704|x704|msm8953|UNAVAILABLE' "$f" || echo 'No matching filename in this listing'
  done
  echo '## Modern branches (investigate before selecting one)'
  cat out/modern-branches.txt
} | tee out/kernel-audit.txt
grep -q '^CONFIG_ANDROID_BINDER_IPC=y' out/legacy-defconfig.txt
grep -q '^TARGET_BOARD_PLATFORM := msm8953' out/legacy-boardconfig.txt
echo 'PASS: legacy board identity and Binder configuration observed in source.'
