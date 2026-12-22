#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
# Test the administration interface without running real package operations.
sh "$root/admin/test-admin.sh"
echo "TINYHOME_0132_ADMIN_PLAN_PASS (planning only)"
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
required=(PINCTRL_MSM8953 REGULATOR_QCOM_SMD_RPM USB_DWC3 USB_DWC3_QCOM PHY_QCOM_QUSB2 MMC_SDHCI_MSM QCOM_TSENS QCOM_SPMI_TEMP_ALARM WCN36XX QCOM_WCNSS_PIL QCOM_WCNSS_CTRL TOUCHSCREEN_GOODIX TYPEC_FUSB302 DRM_MSM DRM_MSM_MDP5 CHARGER_QCOM_SMBCHG BATTERY_PMI8994_FG)
# 0.13.10: compile the complete candidate CPU thermal/cpufreq dependency
# chain in the disposable Image, rather than only the TSENS sensor driver.
# Pinned drivers/cpufreq/Kconfig.arm, drivers/pmdomain/qcom/Kconfig,
# drivers/clk/qcom/Kconfig, drivers/interconnect/qcom/Kconfig and thermal.
# No Device Tree trip, cooling map, voltage, or hardware status is changed.
thermal_required=(CPU_FREQ CPUFREQ_DT ARM_QCOM_CPUFREQ_NVMEM NVMEM NVMEM_QCOM_QFPROM QCOM_CPR4PD QCOM_RPMPD QCOM_CLK_APCS_MSM8953 MSM_GCC_8953 INTERCONNECT INTERCONNECT_QCOM INTERCONNECT_QCOM_MSM8953 INTERCONNECT_CLK THERMAL_OF CPU_THERMAL CPU_FREQ_THERMAL THERMAL_DEFAULT_GOV_STEP_WISE THERMAL_GOV_STEP_WISE)
required+=("${thermal_required[@]}")
# 0.13.11: compile the WCNSS remoteproc, mailbox, shared-memory and WLAN
# chain. Pinned Kconfig dependencies; no firmware or radio activation.
wlan_required=(FW_LOADER MAILBOX QCOM_APCS_IPC HWSPINLOCK HWSPINLOCK_QCOM QCOM_SMEM QCOM_SMEM_STATE RPMSG RPMSG_QCOM_SMD QCOM_SMP2P QCOM_SMSM REMOTEPROC QCOM_WCNSS_PIL QCOM_MDT_LOADER QCOM_PIL_INFO QCOM_RPROC_COMMON QCOM_PAS QCOM_WCNSS_CTRL WCN36XX CFG80211 MAC80211 WLAN WLAN_VENDOR_ATH QCOM_SCM QCOM_SMD_RPM)
for symbol in "${wlan_required[@]}"; do
    if [[ " ${required[*]} " != *" $symbol "* ]]; then
        required+=("$symbol")
    fi
done
# 0.13.12: gate USB host/device, mass-storage and MMC block candidates.
# This is a disposable compile config; no role selection, power or I/O.
storage_required=(USB USB_GADGET USB_DWC3 USB_DWC3_QCOM USB_DWC3_DUAL_ROLE USB_ROLE_SWITCH USB_XHCI_HCD USB_XHCI_PLATFORM PHY_QCOM_QUSB2 GENERIC_PHY TYPEC TYPEC_TCPM TYPEC_FUSB302 I2C I2C_QUP DMADEVICES QCOM_BAM_DMA EXTCON POWER_SUPPLY SCSI BLK_DEV_SD USB_STORAGE USB_UAS MMC MMC_BLOCK MMC_SDHCI MMC_SDHCI_PLTFM MMC_SDHCI_MSM MMC_CQHCI)
for symbol in "${storage_required[@]}"; do
    if [[ " ${required[*]} " != *" $symbol "* ]]; then
        required+=("$symbol")
    fi
done
for symbol in ARCH_QCOM GPIOLIB PINCTRL_MSM QCOM_SMD_RPM USB_GADGET USB_ROLE_SWITCH USB_DWC3_DUAL_ROLE MMC MMC_SDHCI MMC_SDHCI_PLTFM THERMAL SPMI MFD_SPMI_PMIC I2C EXTCON REGULATOR POWER_SUPPLY WLAN WLAN_VENDOR_ATH CFG80211 MAC80211 RPMSG RPMSG_QCOM_SMD QCOM_SMEM REMOTEPROC INPUT INPUT_TOUCHSCREEN USB TYPEC TYPEC_TCPM DRM IOMMU_SUPPORT QCOM_SCM PM PM_OPP MEMCG CPUSETS CGROUP_SCHED CGROUP_CPUACCT CGROUP_BPF BPF_SYSCALL PSI NET_NS SECCOMP SECCOMP_FILTER OVERLAY_FS "${required[@]}"; do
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

# Gate early, before expensive DTB and schema work. olddefconfig can drop
# requested symbols whose dependencies are missing.
test "$missing" -eq 0
for symbol in "${thermal_required[@]}"; do
    grep -Fxq "CONFIG_$symbol=y" .config
    echo "PASS THERMAL_CHAIN_BUILTIN $symbol"
done
echo "TINYHOME_01310_THERMAL_CONFIG_PASS count=${#thermal_required[@]} (compile candidates only)"

for symbol in "${wlan_required[@]}"; do
    grep -Fxq "CONFIG_$symbol=y" .config
    echo "PASS WLAN_CHAIN_BUILTIN $symbol"
done
echo "TINYHOME_01311_WLAN_CONFIG_PASS count=${#wlan_required[@]} (compile candidates only)"

for symbol in "${storage_required[@]}"; do
    grep -Fxq "CONFIG_$symbol=y" .config
    echo "PASS USB_STORAGE_CHAIN_BUILTIN $symbol"
done
echo "TINYHOME_01312_USB_STORAGE_CONFIG_PASS count=${#storage_required[@]} (compile candidates only)"

# Stage a device-tree draft in the temporary kernel tree, not the user device.
target=msm8953-lenovo-tb-x704f-review
cp "$root/integration/board-review.dts" "arch/arm64/boot/dts/qcom/$target.dts"
printf '\ndtb-$(CONFIG_ARCH_QCOM) += %s.dtb\n' "$target" >> arch/arm64/boot/dts/qcom/Makefile
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
dtb="arch/arm64/boot/dts/qcom/$target.dtb"
test "$(fdtget -t u "$dtb" / qcom,board-id)" = "11 0"
test "$(fdtget -t u "$dtb" / qcom,msm-id)" = "293 0 304 0"
fdtget -t s "$dtb" / compatible | grep -w 'lenovo,tb-x704f'
for symbol in tinyhome_review_regulators hsusb_phy sdhc_1 sdhc_2 wcnss usb3 gpu mdss spmi_bus pmi8950_smbcharger pmi8950_fg pmi8950_wled i2c_2 i2c_3 i2c_5 mpss ipa; do
    node="$(fdtget -t s "$dtb" /__symbols__ "$symbol")"
    test "$(fdtget -t s "$dtb" "$node" status)" = disabled
    echo "PASS REVIEW_NODE_DISABLED $symbol"
done
node="$(fdtget -t s "$dtb" /__symbols__ i2c_5)"
test "$(fdtget -t s "$dtb" "$node/typec@22" status)" = disabled
echo 'PASS draft board identity and disabled hardware nodes'
# Verify compiled phandle mappings, pin configuration and reserved-memory
# geometry rather than trusting textual source alone.
python3 "$root/integration/verify-review-dtb.py" "$dtb"
# Diagnostic schema pass. Existing upstream/schema gaps are NOT waived.
# A green compile with diagnostics is explicitly not schema approval.
command -v dt-mk-schema
command -v dt-validate
dt-doc-validate --version
find Documentation/devicetree/bindings -name '*.yaml' > "$work/schema-files"
dt-mk-schema -j @"$work/schema-files" > "$work/schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/schema.json"
schema_rc=0
dt-validate -s "$work/schema.json" "$dtb" > "$work/validation.log" 2>&1 || schema_rc=$?
cat "$work/validation.log"
echo "SCHEMA_EXIT_STATUS=$schema_rc"
if [ "$schema_rc" -ne 0 ] || [ -s "$work/validation.log" ]; then
    echo 'SCHEMA_REVIEW_REQUIRED — diagnostics exist; not approved for boot'
else
    echo 'SCHEMA_NO_DIAGNOSTICS — not approval for boot'
fi
# Compare against a synthetic SoC/PMIC-only baseline using identical schemas.
# This is not a real board and must never be booted.
baseline=msm8953-tinyhome-soc-baseline
cat > "arch/arm64/boot/dts/qcom/$baseline.dts" <<'EOF'
/dts-v1/;
#include "msm8953.dtsi"
#include "pm8953.dtsi"
#include "pmi8950.dtsi"
/ {
    model = "TinyHome synthetic diagnostic baseline";
    compatible = "lenovo,tb-x704f", "qcom,msm8953";
    qcom,board-id = <11 0>;
    qcom,msm-id = <293 0>, <304 0>;
};
EOF
printf '\ndtb-$(CONFIG_ARCH_QCOM) += %s.dtb\n' "$baseline" >> arch/arm64/boot/dts/qcom/Makefile
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$baseline.dtb"
base_dtb="arch/arm64/boot/dts/qcom/$baseline.dtb"
base_rc=0
dt-validate -s "$work/schema.json" "$base_dtb" > "$work/baseline.log" 2>&1 || base_rc=$?
echo "BASELINE_SCHEMA_EXIT_STATUS=$base_rc"
cat "$work/baseline.log"
# Exact diagnostic-line multiset comparison, not a waiver or defect count.
python3 - "$work/baseline.log" "$work/validation.log" "$base_dtb" "$dtb" <<'PY'
from collections import Counter
import sys
def read(log, dtb):
    with open(log) as f:
        return Counter(line.strip().replace(dtb, "<DTB>") for line in f if line.strip())
base, review = read(sys.argv[1], sys.argv[3]), read(sys.argv[2], sys.argv[4])
for name, group in (("COMMON", base & review), ("REVIEW_ONLY", review-base), ("BASELINE_ONLY", base-review)):
    print(f"SCHEMA_{name}_LINES={sum(group.values())}")
    if name != "COMMON":
        for line, count in sorted(group.items()):
            print(f"{name} [{count}] {line}")
print("SCHEMA_COMPARISON_DIAGNOSTIC_ONLY")
PY
test "$base_rc" -eq 0
# 0.13: review two binding defects observed in CI run 50684499365.
# Stock review: 59 primary diagnostics; synthetic baseline: 56.
# The binding proposal runs on the SAME DTB; never edit power settings,
# compatible strings in the DTB, or disabled nodes to silence diagnostics.
test "$schema_rc" -eq 0
review_dtb_sha="$(sha256sum "$dtb")"
python3 - <<'PYBIND'
from pathlib import Path
import re

def replace_once(path, old, new):
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit("FAIL binding source changed: " + path)
    p.write_text(text.replace(old, new), encoding="utf-8")

# Register the existing board identity under its actual MSM8953 fallback.
replace_once("Documentation/devicetree/bindings/arm/qcom.yaml",
             "              - flipkart,rimob\n              - motorola,potter",
             "              - flipkart,rimob\n              - lenovo,tb-x704f\n              - motorola,potter")
# In the pinned RPM binding, the old regexp matches "status" via bare s.
# Group and anchor ALL alternatives, and require digits on numbered rails.
old = "^((s|l|lvs|5vs)[0-9]*)|(boost-bypass)|(bob)$"
new = "^(?:(?:s|l|lvs|5vs)[0-9]+|boost-bypass|bob)$"
for name in ("s1", "l5", "lvs1", "5vs2", "boost-bypass", "bob"):
    assert re.search(new, name), name
for name in ("status", "s", "l", "supply", "l5-extra", "prefixbob"):
    assert not re.search(new, name), name
replace_once("Documentation/devicetree/bindings/regulator/qcom,smd-rpm-regulator.yaml",
             old, new)
