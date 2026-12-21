#!/usr/bin/env python3
"""Check the compile-only board DTB. No device I/O and no boot approval."""
import subprocess
import sys

dtb = sys.argv[1]
def fdt(*args):
    return subprocess.check_output(["fdtget", *args], text=True).strip()
def node(label):
    return fdt("-t", "s", dtb, "/__symbols__", label)
def props(path):
    return set(fdt("-p", dtb, path).splitlines())
def cells(path, prop):
    return [int(x, 16) for x in fdt("-t", "x", dtb, path, prop).split()]
def require(test, message):
    if not test:
        raise SystemExit("FAIL " + message)
    print("PASS " + message)

def phandle(label):
    return cells(node(label), "phandle")

for label, lo, hi in (
    ("review_l5", 1800000, 1800000),
    ("review_l8", 2900000, 2900000),
    ("review_l11", 2950000, 2950000),
    ("review_l12", 1800000, 2950000),
):
    path = node(label)
    require(path.startswith(node("tinyhome_review_regulators") + "/"),
            label + " under disabled provider")
    require(cells(path, "regulator-min-microvolt") == [lo] and
            cells(path, "regulator-max-microvolt") == [hi], label + " constraints")

for controller, vmmc, vqmmc in (("sdhc_1", "review_l8", "review_l5"),
                               ("sdhc_2", "review_l11", "review_l12")):
    p = node(controller)
    require(cells(p, "vmmc-supply") == phandle(vmmc), controller + " vmmc")
    require(cells(p, "vqmmc-supply") == phandle(vqmmc), controller + " vqmmc")
    require("cd-gpios" not in props(p), controller + " no guessed CD polarity")

for label in ("sdc1_cmd_on", "sdc1_cmd_off"):
    p = props(node(label))
    require("bias-pull-up" in p and "bias-disable" not in p, label + " pull up")
for label in ("sdc2_cmd_on", "sdc2_data_on"):
    require(cells(node(label), "drive-strength") == [12], label + " drive strength")
for index, state in ((0, "on"), (1, "off")):
    expected = []
    for pin in ("clk", "cmd", "data", "cd"):
        expected.extend(phandle("sdc2_" + pin + "_" + state))
    require(cells(node("sdhc_2"), "pinctrl-" + str(index)) == expected,
            "sdhc_2 pinctrl-" + str(index))
    require(fdt("-t", "s", dtb, node("sdc2_cd_" + state), "pins") == "gpio133",
            "sdhc_2 card detect pin identity")

root = "/reserved-memory"
require(cells(root, "#address-cells") == [2] and
        cells(root, "#size-cells") == [2], "64-bit reserved memory cells")
ranges = []
for name in fdt("-l", dtb, root).splitlines():
    p = root + "/" + name
    if "reg" not in props(p):
        raise SystemExit("FAIL unreviewed dynamic reserved-memory node: " + p)
    values = cells(p, "reg")
    require(len(values) > 0 and len(values) % 4 == 0, name + " reg shape")
    for i in range(0, len(values), 4):
        a,b,c,d = values[i:i+4]
        start, size = (a << 32) | b, (c << 32) | d
        require(size > 0 and start + size <= (1 << 64), name + " range bounds")
        ranges.append((start, start + size, p))
ranges.sort()
for a,b in zip(ranges, ranges[1:]):
    require(a[1] <= b[0], a[2] + " does not overlap " + b[2])
for label,start,end in (("review_secure_prefix",0x83b00000,0x85b00000),
                        ("review_ramoops",0x8ee00000,0x8ee80000)):
    p = node(label)
    require((start,end,p) in ranges and "no-map" in props(p), label + " no-map range")
# Check continuous coverage of the documented legacy secure range.
cursor = 0x83b00000
for start,end,p in ranges:
    if start == cursor and "no-map" in props(p):
        cursor = end
        if cursor >= 0x86800000:
            break
