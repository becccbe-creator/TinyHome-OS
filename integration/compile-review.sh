#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
test "$(uname -m)" = aarch64
git init "$work/linux"
git -C "$work/linux" remote add origin https://github.com/msm8953-mainline/linux.git
git -C "$work/linux" fetch --no-tags --depth=1 origin 9e921a3c1eeba9c9826824c8aad6b288227c2682
git -C "$work/linux" checkout --detach FETCH_HEAD
cd "$work/linux"
test "$(git rev-parse HEAD)" = 9e921a3c1eeba9c9826824c8aad6b288227c2682
export ARCH=arm64
make defconfig
scripts/config --disable MODULES --disable DEBUG_INFO --enable DEBUG_INFO_NONE
scripts/config --disable ANDROID_BINDER_IPC --disable ANDROID_BINDERFS
# Build candidate drivers into the test Image. These are source-level candidates,
# not a production config or permission to operate tablet hardware.
required=(MMC_SDHCI_MSM QCOM_TSENS QCOM_SPMI_TEMP_ALARM WCN36XX QCOM_WCNSS_PIL QCOM_WCNSS_CTRL TOUCHSCREEN_GOODIX TYPEC_FUSB302 DRM_MSM DRM_MSM_MDP5 CHARGER_QCOM_SMBCHG BATTERY_PMI8994_FG)
for symbol in ARCH_QCOM MMC MMC_SDHCI MMC_SDHCI_PLTFM THERMAL SPMI MFD_SPMI_PMIC I2C EXTCON REGULATOR POWER_SUPPLY WLAN WLAN_VENDOR_ATH CFG80211 MAC80211 RPMSG RPMSG_QCOM_SMD QCOM_SMEM REMOTEPROC INPUT INPUT_TOUCHSCREEN USB TYPEC TYPEC_TCPM DRM IOMMU_SUPPORT QCOM_SCM PM PM_OPP MEMCG CPUSETS CGROUP_SCHED CGROUP_CPUACCT CGROUP_BPF BPF_SYSCALL PSI NET_NS SECCOMP SECCOMP_FILTER OVERLAY_FS "${required[@]}"; do
    scripts/config --enable "$symbol"
done
make olddefconfig
missing=0
for symbol in "${required[@]}"; do
    if grep -Fx "CONFIG_$symbol=y" .config; then
        echo "CONFIG_BUILTIN_CANDIDATE $symbol"
    else
        echo "CONFIG_UNRESOLVED $symbol"
        missing=1
    fi
done

# Stage a device-tree draft in the temporary kernel tree, not the user device.
target=msm8953-lenovo-tb-x704f-review
cp "$root/integration/board-review.dts" "arch/arm64/boot/dts/qcom/$target.dts"
printf '\ndtb-$(CONFIG_ARCH_QCOM) += %s.dtb\n' "$target" >> arch/arm64/boot/dts/qcom/Makefile
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
dtb="arch/arm64/boot/dts/qcom/$target.dtb"
test "$(fdtget -t u "$dtb" / qcom,board-id)" = "11 0"
test "$(fdtget -t u "$dtb" / qcom,msm-id)" = "293 0 304 0"
fdtget -t s "$dtb" / compatible | grep -w 'lenovo,tb-x704f'
for symbol in sdhc_1 sdhc_2 wcnss usb3 gpu mdss spmi_bus pmi8950_smbcharger pmi8950_fg pmi8950_wled i2c_3 i2c_5; do
    node="$(fdtget -t s "$dtb" /__symbols__ "$symbol")"
    test "$(fdtget -t s "$dtb" "$node" status)" = disabled
    echo "PASS REVIEW_NODE_DISABLED $symbol"
done
node="$(fdtget -t s "$dtb" /__symbols__ i2c_5)"
test "$(fdtget -t s "$dtb" "$node/typec@22" status)" = disabled
echo 'PASS draft board identity and disabled hardware nodes'
# Compile built-in candidates; no uploaded Image or DTB and no boot testing.
test "$missing" -eq 0
make -j"$(nproc)" Image
test -s arch/arm64/boot/Image
echo 'TINYHOME_012_COMPILE_PASS — NOT a bootable tablet release'