# The generic OPP binding already defines and constrains these two properties
# (including the bandwidth dependency on opp-peak-kBps). The pinned OPP
# framework reads both. Allow them in the closed Kryo/Krait child schema.
# Keep all frequencies, voltages, bandwidths and suspend flags unchanged.
replace_once("Documentation/devicetree/bindings/opp/opp-v2-kryo-cpu.yaml",
             "      opp-peak-kBps: true\n",
             "      opp-peak-kBps: true\n\n      opp-avg-kBps: true\n\n      opp-suspend: true\n")
# 0.13.6: the pinned msm8953.dtsi links GCC to rpmpd MSM8953_VDDCX.
# The platform bus attaches the device's PM domain before driver probe
# (drivers/base/platform.c). Describe this existing single supply domain;
# do not edit the DTS or require a domain on other SoC variants.
replace_once("Documentation/devicetree/bindings/clock/qcom,gcc-msm8953.yaml",
             "allOf:\n  - $ref: qcom,gcc.yaml#\n",
             "allOf:\n  - $ref: qcom,gcc.yaml#\n"
             "  - if:\n"
             "      properties:\n"
             "        compatible:\n"
             "          const: qcom,gcc-msm8953\n"
             "    then:\n"
             "      properties:\n"
             "        power-domains:\n"
             "          maxItems: 1\n")
PYBIND
git diff --check
dt-mk-schema -j @"$work/schema-files" > "$work/proposed-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/proposed-schema.json"
proposed_rc=0
dt-validate -s "$work/proposed-schema.json" "$dtb" > "$work/proposed-validation.log" 2>&1 || proposed_rc=$?
cat "$work/proposed-validation.log"
echo "PROPOSED_SCHEMA_EXIT_STATUS=$proposed_rc"
test "$proposed_rc" -eq 0
python3 "$root/integration/compare-schema-diagnostics.py" "$work/baseline.log" "$work/validation.log" "$work/proposed-validation.log"
# 0.13.5: require the 11 documented OPP diagnostics to disappear without
# altering the compiled DTB, or introducing new primary diagnostic lines.
test "$review_dtb_sha" = "$(sha256sum "$dtb")"
python3 - "$work/validation.log" "$work/proposed-validation.log" <<'PYOPP'
from pathlib import Path
import sys

def opp_errors(path):
    return [line for line in Path(path).read_text().splitlines()
            if ".dtb: opp-table-cpu" in line
            and "(operating-points-v2-kryo-cpu):" in line
            and ("'opp-avg-kBps'" in line or "'opp-suspend'" in line)]

stock, proposed = map(opp_errors, sys.argv[1:])
if len(stock) != 11 or proposed:
    raise SystemExit(f"FAIL OPP diagnostic gate: stock={len(stock)} proposed={len(proposed)}")
print("TINYHOME_0135_OPP_BINDING_PASS stock=11 proposed=0 (unchanged review DTB)")
PYOPP
# Require the one GCC power-domain diagnostic observed in build 8 to vanish.
# The global comparator above also refuses any new primary diagnostic.
python3 - "$work/validation.log" "$work/proposed-validation.log" <<'PYGCC'
from pathlib import Path
import sys

def gcc_errors(path):
    return [line for line in Path(path).read_text().splitlines()
            if ".dtb: clock-controller@1800000 (qcom,gcc-msm8953):" in line
            and "'power-domains' was unexpected" in line]

stock, proposed = map(gcc_errors, sys.argv[1:])
if len(stock) != 1 or proposed:
    raise SystemExit(f"FAIL GCC diagnostic gate: stock={len(stock)} proposed={len(proposed)}")
print("TINYHOME_0136_GCC_BINDING_PASS stock=1 proposed=0 (unchanged review DTB)")
PYGCC
echo 'TINYHOME_013_BINDING_REVIEW_PASS — local schema proposal only'
# 0.13.7: PM8953 MPP is disabled and already uses the pm8950-mpp driver
# compatible. The parent schema dispatches gpio@ to pmic-gpio and mpps@
# to pmic-mpp. Rename the node only, keeping all properties and phandles.
cp "$dtb" "$work/pre-mpp.dtb"
old_mpp="$(fdtget -t s "$dtb" /__symbols__ pm8953_mpps)"
test "${old_mpp##*/}" = gpio@a000
test "$(fdtget -t s "$dtb" "$old_mpp" compatible)" = "qcom,pm8950-mpp qcom,spmi-mpp"
test "$(fdtget -t s "$dtb" "$old_mpp" status)" = disabled
python3 - <<'PYMPP'
from pathlib import Path
p = Path("arch/arm64/boot/dts/qcom/pm8953.dtsi")
text = p.read_text()
old, new = "pm8953_mpps: gpio@a000 {", "pm8953_mpps: mpps@a000 {"
if text.count(old) != 1:
    raise SystemExit("FAIL unexpected PM8953 MPP source")
p.write_text(text.replace(old, new))
PYMPP
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
new_mpp="$(fdtget -t s "$dtb" /__symbols__ pm8953_mpps)"
test "$new_mpp" = "${old_mpp%/*}/mpps@a000"
test "$(fdtget -t s "$dtb" "$new_mpp" status)" = disabled
dtc -q -I dtb -O dts "$work/pre-mpp.dtb" > "$work/pre-mpp.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-mpp.dts"
python3 - "$work/pre-mpp.dts" "$work/post-mpp.dts" "$old_mpp" "$new_mpp" <<'PYDTB'
from pathlib import Path
import sys
a, b = [Path(p).read_text().splitlines() for p in sys.argv[1:3]]
old_path, new_path = sys.argv[3:]
# The unsorted dtc dump must be byte-for-byte identical except the node
# declaration and its symbol path. In particular no phandle or status change.
if len(a) != len(b):
    raise SystemExit("FAIL DTB line count changed")
changes = [(x.strip(), y.strip()) for x, y in zip(a, b) if x != y]
expected = [("gpio@a000 {", "mpps@a000 {"),
            (f'pm8953_mpps = "{old_path}";', f'pm8953_mpps = "{new_path}";')]
if changes != expected:
    raise SystemExit(f"FAIL unexpected DTB differences: {changes[:10]}")
print("PASS MPP node name and symbol path are the only DTB changes")
PYDTB
python3 "$root/integration/verify-review-dtb.py" "$dtb"
mpp_rc=0
dt-validate -s "$work/proposed-schema.json" "$dtb" > "$work/mpp-validation.log" 2>&1 || mpp_rc=$?
cat "$work/mpp-validation.log"
test "$mpp_rc" -eq 0
python3 - "$work/proposed-validation.log" "$work/mpp-validation.log" <<'PYMPPGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
removed, added = before - after, after - before
expected = Counter({s: n for s, n in before.items()
    if s.startswith("pmic@0 (qcom,pm8953): gpio@a000:compatible:")})
if sum(expected.values()) != 2 or removed != expected or added:
    raise SystemExit(f"FAIL MPP schema delta: removed={removed} added={added}")
print(f"TINYHOME_0137_MPP_PASS before={sum(before.values())} after={sum(after.values())} removed=2 added=0 (disabled)")
PYMPPGATE
# 0.13.8: propose the SoC-specific QFPROM compatible for the inherited
# MSM8953 node, retaining the existing generic driver fallback. The pinned
# qfprom driver matches qcom,qfprom and enables its write callback only
# when additional register resources and SoC data/clock are available.
# This stage must preserve the single corrected/read-only region.
qnode="$(fdtget -t s "$dtb" /__symbols__ qfprom)"
test "$(fdtget -t s "$dtb" "$qnode" compatible)" = "qcom,qfprom"
test "$(fdtget -t x "$dtb" "$qnode" reg)" = "a4000 1000"
cp "$dtb" "$work/pre-qfprom.dtb"
python3 - <<'PYQFP'
from pathlib import Path
def replace_once(path, old, new):
    p = Path(path)
    text = p.read_text()
    if text.count(old) != 1:
        raise SystemExit("FAIL unexpected QFPROM source: " + path)
    p.write_text(text.replace(old, new))
replace_once("Documentation/devicetree/bindings/nvmem/qcom,qfprom.yaml",
             "          - qcom,msm8937-qfprom\n",
             "          - qcom,msm8937-qfprom\n          - qcom,msm8953-qfprom\n")
replace_once("arch/arm64/boot/dts/qcom/msm8953.dtsi",
             'compatible = "qcom,qfprom";',
             'compatible = "qcom,msm8953-qfprom", "qcom,qfprom";')
PYQFP
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
test "$(fdtget -t s "$dtb" /__symbols__ qfprom)" = "$qnode"
test "$(fdtget -t s "$dtb" "$qnode" compatible)" = "qcom,msm8953-qfprom qcom,qfprom"
test "$(fdtget -t x "$dtb" "$qnode" reg)" = "a4000 1000"
dtc -q -I dtb -O dts "$work/pre-qfprom.dtb" > "$work/pre-qfprom.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-qfprom.dts"
python3 - "$work/pre-qfprom.dts" "$work/post-qfprom.dts" <<'PYQDTB'
from pathlib import Path
import sys
a, b = [Path(p).read_text().splitlines() for p in sys.argv[1:]]
if len(a) != len(b):
    raise SystemExit("FAIL QFPROM DTB line count changed")
changes = [(x.strip(), y.strip()) for x, y in zip(a, b) if x != y]
# dtc can render string lists with either comma-separated quotes or \0.
expected = ('compatible = "qcom,qfprom";',
            'compatible = "qcom,msm8953-qfprom", "qcom,qfprom";')
alternate = (expected[0], r'compatible = "qcom,msm8953-qfprom\0qcom,qfprom";')
if changes not in ([expected], [alternate]):
    raise SystemExit(f"FAIL unexpected QFPROM DTB differences: {changes[:10]}")
print("PASS QFPROM compatible only; register ranges and all properties unchanged")
PYQDTB
python3 "$root/integration/verify-review-dtb.py" "$dtb"
dt-mk-schema -j @"$work/schema-files" > "$work/qfprom-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/qfprom-schema.json"
qfprom_rc=0
dt-validate -s "$work/qfprom-schema.json" "$dtb" > "$work/qfprom-validation.log" 2>&1 || qfprom_rc=$?
cat "$work/qfprom-validation.log"
test "$qfprom_rc" -eq 0
python3 - "$work/mpp-validation.log" "$work/qfprom-validation.log" <<'PYQGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
removed, added = before - after, after - before
expected = Counter({s: n for s, n in before.items()
    if s.startswith("efuse@a4000 (qcom,qfprom): compatible:")})
if sum(expected.values()) != 2 or removed != expected or added:
    raise SystemExit(f"FAIL QFPROM schema delta: removed={removed} added={added}")
print(f"TINYHOME_0138_QFPROM_PASS before={sum(before.values())} after={sum(after.values())} removed=2 added=0 (single read-only region)")
PYQGATE
# 0.13.9: align APCS binding register order with its own example and the
# pinned MSM8953 DTS; apcs_get_regmap uses named resources in the driver.
# The fifth cci-icc clock is used by devm_pm_opp_set_clkname. Preserve the
# four-clock example as a valid form; never change register addresses,
# assigned clock rates, CPR settings or the DTB to silence diagnostics.
apcs_dtb_sha="$(sha256sum "$dtb")"
python3 - <<'PYAPCS'
from pathlib import Path
p = Path("Documentation/devicetree/bindings/clock/qcom,apcs-msm8953.yaml")
text = p.read_text()
def replace_once(old, new):
    global text
    if text.count(old) != 1:
        raise SystemExit("FAIL unexpected APCS binding source: " + old)
    text = text.replace(old, new)
replace_once("""  reg:
    items:
      - description: CPU0 Mux/Divider/Gate region
      - description: CPU0 Mux/Divider/Gate region
      - description: CCI Mux/Divider/Gate region
      - description: CPU0 PLL region
      - description: CPU4 PLL region
      - description: CCI PLL region

  reg-names:
    items:
      - const: cpu0_rcg_cbr
      - const: cpu4_rcg_cbr
      - const: cci_rcg_cbr
      - const: cpu0_pll
      - const: cpu4_pll
      - const: cci_pll
""", """  reg:
    items:
      - description: CPU4 Mux/Divider/Gate region
      - description: CPU4 PLL region
      - description: CPU0 Mux/Divider/Gate region
      - description: CPU0 PLL region
      - description: CCI PLL region
      - description: CCI Mux/Divider/Gate region

  reg-names:
    items:
      - const: cpu4_rcg_cbr
      - const: cpu4_pll
      - const: cpu0_rcg_cbr
      - const: cpu0_pll
      - const: cci_pll
      - const: cci_rcg_cbr
""")
replace_once("  clocks:\n    items:", "  clocks:\n    minItems: 4\n    items:")
replace_once("      - description: auxillary external clock (GPLL4)\n",
             "      - description: auxillary external clock (GPLL4)\n"
             "      - description: Cache interconnect clock used for OPP control\n")