require(cursor == 0x86800000, "legacy secure range covered without overlap")
# 0.13.1: server hardware review, pinned MSM8953 source 9e921a3c.
# These check the existing compiled graph; they do not enable hardware or
# establish that the board's firmware, wiring or thermal policy is safe.
def strings(path, prop):
    return fdt("-t", "s", dtb, path, prop).split()

def disabled(label):
    require(strings(node(label), "status") == ["disabled"], label + " remains disabled")

for label in ("wcnss", "usb3", "hsusb_phy", "sdhc_1", "sdhc_2"):
    disabled(label)

# WLAN: check the remote processor, reserved memory and SMD child mapping.
wlan = node("wcnss")
require(strings(wlan, "compatible") == ["qcom,pronto-v3-pil", "qcom,pronto"],
        "WLAN remoteproc compatible")
require(cells(wlan, "memory-region") == phandle("wcnss_fw_mem"),
        "WLAN firmware memory phandle")
mem = node("wcnss_fw_mem")
require((0x8e700000, 0x8ee00000, mem) in ranges and "no-map" in props(mem),
        "WLAN reserved memory inherited range")
ctrl = node("wcnss_ctrl")
wifi = node("wcnss_wifi")
require(ctrl.startswith(wlan + "/") and wifi.startswith(ctrl + "/"),
        "WLAN RPMSG hierarchy")
require(strings(ctrl, "qcom,smd-channels") == ["WCNSS_CTRL"] and
        cells(ctrl, "qcom,mmio") == phandle("wcnss") and
        strings(wifi, "compatible") == ["qcom,wcnss-wlan"],
        "WLAN control and driver mapping")
require("compatible" not in props(node("wcnss_iris")) and
        "firmware-name" not in props(wlan) and "firmware-name" not in props(ctrl),
        "WLAN board-specific radio and firmware not guessed")

# USB: preserve inherited controller-to-PHY link and role-switch intent.
usb = node("usb3")
require(strings(usb, "compatible") == ["qcom,msm8953-dwc3", "qcom,snps-dwc3"] and
        cells(usb, "phys") == phandle("hsusb_phy") and
        strings(usb, "phy-names") == ["usb2-phy"], "USB controller and PHY link")
require("usb-role-switch" in props(usb) and
        strings(usb, "role-switch-default-mode") == ["peripheral"] and
        "remote-endpoint" not in props(node("usb_dwc3_hs")),
        "USB role switch remains unconnected pending board evidence")

# Storage: ensure eMMC/SD aliases and controller widths match the pinned DTS.
for label, alias, width, permanent in (("sdhc_1", "mmc0", 8, True),
                                        ("sdhc_2", "mmc1", 4, False)):
    p = node(label)
    require(fdt("-t", "s", dtb, "/aliases", alias) == p, alias + " alias")
    require(cells(p, "bus-width") == [width] and
            ("non-removable" in props(p)) == permanent, label + " media topology")

# CPU thermal zones: preserve inherited trip types, values and cooling maps.
# Values here are regression assertions from pinned source, NOT new limits.
for cpu, sensor in enumerate((9, 10, 11, 12, 4, 5, 6, 7)):
    label = "cpu" + str(cpu)
    zone = "/thermal-zones/" + label + "-thermal"
    alert, crit = node(label + "_alert"), node(label + "_crit")
    require(cells(zone, "thermal-sensors") == phandle("tsens0") + [sensor],
            label + " TSENS link")
    require(alert.startswith(zone + "/trips/") and crit.startswith(zone + "/trips/") and
            strings(alert, "type") == ["passive"] and
            strings(crit, "type") == ["critical"] and
            cells(alert, "temperature") == [80000] and cells(crit, "temperature") == [100000],
            label + " inherited thermal trips")
    mapping = zone + "/cooling-maps/map0"
    require(cells(mapping, "trip") == phandle(label + "_alert") and
            cells(mapping, "cooling-device") == phandle(label) + [0xffffffff, 0xffffffff],
            label + " inherited cooling map")
print("TINYHOME_0131_SERVER_TOPOLOGY_PASS (static only; firmware and hardware unverified)")
print("TINYHOME_0121_DTB_REVIEW_PASS (static checks only)")