replace_once("  clock-names:\n    items:", "  clock-names:\n    minItems: 4\n    items:")
replace_once("      - const: gpll4\n", "      - const: gpll4\n      - const: cci-icc\n")
replace_once("<&gcc GPLL2_EARLY>;\n", "<&gcc GPLL2_EARLY>,\n")
p.write_text(text)
PYAPCS
git diff --check
dt-mk-schema -j @"$work/schema-files" > "$work/apcs-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/apcs-schema.json"
apcs_rc=0
dt-validate -s "$work/apcs-schema.json" "$dtb" > "$work/apcs-validation.log" 2>&1 || apcs_rc=$?
cat "$work/apcs-validation.log"
test "$apcs_rc" -eq 0
test "$apcs_dtb_sha" = "$(sha256sum "$dtb")"
python3 - "$work/qfprom-validation.log" "$work/apcs-validation.log" <<'PYAPCSGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
removed, added = before - after, after - before
prefix = "clock-controller@b011050 (qcom,apcs-cc-msm8953): "
expected = Counter({s: n for s, n in before.items()
    if s.startswith(prefix) and s[len(prefix):].startswith(("clock-names:", "clocks:", "reg-names:"))})
if sum(expected.values()) != 7 or removed != expected or added:
    raise SystemExit(f"FAIL APCS schema delta: removed={removed} added={added}")
print(f"TINYHOME_0139_APCS_PASS before={sum(before.values())} after={sum(after.values())} removed=7 added=0 (unchanged DTB)")
PYAPCSGATE
# 0.13.13: address the remaining APCS naming diagnostic from qcom-soc.yaml.
# Follow its SoC-IP naming convention, retaining the pinned driver's exact
# legacy compatible as fallback. No driver, register, clock or power changes.
cp "$dtb" "$work/pre-apcs-name.dtb"
apcs_node="$(fdtget -t s "$dtb" /__symbols__ apcscc)"
test "$(fdtget -t s "$dtb" "$apcs_node" compatible)" = "qcom,apcs-cc-msm8953"
python3 - <<'PYAPCSNAME'
from pathlib import Path
def replace_once(path, old, new):
    p = Path(path)
    text = p.read_text()
    if text.count(old) != 1:
        raise SystemExit("FAIL unexpected APCS naming source: " + path)
    p.write_text(text.replace(old, new))
# The legacy spelling is the actual OF driver match in the pinned kernel.
driver = Path("drivers/clk/qcom/apcs-msm8953.c").read_text()
if driver.count('{ .compatible = "qcom,apcs-cc-msm8953", },') != 1:
    raise SystemExit("FAIL unexpected APCS driver match")
replace_once("Documentation/devicetree/bindings/clock/qcom,apcs-msm8953.yaml",
             "  compatible:\n    enum:\n      - qcom,apcs-cc-msm8953\n",
             "  compatible:\n    oneOf:\n"
             "      - const: qcom,apcs-cc-msm8953\n"
             "      - items:\n"
             "          - const: qcom,msm8953-apcs-cc\n"
             "          - const: qcom,apcs-cc-msm8953\n")
replace_once("arch/arm64/boot/dts/qcom/msm8953.dtsi",
             'compatible = "qcom,apcs-cc-msm8953";',
             'compatible = "qcom,msm8953-apcs-cc", "qcom,apcs-cc-msm8953";')
PYAPCSNAME
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
test "$(fdtget -t s "$dtb" /__symbols__ apcscc)" = "$apcs_node"
test "$(fdtget -t s "$dtb" "$apcs_node" compatible)" = "qcom,msm8953-apcs-cc qcom,apcs-cc-msm8953"
dtc -q -I dtb -O dts "$work/pre-apcs-name.dtb" > "$work/pre-apcs-name.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-apcs-name.dts"
python3 - "$work/pre-apcs-name.dts" "$work/post-apcs-name.dts" <<'PYAPCSNAMEDTB'
from pathlib import Path
import sys
a, b = [Path(p).read_text().splitlines() for p in sys.argv[1:]]
if len(a) != len(b):
    raise SystemExit("FAIL APCS naming changed DTB line count")
changes = [(x.strip(), y.strip()) for x, y in zip(a, b) if x != y]
old = 'compatible = "qcom,apcs-cc-msm8953";'
new = 'compatible = "qcom,msm8953-apcs-cc", "qcom,apcs-cc-msm8953";'
alternate = r'compatible = "qcom,msm8953-apcs-cc\0qcom,apcs-cc-msm8953";'
if changes not in ([(old, new)], [(old, alternate)]):
    raise SystemExit(f"FAIL unexpected APCS naming DTB delta: {changes[:10]}")
print("PASS APCS naming only; existing fallback and all resources preserved")
PYAPCSNAMEDTB
dt-mk-schema -j @"$work/schema-files" > "$work/apcs-name-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/apcs-name-schema.json"
apcs_name_rc=0
dt-validate -s "$work/apcs-name-schema.json" "$dtb" > "$work/apcs-name-validation.log" 2>&1 || apcs_name_rc=$?
cat "$work/apcs-name-validation.log"
test "$apcs_name_rc" -eq 0
python3 - "$work/apcs-validation.log" "$work/apcs-name-validation.log" <<'PYAPCSNAMEGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s, n in before.items()
    if s.startswith("clock-controller@b011050 (qcom,apcs-cc-msm8953): compatible:")
    and "does not contain items matching the given schema" in s})
removed, added = before - after, after - before
if sum(expected.values()) != 1 or removed != expected or added:
    raise SystemExit(f"FAIL APCS naming delta: removed={removed} added={added}")
print(f"TINYHOME_01313_APCS_NAME_PASS before={sum(before.values())} after={sum(after.values())} removed=1 added=0 (legacy fallback)")
PYAPCSNAMEGATE
# 0.13.14: describe three existing CAMSS interconnect paths from the
# pinned driver. The camera remains disabled; no DTS or bandwidth change.
camss_node="$(fdtget -t s "$dtb" /__symbols__ camss)"
test "$(fdtget -t s "$dtb" "$camss_node" status)" = disabled
test "$(fdtget -t s "$dtb" "$camss_node" interconnect-names)" = "cam_vfe0_mem cam_vfe1_mem cam_ahb"
camss_sha="$(sha256sum "$dtb")"
python3 - <<'PYCAMSS'
from pathlib import Path
import re
driver = Path("drivers/media/platform/qcom/camss/camss.c").read_text()
resource = driver.split("static const struct resources_icc icc_res_8x53[] = {", 1)[1].split("\n};", 1)[0]
if set(re.findall(r'\.name = "([^"]+)"', resource)) != {"cam_ahb", "cam_vfe0_mem", "cam_vfe1_mem"}:
    raise SystemExit("FAIL CAMSS source resource names changed")
soc = driver.split("static const struct camss_resources msm8953_resources = {", 1)[1].split("\n};", 1)[0]
if ".icc_res = icc_res_8x53," not in soc or "icc_res[i].name" not in driver:
    raise SystemExit("FAIL CAMSS driver resource mapping changed")
p = Path("Documentation/devicetree/bindings/media/qcom,msm8953-camss.yaml")
text = p.read_text()
old = "  iommus:\n    maxItems: 1\n"
new = old + """
  interconnects:
    items:
      - description: VFE0 to memory
      - description: VFE1 to memory
      - description: CPU to camera configuration bus

  interconnect-names:
    items:
      - const: cam_vfe0_mem
      - const: cam_vfe1_mem
      - const: cam_ahb
"""
if text.count(old) != 1 or text.count("additionalProperties: false\n") != 1:
    raise SystemExit("FAIL CAMSS binding source changed")
text = text.replace(old, new)
# Preserve existing examples without paths, but require names and paths
# together when either appears. The closed schema stays closed.
text = text.replace("additionalProperties: false\n",
    "dependencies:\n  interconnects: [interconnect-names]\n  interconnect-names: [interconnects]\n\nadditionalProperties: false\n")
p.write_text(text)
PYCAMSS
git diff --check
dt-mk-schema -j @"$work/schema-files" > "$work/camss-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/camss-schema.json"
camss_rc=0
dt-validate -s "$work/camss-schema.json" "$dtb" > "$work/camss-validation.log" 2>&1 || camss_rc=$?
cat "$work/camss-validation.log"
test "$camss_rc" -eq 0
test "$camss_sha" = "$(sha256sum "$dtb")"
python3 - "$work/apcs-name-validation.log" "$work/camss-validation.log" <<'PYCAMSSGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s, n in before.items()
    if s.startswith("camss@1b00020 (qcom,msm8953-camss):")
    and "'interconnect-names', 'interconnects'" in s})
removed, added = before - after, after - before
if sum(expected.values()) != 1 or removed != expected or added:
    raise SystemExit(f"FAIL CAMSS schema delta: removed={removed} added={added}")
print(f"TINYHOME_01314_CAMSS_PASS before={sum(before.values())} after={sum(after.values())} removed=1 added=0 (unchanged DTB, disabled)")
PYCAMSSGATE
# 0.13.15: fix the two digital codec clock-name ordering diagnostics.
# Reorder complete clock/name pairs to agree with the existing binding.
# The pinned driver uses named lookups. Preserve all providers, arguments,
# inherited status and clock rates; no audio hardware activation.
cp "$dtb" "$work/pre-codec-clock.dtb"
codec_node="$(fdtget -t s "$dtb" /__symbols__ lpass_codec)"
test "$(fdtget -t s "$dtb" "$codec_node" clock-names)" = "mclk ahbix-clk"
python3 - <<'PYCODECCLOCK'
from pathlib import Path
src = Path("sound/soc/codecs/msm8916-wcd-digital.c").read_text()
for name in ("ahbix-clk", "mclk"):
    if f'devm_clk_get(dev, "{name}")' not in src:
        raise SystemExit("FAIL codec source named clock lookup changed")
binding = Path("Documentation/devicetree/bindings/sound/qcom,msm8916-wcd-digital-codec.yaml").read_text()
if "  clock-names:\n    items:\n      - const: ahbix-clk\n      - const: mclk\n" not in binding:
    raise SystemExit("FAIL codec binding order changed")
p = Path("arch/arm64/boot/dts/qcom/msm8953.dtsi")
text = p.read_text()
start = text.index("lpass_codec: codec@c0f0000 {")
end = text.index("\n\t\t};", start)
node = text[start:end]
old = """clocks = <&q6afecc LPASS_CLK_ID_INTERNAL_DIGITAL_CODEC_CORE
\t\t\t\t\t   LPASS_CLK_ATTRIBUTE_COUPLE_NO>,
\t\t\t\t <&xo_board>;
\t\t\tclock-names = "mclk", "ahbix-clk";"""
new = """clocks = <&xo_board>,
\t\t\t\t <&q6afecc LPASS_CLK_ID_INTERNAL_DIGITAL_CODEC_CORE
\t\t\t\t\t   LPASS_CLK_ATTRIBUTE_COUPLE_NO>;
\t\t\tclock-names = "ahbix-clk", "mclk";"""
# Match the exact pinned source, not a global property replacement.
if node.count(old) != 1:
    raise SystemExit("FAIL unexpected codec clock source")
p.write_text(text[:start] + node.replace(old, new) + text[end:])
PYCODECCLOCK
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
test "$(fdtget -t s "$dtb" /__symbols__ lpass_codec)" = "$codec_node"
test "$(fdtget -t s "$dtb" "$codec_node" clock-names)" = "ahbix-clk mclk"
dtc -q -I dtb -O dts "$work/pre-codec-clock.dtb" > "$work/pre-codec-clock.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-codec-clock.dts"
python3 - "$work/pre-codec-clock.dtb" "$dtb" "$work/pre-codec-clock.dts" "$work/post-codec-clock.dts" <<'PYCODECDTB'
from pathlib import Path
import subprocess
import sys
a, b, dsa, dsb = sys.argv[1:]
def fdt(blob, path, prop, kind):
    return subprocess.check_output(["fdtget", "-t", kind, blob, path, prop], text=True).split()
def node(blob, label):
    return fdt(blob, "/__symbols__", label, "s")[0]
def nums(blob, path, prop):
    return [int(x, 16) for x in fdt(blob, path, prop, "x")]
def mapping(blob):
    p = node(blob, "lpass_codec")
    providers = {}
    for label, count in (("q6afecc", 2), ("xo_board", 0)):
        path = node(blob, label)
        ph = nums(blob, path, "phandle")
        cells = nums(blob, path, "#clock-cells")
        if len(ph) != 1 or cells != [count]:
            raise SystemExit("FAIL codec provider shape")
        providers[ph[0]] = (label, count)
    names = fdt(blob, p, "clock-names", "s")
    raw = nums(blob, p, "clocks")
    result = {}
    i = 0
    for name in names:
        if i >= len(raw) or raw[i] not in providers or name in result:
            raise SystemExit("FAIL codec clock list shape")
        label, count = providers[raw[i]]
        if i + count >= len(raw):
            raise SystemExit("FAIL truncated clock arguments")
        result[name] = (label, raw[i+1:i+1+count])
        i += count + 1
    if i != len(raw):
        raise SystemExit("FAIL trailing clock cells")
    return result
old, new = mapping(a), mapping(b)
if old != new or set(new) != {"mclk", "ahbix-clk"} or new["mclk"][0] != "q6afecc" or new["ahbix-clk"] != ("xo_board", []):
    raise SystemExit(f"FAIL codec named clock mapping changed: {old!r} -> {new!r}")
old_lines, new_lines = [Path(p).read_text().splitlines() for p in (dsa, dsb)]
if len(old_lines) != len(new_lines):
    raise SystemExit("FAIL codec DTB line count changed")
changes = [(x.strip(), y.strip()) for x, y in zip(old_lines, new_lines) if x != y]
if len(changes) != 2 or {x.split(" =",1)[0] for x,y in changes} != {"clocks", "clock-names"} or any(x.split(" =",1)[0] != y.split(" =",1)[0] for x,y in changes):
    raise SystemExit(f"FAIL unexpected codec DTB delta: {changes[:10]}")
print("PASS codec clock order only; named clock providers and args preserved")
PYCODECDTB
codec_rc=0
dt-validate -s "$work/camss-schema.json" "$dtb" > "$work/codec-clock-validation.log" 2>&1 || codec_rc=$?
cat "$work/codec-clock-validation.log"
test "$codec_rc" -eq 0
python3 - "$work/camss-validation.log" "$work/codec-clock-validation.log" <<'PYCODECGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s, n in before.items()
    if s.startswith("codec@c0f0000 (qcom,msm8916-wcd-digital-codec): clock-names:")})
removed, added = before - after, after - before
if sum(expected.values()) != 2 or removed != expected or added:
    raise SystemExit(f"FAIL codec clock schema delta: removed={removed} added={added}")
print(f"TINYHOME_01315_CODEC_CLOCK_PASS before={sum(before.values())} after={sum(after.values())} removed=2 added=0 (same named clock mapping)")
PYCODECGATE
# 0.13.16: document the three existing QDSP6 voice services in APR.
# The same missing enum entries trigger diagnostics in APR, SMD and ADSP
# bindings. Keep the final DTB byte-for-byte identical; ADSP stays disabled.
apr_sha="$(sha256sum "$dtb")"
python3 - "$dtb" <<'PYAPRVOICE'
from pathlib import Path
import re
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)[0]
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL APR_VOICE {what}: {actual!r} != {expected!r}")
    print("PASS APR_VOICE " + what)
header = Path("include/dt-bindings/soc/qcom,apr.h").read_text()
makefile = Path("sound/soc/qcom/qdsp6/Makefile").read_text()
lpass = node("lpass")
apr = lpass + "/smd-edge/apr"
check(fdt("-t", "s", dtb, lpass, "status"), ["disabled"], "ADSP disabled")
check(fdt("-t", "s", dtb, apr, "compatible"), ["qcom,apr-v2"], "APR transport")
check(fdt("-t", "u", dtb, apr, "qcom,domain"), ["4"], "ADSP domain")
check(fdt("-t", "s", dtb, apr, "qcom,smd-channels"), ["apr_audio_svc"], "APR channel")
services = (("q6mvm", "MVM", 9), ("q6cvs", "CVS", 10), ("q6cvp", "CVP", 11))
for label, suffix, ident in services:
    src = Path(f"sound/soc/qcom/qdsp6/{label}.c").read_text()
    check(f'{{ .compatible = "qcom,{label}" }}' in src and "module_apr_driver(" in src,
          True, label + " existing APR driver match")
    check(any(line.startswith("obj-$(CONFIG_SND_SOC_QDSP6_Q6VOICE)") and label+".o" in line
              for line in makefile.splitlines()), True, label + " existing build rule")
    m = re.search(r"^#define\s+APR_SVC_ADSP_" + suffix + r"\s+(0x[0-9A-Fa-f]+)\s*$", header, re.M)
    check(int(m.group(1),16) if m else None, ident, label + " pinned service ID")
    p = node(label)
    check(p, apr + f"/service@{ident:x}", label + " hierarchy")
    check(fdt("-t", "s", dtb, p, "compatible"), ["qcom,"+label], label + " compatible")
    check(fdt("-t", "u", dtb, p, "reg"), [str(ident)], label + " compiled service ID")
check(node("q6voicedai"), node("q6mvm") + "/dais", "voice DAI hierarchy")
check(fdt("-t", "s", dtb, node("q6voicedai"), "compatible"), ["qcom,q6voice-dais"], "voice DAI compatible")
p = Path("Documentation/devicetree/bindings/soc/qcom/qcom,apr.yaml")
text = p.read_text()
old = "          - qcom,q6adm\n          - qcom,q6apm\n"
new = "          - qcom,q6adm\n          - qcom,q6mvm\n          - qcom,q6cvs\n          - qcom,q6cvp\n          - qcom,q6apm\n"
if text.count(old) != 1:
    raise SystemExit("FAIL APR binding source changed")
# Add only the three exact compatible strings with matching drivers;
# no wildcard, changes to shared service ranges or firmware selection.
p.write_text(text.replace(old, new))
PYAPRVOICE
git diff --check
dt-mk-schema -j @"$work/schema-files" > "$work/apr-voice-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/apr-voice-schema.json"
apr_rc=0
dt-validate -s "$work/apr-voice-schema.json" "$dtb" > "$work/apr-voice-validation.log" 2>&1 || apr_rc=$?
cat "$work/apr-voice-validation.log"
test "$apr_rc" -eq 0
test "$apr_sha" = "$(sha256sum "$dtb")"
python3 - "$work/codec-clock-validation.log" "$work/apr-voice-validation.log" <<'PYAPRGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter()
for service, addr in (("q6mvm", "9"), ("q6cvs", "a"), ("q6cvp", "b")):
    for prefix in ("remoteproc@c200000 (qcom,msm8953-adsp-pil): smd-edge:apr:",
                   "smd-edge: apr:", "apr (qcom,apr-v2): "):
        matches = Counter({s: n for s,n in before.items()
            if s.startswith(prefix + f"service@{addr}:compatible:0:")
            and f"'qcom,{service}' is not one of" in s})
        if sum(matches.values()) != 1:
            raise SystemExit(f"FAIL expected one APR diagnostic: {prefix}{service}")
        expected.update(matches)
removed, added = before - after, after - before
if sum(expected.values()) != 9 or removed != expected or added:
    raise SystemExit(f"FAIL APR voice schema delta: removed={removed} added={added}")
print(f"TINYHOME_01316_APR_VOICE_PASS before={sum(before.values())} after={sum(after.values())} removed=9 added=0 (unchanged DTB, ADSP disabled)")
PYAPRGATE
# 0.13.17: distinguish disabled legacy PMIC auxiliaries from newer IP.
# Local review bindings describe only the inherited candidate nodes; not
# upstream submissions, electrical approval, or changes to the DTB.
aux_sha="$(sha256sum "$dtb")"
python3 - "$dtb" <<'PYAUX'
from pathlib import Path
import re
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)[0]
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL PMIC_AUX {what}: {actual!r} != {expected!r}")
    print("PASS PMIC_AUX " + what)
def strings(label, prop):
    return fdt("-t", "s", dtb, node(label), prop)
def nums(label, prop):
    return list(map(int, fdt("-t", "u", dtb, node(label), prop)))
for label in ("spmi_bus", "pmi8950_haptics", "atc_leds", "pmi8950_wled"):
    check(strings(label, "status"), ["disabled"], label + " disabled")
check(strings("pmi8950_haptics", "compatible"), ["qcom,pmi8950-haptics", "qcom,pmi8998-haptics"], "legacy haptics identity")
check(nums("pmi8950_haptics", "reg"), [0xc000], "haptics inherited register")
check(strings("pmi8950_haptics", "interrupt-names"), ["short", "play"], "haptics IRQ names")
check(nums("pmi8950_haptics", "interrupts"), [3,192,0,3,3,192,1,3], "haptics inherited IRQs")
check(nums("pmi8950_haptics", "qcom,play-mode"), [0], "haptics inherited mode")
check(strings("atc_leds", "compatible"), ["qcom,leds-atc"], "ATC identity")
check(nums("atc_leds", "reg"), [0x1243], "ATC inherited register")
check(strings("atc_leds", "label"), ["charging"], "ATC inherited label")
check(strings("pmi8950_wled", "compatible"), ["qcom,pmi8950-wled"], "WLED remains distinct")
check(nums("pmi8950_wled", "reg"), [0xd800,0xd900], "WLED inherited registers")
src = Path("drivers/input/misc/pmi8998-haptics.c").read_text()
for token in ('{ .compatible = "qcom,pmi8998-haptics" }',
              'of_property_read_u32(node, "reg", &haptics->base)',
              'platform_get_irq_byname(pdev, "play")',
              'platform_get_irq_byname(pdev, "short")',
              'of_property_read_u32(node, "qcom,play-mode", &val)',
              'val != HAP_PLAY_BUFFER && val != HAP_PLAY_DIRECT'):
    check(token in src, True, "haptics driver " + token)
header = Path("include/dt-bindings/input/qcom,spmi-haptics.h").read_text()
for name, value in (("DIRECT", "0"), ("BUFFER", "1")):
    check(bool(re.search(r"^#define\s+HAP_PLAY_"+name+r"\s+"+value+r"\s*$", header, re.M)), True, "haptics header " + name)
src = Path("drivers/leds/leds-atc.c").read_text()
for token in ('{ .compatible = "qcom,leds-atc", }',
              'of_get_address(pdev->dev.of_node, 0, NULL, NULL)',
              'of_property_read_string(pdev->dev.of_node, "label", &led->cdev.name)'):
    check(token in src, True, "ATC driver " + token)
root = Path("Documentation/devicetree/bindings")
schemas = {
    "input/qcom,pmi8950-haptics-review.yaml": """# SPDX-License-Identifier: GPL-2.0-only
%YAML 1.2
---
$id: http://devicetree.org/schemas/input/qcom,pmi8950-haptics-review.yaml#
$schema: http://devicetree.org/meta-schemas/core.yaml#

title: PMI8950 legacy haptics (TinyHome compile review only)

description: |
  Narrow local schema for the inherited disabled PMI8950 node and its
  PMI8998 driver fallback. Not a complete upstream binding or proof of wiring.

properties:
  compatible:
    items:
      - const: qcom,pmi8950-haptics
      - const: qcom,pmi8998-haptics
  reg:
    maxItems: 1
  interrupts:
    items:
      - description: Short circuit interrupt
      - description: Play interrupt
  interrupt-names:
    items:
      - const: short
      - const: play
  qcom,play-mode:
    description: Direct (0) or buffer (1), as accepted by the pinned driver.
    $ref: /schemas/types.yaml#/definitions/uint32
    enum: [0, 1]

required:
  - compatible
  - reg
  - interrupts
  - interrupt-names

additionalProperties: false
""",
    "leds/qcom,leds-atc-review.yaml": """# SPDX-License-Identifier: GPL-2.0-only
%YAML 1.2
---
$id: http://devicetree.org/schemas/leds/qcom,leds-atc-review.yaml#
$schema: http://devicetree.org/meta-schemas/core.yaml#

title: Qualcomm ATC charging LED (TinyHome compile review only)

description: |
  Local schema for the inherited disabled ATC LED, not the WLED backlight.

properties:
  compatible:
    const: qcom,leds-atc
  reg:
    maxItems: 1
  label: true

required:
  - compatible
  - reg

additionalProperties: false
""",
}
for path, schema in schemas.items():
    p = root / path
    if p.exists():
        raise SystemExit("FAIL unexpected existing local binding " + path)
    p.write_text(schema)
p = root / "mfd/qcom,spmi-pmic.yaml"
text = p.read_text()
for old, new in (
    ('    $ref: /schemas/input/qcom,spmi-haptics.yaml#\n', """    if:
      properties:
        compatible:
          contains:
            const: qcom,pmi8950-haptics
      required:
        - compatible
    then:
      $ref: /schemas/input/qcom,pmi8950-haptics-review.yaml#
    else:
      $ref: /schemas/input/qcom,spmi-haptics.yaml#
"""),
    ('    $ref: /schemas/leds/backlight/qcom-wled.yaml#\n    unevaluatedProperties: false\n', """    if:
      properties:
        compatible:
          contains:
            const: qcom,leds-atc
      required:
        - compatible
    then:
      $ref: /schemas/leds/qcom,leds-atc-review.yaml#
    else:
      $ref: /schemas/leds/backlight/qcom-wled.yaml#
      unevaluatedProperties: false
"""),
):
    if text.count(old) != 1:
        raise SystemExit("FAIL PMIC binding source changed")
    text = text.replace(old, new)
p.write_text(text)
PYAUX
git diff --check
printf '%s\n' Documentation/devicetree/bindings/input/qcom,pmi8950-haptics-review.yaml Documentation/devicetree/bindings/leds/qcom,leds-atc-review.yaml >> "$work/schema-files"
dt-mk-schema -j @"$work/schema-files" > "$work/pmic-aux-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/pmic-aux-schema.json"
aux_rc=0
dt-validate -s "$work/pmic-aux-schema.json" "$dtb" > "$work/pmic-aux-validation.log" 2>&1 || aux_rc=$?
cat "$work/pmic-aux-validation.log"
test "$aux_rc" -eq 0
test "$aux_sha" = "$(sha256sum "$dtb")"
python3 - "$work/apr-voice-validation.log" "$work/pmic-aux-validation.log" <<'PYAUXGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
haptics = Counter({s: n for s,n in before.items() if s.startswith((
    "pmic@3 (qcom,pmi8950): haptics@c000:",
    "haptics@c000 (qcom,pmi8950-haptics): qcom,play-mode:"))})
atc = Counter({s: n for s,n in before.items()
    if s.startswith("pmic@2 (qcom,pmi8950): leds@1243:")})
removed, added = before - after, after - before
if sum(haptics.values()) != 8 or sum(atc.values()) != 2 or removed != haptics + atc or added:
    raise SystemExit(f"FAIL PMIC auxiliary schema delta: removed={removed} added={added}")
print(f"TINYHOME_01317_PMIC_AUX_PASS before={sum(before.values())} after={sum(after.values())} removed=10 added=0 (unchanged DTB, disabled)")
PYAUXGATE
# 0.13.18: resolve the duplicate schema identity reported by dt-mk-schema.
# Preserve legacy electrical prerequisites for every enabled node. Only the
# exact inherited disabled PMI8950 candidate may omit the unverified rate.
pmic_id_sha="$(sha256sum "$dtb")"
python3 - "$work/schema-files" <<'PYPMICID'
from pathlib import Path
import sys
root = Path("Documentation/devicetree/bindings")
legacy = root / "input/qcom,pmi8998-haptics.yaml"
modern = root / "input/qcom,spmi-haptics.yaml"
review = root / "input/qcom,pmi8950-haptics-review.yaml"
parent = root / "mfd/qcom,spmi-pmic.yaml"
old_id = "$id: http://devicetree.org/schemas/input/qcom,spmi-haptics.yaml#"
new_id = "$id: http://devicetree.org/schemas/input/qcom,pmi8998-haptics.yaml#"
def replace(text, old, new):
    if text.count(old) != 1:
        raise SystemExit("FAIL legacy haptics schema source changed: " + old)
    return text.replace(old, new)
if modern.read_text().count(old_id) != 1:
    raise SystemExit("FAIL modern schema ID changed")
src = Path("drivers/input/misc/pmi8998-haptics.c").read_text()
if "val != HAP_PLAY_BUFFER && val != HAP_PLAY_DIRECT" not in src or "haptics->play_mode = HAP_PLAY_BUFFER;" not in src:
    raise SystemExit("FAIL legacy mode source changed")
text = replace(legacy.read_text(), old_id, new_id)
text = replace(text, """        2 - HAP_PLAY_AUDIO
        3 - HAP_PLAY_PWM
    $ref: /schemas/types.yaml#/definitions/uint32
    enum: [ 0, 1, 2, 3 ]
    default: 2
""", """    $ref: /schemas/types.yaml#/definitions/uint32
    enum: [ 0, 1 ]
    default: 1
""")
text = replace(text, """  - interrupts
  - qcom,wave-play-rate-us

additionalProperties: false
""", """  - interrupts
  - interrupt-names

# The inherited PMI8950 node is a disabled review candidate. Keep the
# required wave rate for all other cases, including activation attempts.
allOf:
  - if:
      properties:
        compatible:
          items:
            - const: qcom,pmi8950-haptics
            - const: qcom,pmi8998-haptics
        status:
          const: disabled
      required:
        - compatible
        - status
    else:
      required:
        - qcom,wave-play-rate-us

additionalProperties: false
""")
legacy.write_text(text)
text = parent.read_text()
text = replace(text, """            const: qcom,pmi8950-haptics
      required:
        - compatible
    then:
      $ref: /schemas/input/qcom,pmi8950-haptics-review.yaml#
""", """            const: qcom,pmi8998-haptics
      required:
        - compatible
    then:
      $ref: /schemas/input/qcom,pmi8998-haptics.yaml#
""")
parent.write_text(text)
# Drop only our now-redundant local haptics schema, retaining the ATC schema.
if not review.exists():
    raise SystemExit("FAIL local review missing")
review.unlink()
paths = Path(sys.argv[1])
lines = paths.read_text().splitlines()
if lines.count(str(review)) != 1:
    raise SystemExit("FAIL local schema list changed")
paths.write_text("\n".join(line for line in lines if line != str(review)) + "\n")
print("PASS corrected legacy schema ID; modern schema and ATC retained")
PYPMICID
git diff --check
dt-mk-schema -j @"$work/schema-files" > "$work/pmic-id-schema.json" 2> "$work/pmic-id-schema.log"
cat "$work/pmic-id-schema.log"
python3 - "$work/pmic-id-schema.json" "$work/pmic-id-schema.log" <<'PYPMICIDS'
import json
from pathlib import Path
import sys
schemas = json.load(open(sys.argv[1]))
for suffix in ("qcom,pmi8998-haptics.yaml", "qcom,spmi-haptics.yaml"):
    ident = "http://devicetree.org/schemas/input/" + suffix
    if sum(k.rstrip("#") == ident for k in schemas) != 1:
        raise SystemExit("FAIL missing or ambiguous haptics schema " + ident)
if any("ignoring duplicate" in l and "haptics.yaml" in l for l in Path(sys.argv[2]).read_text().splitlines()):
    raise SystemExit("FAIL duplicate haptics schema ID remains")
print("PASS both haptics schema IDs loaded without collision")
PYPMICIDS
pmic_id_rc=0
dt-validate -s "$work/pmic-id-schema.json" "$dtb" > "$work/pmic-id-validation.log" 2>&1 || pmic_id_rc=$?
cat "$work/pmic-id-validation.log"
test "$pmic_id_rc" -eq 0
test "$pmic_id_sha" = "$(sha256sum "$dtb")"
python3 - "$work/pmic-aux-validation.log" "$work/pmic-id-validation.log" <<'PYPMICIDGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
if before != after or sum(after.values()) != 8:
    raise SystemExit(f"FAIL haptics ID delta: removed={before-after} added={after-before}")
print("TINYHOME_01318_PMIC_ID_PASS (two distinct schema IDs, unchanged 8 diagnostics and DTB)")
PYPMICIDGATE
# Correct the inherited analog codec register tuple: its PMIC parent has
# #size-cells=0, so 0x200 was decoded as a second address, not a length.
# No change to the clock properties, supplies, IRQs, status or compatible.
cp "$dtb" "$work/pre-analog-reg.dtb"
python3 - "$dtb" <<'PYANALOG'
from pathlib import Path
import subprocess
import sys
dtb = sys.argv[1]
def fdt(path, prop, kind="s"):
    return subprocess.check_output(["fdtget", "-t", kind, dtb, path, prop], text=True).split()
node = fdt("/__symbols__", "wcd_codec")[0]
parent = node.rsplit("/", 1)[0]
for actual, expected, what in (
    (fdt(parent, "#address-cells", "u"), ["1"], "parent address cells"),
    (fdt(parent, "#size-cells", "u"), ["0"], "parent size cells"),
    (fdt(node, "status"), ["disabled"], "codec disabled"),
    (fdt(fdt("/__symbols__", "spmi_bus")[0], "status"), ["disabled"], "SPMI disabled"),
    (fdt(node, "compatible"), ["qcom,pm8916-wcd-analog-codec"], "codec compatible"),
    (fdt(node, "reg", "u"), ["61440", "512"], "inherited malformed register"),
):
    if actual != expected:
        raise SystemExit("FAIL ANALOG " + what)
    print("PASS ANALOG " + what)
binding = Path("Documentation/devicetree/bindings/sound/qcom,pm8916-wcd-analog-codec.yaml").read_text()
src = Path("sound/soc/codecs/msm8916-wcd-analog.c").read_text()
if "  reg:\n    maxItems: 1\n" not in binding or "reg = <0xf000>;" not in binding:
    raise SystemExit("FAIL analog binding changed")
if "(0xf000)" not in src or "dev_get_regmap(component->dev->parent, NULL)" not in src:
    raise SystemExit("FAIL analog register source changed")
p = Path("arch/arm64/boot/dts/qcom/pm8953.dtsi")
text = p.read_text()
start = text.index("wcd_codec: audio-codec@f000 {")
end = text.index("\n\t\t};", start)
node = text[start:end]
old, new = "reg = <0xf000 0x200>;", "reg = <0xf000>;"
if node.count(old) != 1:
    raise SystemExit("FAIL analog DTS source changed")
p.write_text(text[:start] + node.replace(old, new) + text[end:])
PYANALOG
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
analog_node="$(fdtget -t s "$dtb" /__symbols__ wcd_codec)"
test "$(fdtget -t u "$dtb" "$analog_node" reg)" = "61440"
test "$(fdtget -t s "$dtb" "$analog_node" status)" = disabled
dtc -q -I dtb -O dts "$work/pre-analog-reg.dtb" > "$work/pre-analog-reg.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-analog-reg.dts"
python3 - "$work/pre-analog-reg.dts" "$work/post-analog-reg.dts" <<'PYANALOGDIFF'
from pathlib import Path
import sys
before, after = [Path(p).read_text().splitlines() for p in sys.argv[1:]]
if len(before) != len(after):
    raise SystemExit("FAIL analog DTB line count changed")
changes = [(x.strip(), y.strip()) for x,y in zip(before, after) if x != y]
if changes != [("reg = <0xf000 0x200>;", "reg = <0xf000>;")]:
    raise SystemExit(f"FAIL unexpected analog DTB delta {changes[:10]}")
print("PASS analog register correction only; all other DTB properties preserved")
PYANALOGDIFF
analog_rc=0
dt-validate -s "$work/pmic-id-schema.json" "$dtb" > "$work/analog-reg-validation.log" 2>&1 || analog_rc=$?
cat "$work/analog-reg-validation.log"
test "$analog_rc" -eq 0
python3 - "$work/pmic-id-validation.log" "$work/analog-reg-validation.log" <<'PYANALOGGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s,n in before.items() if s.startswith((
    "pmic@1 (qcom,pm8953): audio-codec@f000:reg:",
    "audio-codec@f000 (qcom,pm8916-wcd-analog-codec): reg:"))})
if sum(expected.values()) != 2 or before - after != expected or after - before:
    raise SystemExit(f"FAIL analog register delta: removed={before-after} added={after-before}")
print(f"TINYHOME_01318_ANALOG_REG_PASS before={sum(before.values())} after={sum(after.values())} removed=2 added=0 (one address, codec disabled)")
PYANALOGGATE
# 0.13.19: review the disabled modem and IPA2 Lite path.
# The pinned MSM8953 remoteproc driver attaches CX and MX only; its MSS
# active regulator is separate. Never guess a third domain or a supply.
modem_sha="$(sha256sum "$dtb")"
python3 - "$dtb" <<'PYMODEM'
from pathlib import Path
import re
import subprocess
import sys
dtb = sys.argv[1]
def fdt(path, prop, kind="s"):
    return subprocess.check_output(["fdtget", "-t", kind, dtb, path, prop], text=True).split()
def node(label):
    return fdt("/__symbols__", label)[0]
def nums(path, prop):
    return list(map(int, fdt(path, prop, "u")))
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL MODEM_REVIEW {what}: {actual!r} != {expected!r}")
    print("PASS MODEM_REVIEW " + what)
modem, ipa, rpmpd = map(node, ("mpss", "ipa", "rpmpd"))
for p in (modem, ipa):
    check(fdt(p, "status"), ["disabled"], p + " disabled")
check(fdt(modem, "compatible"), ["qcom,msm8953-mss-pil"], "modem identity")
check(fdt(ipa, "compatible"), ["qcom,ipa-lite-v2.6"], "IPA identity")
check(nums(rpmpd, "#power-domain-cells"), [1], "RPM domain cells")
check(fdt(modem, "power-domain-names"), ["cx", "mx"], "modem domain names")
ph = nums(rpmpd, "phandle")
check(len(ph), 1, "RPM domain phandle")
check(nums(modem, "power-domains"), ph + [0] + ph + [3], "inherited modem domains")
check(nums(ipa, "modem-remoteproc"), nums(modem, "phandle"), "IPA modem link")
check(fdt(ipa, "interrupt-names"), ["ipa", "dma"], "IPA IRQ names")
check(fdt(ipa, "interconnect-names"), ["ipa-mem", "ipa-imem", "cpu-cfg"], "IPA interconnect names")
check(nums(ipa, "reg"), [0x7900000, 0x47000], "inherited IPA registers")
check("mss-supply" in subprocess.check_output(["fdtget", "-p", dtb, modem], text=True).split(),
      False, "no guessed MSS supply")
src = Path("drivers/remoteproc/qcom_q6v5_mss.c").read_text()
desc = src.split("static const struct rproc_hexagon_res msm8953_mss = {",1)[1].split("\n};",1)[0]
domains = desc.split(".proxy_pd_names = (char*[]) {",1)[1].split("}",1)[0]
check(re.findall(r'"([^"]+)"', domains), ["cx", "mx"], "pinned driver domain names")
active = desc.split(".active_supply =",1)[1].split(".proxy_clk_names",1)[0]
check(re.findall(r'\.supply = "([^"]+)"', active), ["mss"], "pinned driver active supply")
check("desc->active_supply" in src and "devm_regulator_get(dev, reg_res[i].supply)" in src,
      True, "driver consumes supply separately")
src = Path("drivers/net/ipa2-lite/ipa.c").read_text()
for token in ('"qcom,ipa-lite-v2.6"', 'of_parse_phandle(ipa->dev->of_node, "modem-remoteproc", 0)',
              'rproc_get_by_phandle(np->phandle)', 'devm_platform_ioremap_resource(pdev, 0)',
              'devm_clk_get_enabled(dev, NULL)', 'of_irq_get_byname(dev->of_node, "dma")'):
    check(token in src, True, "IPA driver " + token)
root = Path("Documentation/devicetree/bindings")
p = root / "remoteproc/qcom,msm8916-mss-pil.yaml"
text = p.read_text()
def replace(old, new):
    global text
    if text.count(old) != 1:
        raise SystemExit("FAIL modem binding source changed")
    text = text.replace(old, new)
# Only MSM8953's domain cardinality changes; don't alter other SoCs.
replace("""          minItems: 3
        power-domain-names:
          minItems: 3
""", """          minItems: 2
          maxItems: 2
        power-domain-names:
          minItems: 2
          maxItems: 2
""")
replace("""      - description: MSS proxy power domain (control handed over after startup)
                     (only valid for qcom,msm8953-mss-pil)
""", "")
replace("""      - const: mss # only valid for qcom,msm8953-mss-pil
""", "")
# The driver uses mss-supply separately, but the disabled review node
# deliberately has no board-specific regulator. Require it for active MSS.
replace("""    else:
      properties:
        mss-supply: false

  # Fallbacks""", """    else:
      if:
        properties:
          compatible:
            const: qcom,msm8953-mss-pil
      then:
        if:
          properties:
            status:
              const: disabled
          required:
            - status
        else:
          required:
            - mss-supply
      else:
        properties:
          mss-supply: false

  # Fallbacks""")
p.write_text(text)
# Narrow local binding for the inherited disabled IPA2 Lite node only.
# No driver enablement, firmware, physical connectivity or routing claims.
p = root / "net/qcom,ipa-lite-v2.6-review.yaml"
if p.exists():
    raise SystemExit("FAIL unexpected existing IPA review schema")
p.write_text("""# SPDX-License-Identifier: GPL-2.0-only
%YAML 1.2
---
$id: http://devicetree.org/schemas/net/qcom,ipa-lite-v2.6-review.yaml#
$schema: http://devicetree.org/meta-schemas/core.yaml#

title: Qualcomm IPA2 Lite v2.6 (TinyHome compile review only)

description: |
  Narrow local schema for the inherited disabled modem-related IPA node.
  The pinned driver parses modem-remoteproc as a phandle. Other resource
  shapes describe the inherited SoC source, not a verified tablet layout.

properties:
  compatible:
    const: qcom,ipa-lite-v2.6
  status:
    const: disabled
  reg:
    maxItems: 1
  clocks:
    maxItems: 1
  interrupts:
    items:
      - description: IPA interrupt
      - description: DMA interrupt
  interrupt-names:
    items:
      - const: ipa
      - const: dma
  interconnects:
    maxItems: 3
  interconnect-names:
    items:
      - const: ipa-mem
      - const: ipa-imem
      - const: cpu-cfg
  iommus:
    maxItems: 1
  modem-remoteproc:
    description: Phandle to the modem remote processor
    $ref: /schemas/types.yaml#/definitions/phandle

required:
  - compatible
  - status
  - reg
  - clocks
  - interrupts
  - interrupt-names
  - interconnects
  - interconnect-names
  - iommus
  - modem-remoteproc

additionalProperties: false
""")
PYMODEM
git diff --check
printf '%s\n' Documentation/devicetree/bindings/net/qcom,ipa-lite-v2.6-review.yaml >> "$work/schema-files"
dt-mk-schema -j @"$work/schema-files" > "$work/modem-review-schema.json"
python3 -c 'import json,sys; assert json.load(open(sys.argv[1]))' "$work/modem-review-schema.json"
modem_rc=0
dt-validate -s "$work/modem-review-schema.json" "$dtb" > "$work/modem-review-validation.log" 2>&1 || modem_rc=$?
cat "$work/modem-review-validation.log"
test "$modem_rc" -eq 0
test "$modem_sha" = "$(sha256sum "$dtb")"
python3 - "$work/analog-reg-validation.log" "$work/modem-review-validation.log" <<'PYMODEMGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s,n in before.items() if s.startswith((
    "remoteproc@4080000 (qcom,msm8953-mss-pil): power-domain-names:",
    "remoteproc@4080000 (qcom,msm8953-mss-pil): power-domains:",
    "ipa@7900000 (qcom,ipa-lite-v2.6): modem-remoteproc:"))})
if sum(expected.values()) != 3 or before - after != expected or after - before:
    raise SystemExit(f"FAIL modem schema delta: removed={before-after} added={after-before}")
print(f"TINYHOME_01319_MODEM_REVIEW_PASS before={sum(before.values())} after={sum(after.values())} removed=3 added=0 (modem and IPA disabled; no MSS supply guessed)")
PYMODEMGATE
# 0.13.20: the analog codec uses the parent PMIC regmap, not named
# resources or clocks. The digital codec retains its named clock links.
# The previous source rebuild failed the exact DTB difference gate.
# Test the same narrow proposal on the disposable compiled DTB instead,
# preserving phandle numbering and all other properties. Do not claim a
# source-built analog fix or publish/boot this DTB.
cp "$dtb" "$work/pre-analog-props.dtb"
python3 - "$dtb" "$work/analog-proposed.dtsi" <<'PYANALOGPROPS'
from pathlib import Path
import re
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)[0]
for label in ("wcd_codec", "spmi_bus"):
    if fdt("-t", "s", dtb, node(label), "status") != ["disabled"]:
        raise SystemExit("FAIL analog candidate or PMIC enabled")
p = node("wcd_codec")
if fdt("-t", "s", dtb, p, "reg-names") != ["pmic-codec-core"] or fdt("-t", "s", dtb, p, "clock-names") != ["mclk"]:
    raise SystemExit("FAIL inherited analog resource names changed")
analog = Path("sound/soc/codecs/msm8916-wcd-analog.c").read_text()
digital = Path("sound/soc/codecs/msm8916-wcd-digital.c").read_text()
binding = Path("Documentation/devicetree/bindings/sound/qcom,pm8916-wcd-analog-codec.yaml").read_text()
if "dev_get_regmap(component->dev->parent, NULL)" not in analog or re.search(r"\b(?:\w*clk_\w+|\w*get_resource\w*)\s*\(", analog):
    raise SystemExit("FAIL analog resource consumer changed")
if not all(f'devm_clk_get(dev, "{name}")' in digital for name in ("mclk", "ahbix-clk")):
    raise SystemExit("FAIL digital clock consumers changed")
if any(re.search(r"^  "+name+r":", binding, re.M) for name in ("reg-names","clocks","clock-names")) or "additionalProperties: false" not in binding:
    raise SystemExit("FAIL analog binding changed")
p = Path("arch/arm64/boot/dts/qcom/pm8953.dtsi")
text = p.read_text()
start = text.index("wcd_codec: audio-codec@f000 {")
end = text.index("\n\t\t};", start)
block = text[start:end]
old = """\t\t\treg-names = "pmic-codec-core";
\t\t\tclocks = <&q6afecc LPASS_CLK_ID_INTERNAL_DIGITAL_CODEC_CORE
\t\t\t\t\t   LPASS_CLK_ATTRIBUTE_COUPLE_NO>;
\t\t\tclock-names = "mclk";
"""
if block.count(old) != 1:
    raise SystemExit("FAIL analog inherited property block changed")
# Keep the proposal separate from the pinned source until its resulting
# DTB has been independently compared with the narrow FDT-only proposal.
Path(sys.argv[2]).write_text(text[:start] + block.replace(old, "") + text[end:])
print("PASS analog-only proposal supported by pinned driver and binding")
PYANALOGPROPS
# Rebuild the source proposal with the original q6afecc phandle reserved
# in the disposable board source. Removing the earlier clock reference
# renumbered phandles, as observed in CI 50854500686. The pinned DTC
# get_node_phandle() skips already assigned values. No new board ID or wiring.
analog_source=arch/arm64/boot/dts/qcom/pm8953.dtsi
analog_board="arch/arm64/boot/dts/qcom/$target.dts"
clock_provider="$(fdtget -t s "$dtb" /__symbols__ q6afecc)"
clock_phandle="$(fdtget -t x "$dtb" "$clock_provider" phandle)"
[[ "$clock_phandle" =~ ^[0-9a-fA-F]+$ ]]
test "$clock_phandle" != 0
test "$clock_phandle" != ffffffff
cp "$analog_source" "$work/pre-analog-props.dtsi"
cp "$analog_board" "$work/pre-analog-board.dts"
cp "$work/analog-proposed.dtsi" "$analog_source"
printf '\n&q6afecc { phandle = <0x%s>; };\n' "$clock_phandle" >> "$analog_board"
git diff --check
rm "$dtb"
make -j"$(nproc)" DTC_FLAGS=-@ "qcom/$target.dtb"
cp "$dtb" "$work/source-analog-props.dtb"
cp "$work/pre-analog-props.dtsi" "$analog_source"
cp "$work/pre-analog-board.dts" "$analog_board"
cp "$work/pre-analog-props.dtb" "$dtb"
command -v fdtput
analog_path="$(fdtget -t s "$dtb" /__symbols__ wcd_codec)"
test "$(fdtget -t s "$dtb" "$analog_path" status)" = disabled
fdtput -d "$dtb" "$analog_path" reg-names clocks clock-names
test "$(fdtget -t s "$dtb" "$analog_path" status)" = disabled
dtc -q -I dtb -O dts "$work/pre-analog-props.dtb" > "$work/pre-analog-props.dts"
dtc -q -I dtb -O dts "$dtb" > "$work/post-analog-props.dts"
python3 - "$work/pre-analog-props.dts" "$work/post-analog-props.dts" <<'PYANALOGPROPSDIFF'
from pathlib import Path
import re
import sys
before, after = [Path(p).read_text().splitlines() for p in sys.argv[1:]]
starts = [i for i,line in enumerate(before) if line.strip() == "audio-codec@f000 {"]
if len(starts) != 1:
    raise SystemExit("FAIL analog node ambiguous")
start = starts[0]
indent = before[start][:-len(before[start].lstrip())]
end = before.index(indent + "};", start+1)
names = {"reg-names", "clocks", "clock-names"}
removed = [i for i in range(start+1,end) if before[i].strip().split(" =",1)[0] in names]
if len(removed) != 3 or {before[i].strip().split(" =",1)[0] for i in removed} != names:
    raise SystemExit("FAIL analog property count")
if [line for i,line in enumerate(before) if i not in removed] != after:
    import difflib
    delta = difflib.unified_diff([line for i,line in enumerate(before) if i not in removed], after, fromfile="expected", tofile="actual", lineterm="")
    print("\n".join(list(delta)[:120]))
    raise SystemExit("FAIL unintended DTB delta after analog cleanup")
print("PASS only three analog properties removed; digital clocks and all other DTB data preserved")
PYANALOGPROPSDIFF
# Require the source-built candidate to match the narrow FDT proposal.
# Build 25 demonstrated exact equivalence; any regression is now fatal.
# Canonical sorting ignores serialization order, but not any values,
# nodes, references, or reserve-map entries.
dtc -q -s -I dtb -O dts "$dtb" > "$work/controlled-analog-sorted.dts"
dtc -q -s -I dtb -O dts "$work/source-analog-props.dtb" > "$work/source-analog-props.dts"
python3 - "$work/controlled-analog-sorted.dts" "$work/source-analog-props.dts" <<'PYANALOGSOURCEDELTA'
from pathlib import Path
import difflib
import sys
a, b = [Path(p).read_text().splitlines() for p in sys.argv[1:]]
if a == b:
    print("ANALOG_SOURCE_REBUILD_MATCHES_FDT_PROPOSAL (not boot approval)")
else:
    delta = list(difflib.unified_diff(a,b,fromfile="controlled-FDT",tofile="source-rebuilt",lineterm=""))
    print(f"ANALOG_SOURCE_REBUILD_UNAPPROVED diff_lines={len(delta)}")
    print("\n".join(delta[:120]))
    raise SystemExit("FAIL required source/FDT equivalence")
PYANALOGSOURCEDELTA
cmp -s "$work/controlled-analog-sorted.dts" "$work/source-analog-props.dts"
cp "$work/source-analog-props.dtb" "$dtb"
echo "ANALOG_SOURCE_CANDIDATE_SELECTED (exact canonical match; compile review only)"
analog_props_rc=0
dt-validate -s "$work/modem-review-schema.json" "$dtb" > "$work/analog-props-validation.log" 2>&1 || analog_props_rc=$?
cat "$work/analog-props-validation.log"
test "$analog_props_rc" -eq 0
python3 - "$work/modem-review-validation.log" "$work/analog-props-validation.log" <<'PYANALOGPROPSGATE'
from collections import Counter
from pathlib import Path
import sys
def primary(path):
    lines = Path(path).read_text().splitlines()
    if any("Traceback (most recent call last)" in l for l in lines):
        raise SystemExit("FAIL validator traceback")
    return Counter(l.split(".dtb: ", 1)[1] for l in lines if ".dtb: " in l)
before, after = map(primary, sys.argv[1:])
expected = Counter({s: n for s,n in before.items() if s.startswith((
    "pmic@1 (qcom,pm8953): audio-codec@f000:",
    "audio-codec@f000 (qcom,pm8916-wcd-analog-codec):")) and all(x in s for x in ("'clock-names'","'clocks'","'reg-names'"))})
if sum(expected.values()) != 2 or before - after != expected or after - before or sum(after.values()) != 1:
    raise SystemExit(f"FAIL analog properties delta: removed={before-after} added={after-before}")
if not all(s.startswith("pmic@2 (qcom,pmi8950):") and "fuel-gauge@4000" in s and "smbchager@1000" in s for s in after):
    raise SystemExit("FAIL unresolved power diagnostic changed")
print("TINYHOME_01320_ANALOG_PROPS_PASS before=3 after=1 removed=2 added=0 (controlled proposal; see source-equivalence marker; power diagnostic unresolved)")
PYANALOGPROPSGATE
# Thermal review: verify inherited SoC/PMIC sensor graph and kernel software
# cooling/shutdown paths. No new trip values or hardware enablement.
thermal_sha="$(sha256sum "$dtb")"
python3 - "$dtb" <<'PYTHERMALAUDIT'
from pathlib import Path
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)[0]
def strings(p, prop):
    return fdt("-t", "s", dtb, p, prop)
def nums(p, prop):
    return list(map(int, fdt("-t", "u", dtb, p, prop)))
def ph(label):
    return nums(node(label), "phandle")
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL THERMAL_AUDIT {what}: {actual!r} != {expected!r}")
    print("PASS THERMAL_AUDIT " + what)
tsens = node("tsens0")
check(strings(tsens, "compatible"), ["qcom,msm8953-tsens","qcom,tsens-v2"], "TSENS identity")
check(nums(tsens, "reg"), [0x4a9000,0x1000,0x4a8000,0x1000], "TSENS inherited registers")
check(nums(tsens, "#qcom,sensors"), [16], "TSENS sensor count")
check(nums(tsens, "#thermal-sensor-cells"), [1], "TSENS sensor selector")
check(strings(tsens, "interrupt-names"), ["uplow","critical"], "TSENS interrupt names")
check(nums(tsens, "interrupts"), [0,184,4,0,314,4], "TSENS inherited IRQs")
for cpu, sensor in enumerate((9,10,11,12,4,5,6,7)):
    label = "cpu" + str(cpu)
    zone = "/thermal-zones/" + label + "-thermal"
    check(nums(zone, "thermal-sensors"), ph("tsens0") + [sensor], label + " sensor")
    check(nums(zone, "polling-delay-passive"), [250], label + " inherited polling")
    for suffix in ("_alert","_crit"):
        check(nums(node(label+suffix), "hysteresis"), [2000], label+suffix+" inherited hysteresis")
    check(nums(node(label), "#cooling-cells"), [2], label + " cooling cells")
pmic = node("pm8953_temp")
check(strings(node("spmi_bus"), "status"), ["disabled"], "PMIC parent stays disabled")
check(strings(pmic,"compatible"), ["qcom,spmi-temp-alarm"], "PMIC alarm identity")
check(nums(pmic,"reg"), [0x2400], "PMIC alarm register")
check(nums(pmic,"interrupts"), [0,0x24,0,1], "PMIC inherited IRQ")
check(strings(pmic,"io-channel-names"), ["thermal"], "PMIC thermal channel name")
# Read the actual legacy VADC constant, not the unrelated ADC5 channel.
import re
header = Path("include/dt-bindings/iio/qcom,spmi-vadc.h").read_text()
match = re.search(r"^#define\s+VADC_DIE_TEMP\s+(0x[0-9a-fA-F]+)\s*$", header, re.M)
check(match is not None, True, "legacy VADC die-temperature constant exists")
die_channel = int(match.group(1),16)
check(die_channel, 8, "pinned legacy VADC die-temperature channel")
vadc = node("pm8953_vadc")
check(nums(vadc,"#io-channel-cells"), [1], "legacy VADC selector cells")
check(nums(vadc+"/channel@"+format(die_channel,"x"),"reg"), [die_channel], "legacy VADC die-temperature child")
check(nums(pmic,"io-channels"), ph("pm8953_vadc")+[die_channel], "PMIC die ADC link")
check("VADC_CHAN_TEMP(DIE_TEMP, 0, SCALE_PMIC_THERM)" in Path("drivers/iio/adc/qcom-spmi-vadc.c").read_text(), True, "legacy VADC uses PMIC temperature scale")
check(nums(pmic,"#thermal-sensor-cells"), [0], "PMIC sensor cells")
zone="/thermal-zones/pm8953-thermal"
check(nums(zone,"thermal-sensors"), ph("pm8953_temp"), "PMIC zone sensor")
for index, kind, value in ((0,"passive",105000),(1,"hot",125000),(2,"critical",145000)):
    trip=zone+"/trips/trip"+str(index)
    check(strings(trip,"type"), [kind], "PMIC inherited trip type "+kind)
    check(nums(trip,"temperature"), [value], "PMIC inherited trip value "+kind)
    check(nums(trip,"hysteresis"), [0], "PMIC inherited hysteresis "+kind)
for path, tokens in (
    ("drivers/thermal/qcom/tsens.c", ('tsens_register_irq(priv, "uplow"', 'tsens_register_irq(priv, "critical"', '.set_trips = tsens_set_trips')),
    ("drivers/thermal/qcom/qcom-spmi-temp-alarm.c", ('devm_iio_channel_get(&pdev->dev, "thermal")','qcom,spmi-temp-alarm')),
    ("drivers/thermal/thermal_core.c", ('__hw_protection_trigger(', 'thermal_zone_device_critical_shutdown')),
    ("drivers/thermal/thermal_of.c", ('of_ops.critical = thermal_zone_device_critical_shutdown;',)),
    ("drivers/thermal/cpufreq_cooling.c", ('cooling_ops->set_cur_state = cpufreq_set_cur_state;',)),
    ("drivers/thermal/gov_step_wise.c", ('THERMAL_GOVERNOR_DECLARE(thermal_gov_step_wise)',)),
):
    src = Path(path).read_text()
    for token in tokens:
        check(token in src, True, path + " " + token)
print("TINYHOME_01320_THERMAL_AUDIT_PASS (static inherited policy; no measured temperatures or shutdown verified)")
PYTHERMALAUDIT
test "$thermal_sha" = "$(sha256sum "$dtb")"
# Battery safety review: preserve disabled charger and fuel gauge.
# Pinned drivers use IRQ names and the charger requires battery information;
# this records unresolved prerequisites, not approval of electrical wiring.
python3 - "$dtb" <<'PYPOWER'
from pathlib import Path
import re
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)[0]
def strings(path, prop):
    return fdt("-t", "s", dtb, path, prop)
def nums(path, prop):
    return list(map(int, fdt("-t", "u", dtb, path, prop)))
def props(path):
    return set(fdt("-p", dtb, path))
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL POWER_REVIEW {what}: {actual!r} != {expected!r}")
    print("PASS POWER_REVIEW " + what)
for label in ("spmi_bus", "pmi8950_smbcharger", "pmi8950_fg"):
    check(strings(node(label), "status"), ["disabled"], label + " disabled")
charger = node("pmi8950_smbcharger")
gauge = node("pmi8950_fg")
check(strings(charger, "compatible"), ["qcom,pmi8950-smbchg"], "charger identity")
check(strings(gauge, "compatible"), ["qcom,pmi8996-fg"], "fuel gauge identity")
check(nums(charger, "reg"), [0x1000], "charger inherited register")
check(nums(gauge, "reg"), [0x4000], "fuel gauge inherited register")
src = Path("drivers/power/supply/qcom-smbchg.c").read_text()
irq_table = src.split("const struct smbchg_irq smbchg_irqs[] = {", 1)[1].split("\n};", 1)[0]
driver_names = set(re.findall(r'\{ "([^"]+)",', irq_table))
names = strings(charger, "interrupt-names")
check(len(names), 31, "charger IRQ name count")
check(len(nums(charger, "interrupts")), 4 * len(names), "charger IRQ tuple count")
check(len(set(names)), len(names), "unique charger IRQ names")
check(set(names), driver_names, "charger driver IRQ name set")
check(strings(gauge, "interrupt-names"), ["soc-delta", "mem-avail"], "fuel gauge IRQ names")
check(len(nums(gauge, "interrupts")), 8, "fuel gauge IRQ tuple count")
check("monitored-battery" in props(charger), False, "no guessed battery profile")
check("power-supplies" in props(gauge), False, "no guessed charger reference")
check("monitored-battery" in props(gauge), False, "no guessed gauge battery profile")
check('devm_power_supply_get_by_reference(chip->dev, "power-supplies")' in Path("drivers/power/supply/pmi8994_fg.c").read_text(), True, "gauge driver looks up charger reference")
for token in ("power_supply_get_battery_info", "voltage_max_design_uv", "constant_charge_current_max_ua"):
    check(token in src, True, "charger source prerequisite " + token)
print("TINYHOME_01314_POWER_REVIEW_PASS (static only; BATTERY_PROFILE_AND_WIRING_UNRESOLVED)")
PYPOWER
# 0.13.11: check final compiled WCNSS topology against the pinned SoC
# source. Keep remoteproc disabled and leave IRIS identity/firmware unknown.
python3 - "$dtb" <<'PYWLAN'
import subprocess
import sys

dtb = sys.argv[1]
def read(path, prop, kind):
    return subprocess.check_output(
        ["fdtget", "-t", kind, dtb, path, prop], text=True).split()
def node(label):
    return read("/__symbols__", label, "s")[0]
def nums(path, prop):
    return [int(value) for value in read(path, prop, "u")]
def ph(label):
    return nums(node(label), "phandle")
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL WLAN {what}: {actual!r} != {expected!r}")
    print("PASS WLAN " + what)

wcnss = node("wcnss")
edge = wcnss + "/smd-edge"
ctrl = node("wcnss_ctrl")
wifi = node("wcnss_wifi")
check(read(wcnss, "status", "s"), ["disabled"], "remoteproc disabled")
check(read(wcnss, "compatible", "s"),
      ["qcom,pronto-v3-pil", "qcom,pronto"], "remoteproc compatible")
check(nums(wcnss, "memory-region"), ph("wcnss_fw_mem"), "firmware reservation")
check(read(wcnss, "interrupt-names", "s"),
      ["wdog", "fatal", "ready", "handover", "stop-ack"], "remoteproc IRQ names")
check(nums(wcnss, "interrupts-extended"),
      ph("intc") + [0, 149, 1] +
      [cell for i in range(4) for cell in ph("smp2p_wcnss_in") + [i, 1]],
      "remoteproc IRQ providers")
check(nums(wcnss, "power-domains"), ph("rpmpd") + [0] + ph("rpmpd") + [3],
      "CX/MX power domains")
check(read(wcnss, "power-domain-names", "s"), ["cx", "mx"], "power domain names")
check(nums(wcnss, "qcom,smem-states"), ph("smp2p_wcnss_out") + [0], "stop state")
check(read(wcnss, "qcom,smem-state-names", "s"), ["stop"], "stop state name")
check(nums(edge, "mboxes"), ph("apcs") + [17], "APCS mailbox")
check(nums(edge, "qcom,smd-edge"), [6], "SMD edge")
check(nums(edge, "qcom,remote-pid"), [4], "SMD remote PID")
check(ctrl, edge + "/wcnss", "control hierarchy")
check(read(ctrl, "qcom,smd-channels", "s"), ["WCNSS_CTRL"], "control channel")
check(nums(ctrl, "qcom,mmio"), ph("wcnss"), "control MMIO")
check(wifi, ctrl + "/wifi", "WLAN hierarchy")
check(nums(wifi, "interrupts"), [0, 145, 4, 0, 146, 4], "WLAN IRQs")
check(read(wifi, "interrupt-names", "s"), ["tx", "rx"], "WLAN IRQ names")
check(nums(wifi, "qcom,smem-states"), ph("apps_smsm") + [10] + ph("apps_smsm") + [9],
      "WLAN shared states")
check(read(wifi, "qcom,smem-state-names", "s"),
      ["tx-enable", "tx-rings-empty"], "WLAN shared state names")
print("TINYHOME_01311_WLAN_DTB_PASS (disabled, no firmware selection)")
PYWLAN
python3 "$root/integration/verify-review-dtb.py" "$dtb"
# 0.13.12: verify final DTB USB/SDHC clocks, reset, IRQs, power and OPP
# links against pinned msm8953.dtsi and its clock/interconnect headers.
# No controller is enabled; no connector wiring or card polarity invented.
python3 - "$dtb" <<'PYIO'
import subprocess
import sys
dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).split()
def strings(path, prop):
    return fdt("-t", "s", dtb, path, prop)
def nums(path, prop):
    return list(map(int, fdt("-t", "u", dtb, path, prop)))
def node(label):
    return strings("/__symbols__", label)[0]
def ph(label):
    return nums(node(label), "phandle")
def props(path):
    return set(fdt("-p", dtb, path))
def check(actual, expected, what):
    if actual != expected:
        raise SystemExit(f"FAIL USB_STORAGE {what}: {actual!r} != {expected!r}")
    print("PASS USB_STORAGE " + what)
def refs(label, ids):
    return [cell for i in ids for cell in ph(label) + [i]]

usb, phy = node("usb3"), node("hsusb_phy")
for label in ("usb3", "hsusb_phy", "i2c_5", "sdhc_1", "sdhc_2",
              "tinyhome_review_regulators"):
    check(strings(node(label), "status"), ["disabled"], label + " disabled")
check(nums(usb, "clocks"), refs("gcc", [163, 158, 145, 160, 159]), "USB clocks")
check(strings(usb, "clock-names"), ["cfg_noc", "core", "iface", "sleep", "mock_utmi"], "USB clock names")
check(nums(usb, "assigned-clocks"), refs("gcc", [159, 158]), "USB assigned clocks")
check(nums(usb, "assigned-clock-rates"), [19200000, 80000000], "USB inherited rates")
check(nums(usb, "interrupts"), [0, 140, 4, 0, 134, 4, 0, 136, 4, 0, 220, 4], "USB IRQs")
check(strings(usb, "interrupt-names"), ["dwc_usb3", "pwr_event", "qusb2_phy", "ss_phy_irq"], "USB IRQ names")
check(nums(usb, "power-domains"), ph("gcc") + [5], "USB power domain")
check(nums(usb, "interconnects"),
      ph("pcnoc") + [3, 3] + ph("bimc") + [6, 3] +
      ph("bimc") + [0, 1] + ph("pcnoc") + [38, 1], "USB interconnects")
check(strings(usb, "interconnect-names"), ["usb-ddr", "apps-usb"], "USB interconnect names")
check(strings(usb, "maximum-speed"), ["high-speed"], "USB2 high-speed only")
check(nums(phy, "clocks"), refs("gcc", [163, 150]), "PHY clocks")
check(strings(phy, "clock-names"), ["cfg_ahb", "ref"], "PHY clock names")
check(nums(phy, "resets"), ph("gcc") + [2], "PHY reset reference only")
check(nums(phy, "qcom,tcsr-syscon"), ph("tcsr_phy_clk_scheme_sel"), "PHY syscon")
tc = node("i2c_5") + "/typec@22"
check(strings(tc, "status"), ["disabled"], "Type-C candidate disabled")
check(strings(tc, "compatible"), ["fairchild,fusb302"], "Type-C candidate identity")
check(nums(tc, "reg"), [0x22], "Type-C address")
check(props(tc) & {"interrupts", "interrupts-extended", "vbus-supply"}, set(), "no guessed Type-C wiring")
check("remote-endpoint" in props(node("usb_dwc3_hs")), False, "role endpoint unconnected")
check("dr_mode" in props(usb), False, "no forced USB role")

for idx, ahb, core, irqs, master, slave, opp, vmmc, vqmmc in (
    (1, 152, 153, [123, 138], 5, 34, "sdhc1_opp_table", "review_l8", "review_l5"),
    (2, 155, 156, [125, 221], 6, 35, "sdhc2_opp_table", "review_l11", "review_l12"),
):
    label = "sdhc_" + str(idx)
    p = node(label)
    check(nums(p, "clocks"), refs("gcc", [ahb, core]) + ph("rpmcc") + [0], label + " clocks")
    check(strings(p, "clock-names"), ["iface", "core", "xo"], label + " clock names")
    check(nums(p, "interrupts"), [0, irqs[0], 4, 0, irqs[1], 4], label + " IRQs")
    check(strings(p, "interrupt-names"), ["hc_irq", "pwr_irq"], label + " IRQ names")
    check(nums(p, "power-domains"), ph("rpmpd") + [0], label + " power domain")
    check(nums(p, "operating-points-v2"), ph(opp), label + " OPP link")
    check(nums(p, "interconnects"),
          ph("pcnoc") + [master, 3] + ph("bimc") + [6, 3] +
          ph("bimc") + [0, 1] + ph("pcnoc") + [slave, 1], label + " interconnects")
    check(strings(p, "interconnect-names"), ["sdhc-ddr", "cpu-sdhc"], label + " interconnect names")
    check(nums(p, "vmmc-supply") + nums(p, "vqmmc-supply"),
          ph(vmmc) + ph(vqmmc), label + " review supply references")
    check("cd-gpios" in props(p), False, label + " no guessed card polarity")
print("TINYHOME_01312_USB_STORAGE_DTB_PASS (disabled, no device I/O)")
PYIO
# 0.13.21: final integrity gate, after all subsystem reviews. All checks
# must apply to the same source-built review DTB, not a fallback or stale file.
cmp -s "$work/source-analog-props.dtb" "$dtb"
test "$thermal_sha" = "$(sha256sum "$dtb")"
for symbol in tinyhome_review_regulators hsusb_phy sdhc_1 sdhc_2 wcnss usb3 gpu mdss spmi_bus pmi8950_smbcharger pmi8950_fg pmi8950_wled i2c_2 i2c_3 i2c_5 mpss ipa wcd_codec; do
    node="$(fdtget -t s "$dtb" /__symbols__ "$symbol")"
    test "$(fdtget -t s "$dtb" "$node" status)" = disabled
    echo "PASS FINAL_REVIEW_NODE_DISABLED $symbol"
done
node="$(fdtget -t s "$dtb" /__symbols__ i2c_5)"
test "$(fdtget -t s "$dtb" "$node/typec@22" status)" = disabled
echo 'PASS FINAL_REVIEW_NODE_DISABLED Type-C candidate'
# Compile built-in candidates; no uploaded Image or DTB and no boot testing.
test "$missing" -eq 0
make -j"$(nproc)" Image
test -s arch/arm64/boot/Image
cmp -s "$work/source-analog-props.dtb" "$dtb"
test "$thermal_sha" = "$(sha256sum "$dtb")"
echo 'TINYHOME_01321_FINAL_REVIEW_PASS (source DTB unchanged; one unresolved power diagnostic; no boot or runtime approval)'
echo 'TINYHOME_013_COMPILE_PASS — NOT a bootable tablet release'
