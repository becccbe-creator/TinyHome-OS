#!/usr/bin/env python3
"""Read-only, offline audit of the selected stock FDT candidate; never a flash gate."""
import argparse
import hashlib
import struct
from pathlib import Path

REFERENCE = "2e2aed286cc53ae4529036debec88dd6b87d22dfa4a0bc701542f8e24c7bff13"
MAX_SIZE = 4 * 1024 * 1024


def parse(blob):
    if not 40 <= len(blob) <= MAX_SIZE:
        raise ValueError("invalid FDT size")
    magic, total, st, ss, res, ver, compat, _, sl, tl = struct.unpack_from(">10I", blob)
    if (magic != 0xd00dfeed or total != len(blob) or ver != 17
            or compat > 17 or st % 4 or res % 8
            or not 40 <= res < st or not st + tl <= ss <= total
            or ss + sl > total):
        raise ValueError("invalid FDT header/block bounds")
    if not any(blob[p:p+16] == bytes(16) for p in range(res, st-15, 16)):
        raise ValueError("missing reservation terminator")
    nodes, stack = {}, []
    p, end = st, st + tl
    while p + 4 <= end:
        token, = struct.unpack_from(">I", blob, p)
        p += 4
        if token == 1:
            stop = blob.index(0, p, end)
            name = blob[p:stop].decode("ascii")
            p = (stop + 4) & ~3
            if (not stack and (name or nodes)) or (stack and (not name or "/" in name)):
                raise ValueError("invalid FDT node")
            stack.append(name)
            path = "/".join(stack) or "/"
            if path in nodes:
                raise ValueError("duplicate FDT node")
            nodes[path] = {}
        elif token == 2:
            if not stack:
                raise ValueError("unbalanced FDT")
            stack.pop()
        elif token == 3:
            if not stack or p + 8 > end:
                raise ValueError("invalid FDT property")
            size, off = struct.unpack_from(">II", blob, p)
            p += 8
            if p + size > end or off >= sl:
                raise ValueError("invalid FDT property bounds")
            stop = blob.index(0, ss+off, ss+sl)
            key = blob[ss+off:stop].decode("ascii")
            props = nodes["/".join(stack) or "/"]
            if not key or key in props:
                raise ValueError("duplicate/empty FDT property")
            props[key] = blob[p:p+size]
            p = (p+size+3) & ~3
        elif token == 4:
            continue
        elif token == 9:
            if stack or "/" not in nodes or p != end:
                raise ValueError("invalid FDT end")
            return nodes
        else:
            raise ValueError("unknown FDT token")
    raise ValueError("missing FDT end")


def cells(value):
    if len(value) % 4:
        raise ValueError("invalid cell length")
    return struct.unpack(">%dI" % (len(value)//4), value)


def strings(value):
    if not value.endswith(b"\0"):
        raise ValueError("invalid FDT string")
    return tuple(s.decode("ascii") for s in value[:-1].split(b"\0"))


EMMC = "/soc/sdhci@7824900"
SD = "/soc/sdhci@7864900"
TOUCH = "/soc/i2c@78b7000/goodix_ts@5d"
TYPEC = "/soc/i2c@7af5000/fusb30x@22"
WIFI = "/soc/qcom,wcnss-wlan@0a000000"
USB = "/soc/ssusb@7000000"
DSI = "/soc/qcom,mdss_dsi@0/qcom,mdss_dsi_ctrl0@1a94000"
GPU = "/soc/qcom,kgsl-3d0@1c00000"
THERMAL = "/soc/tsens@4a8000"
GAUGE = "/soc/i2c@78b6000/couloMeter@55"

# Values are observations of the old binding, NOT mainline configuration.
NUMERIC = {
    "/": {"qcom,board-id": (11, 0), "qcom,msm-id": (293, 0, 304, 0)},
    EMMC: {"qcom,bus-width": (8,), "qcom,nonremovable": ()},
    SD: {"qcom,bus-width": (4,)},
    TOUCH: {"reg": (0x5d,)},
    TYPEC: {"reg": (0x22,)},
    WIFI: {"qcom,is-pronto-v3": ()},
    GPU: {"qcom,chipid": (0x05000600,)},
    THERMAL: {"qcom,sensors": (16,)},
    GAUGE: {"reg": (0x55,)},
}
COMPATIBLE = {
    "/": "qcom,msm8953-qrd-sku3", TOUCH: "goodix,gt9xx",
    TYPEC: "fairchild,fusb302", WIFI: "qcom,wcnss_wlan",
    USB+"/dwc3@7000000": "snps,dwc3", GAUGE: "qcom,couloMeter",
}
GPIOS = {
    SD: {"cd-gpios": 133},
    TOUCH: {"goodix,rst-gpio": 64, "goodix,irq-gpio": 65},
    TYPEC: {"fairchild,int_n": 46, "qcom,vconn_en": 87, "qcom,usb_id": 8},
}
SUPPLIES = {
    EMMC: {"vdd-supply": "pm8953_l8", "vdd-io-supply": "pm8953_l5"},
    SD: {"vdd-supply": "pm8953_l11", "vdd-io-supply": "pm8953_l12"},
    TOUCH: {"vdd_ana-supply": "pm8953_l10", "vcc_i2c-supply": "pm8953_l6"},
    TYPEC: {"vdd-supply": "pm8953_l15", "vcc_i2c-supply": "pm8953_l6"},
    WIFI: {"qcom,pronto-vddmx-supply": "pm8953_s7_level_ao",
           "qcom,pronto-vddcx-supply": "pm8953_s2_level",
           "qcom,pronto-vddpx-supply": "pm8953_l5",
           "qcom,iris-vddxo-supply": "pm8953_l7",
           "qcom,iris-vddrfa-supply": "pm8953_l19",
           "qcom,iris-vddpa-supply": "pm8953_l9",
           "qcom,iris-vdddig-supply": "pm8953_l5"},
    USB: {"vbus_dwc3-supply": "smbcharger_charger_otg"},
}


def audit(nodes):
    errors = []
    def check(ok, label):
        if not ok:
            errors.append(label)

    def get(path, key):
        return nodes.get(path, {}).get(key)

    handles = {}
    for path, props in nodes.items():
        ids = [cells(props[k]) for k in ("phandle", "linux,phandle") if k in props]
        if ids:
            if len(ids[0]) != 1 or ids[0][0] in (0, 0xffffffff) or any(x != ids[0] for x in ids):
                raise ValueError("invalid phandle")
            ident = ids[0][0]
            if ident in handles:
                raise ValueError("duplicate phandle")
            handles[ident] = props

    def target(path, key):
        raw = get(path, key)
        ids = cells(raw) if raw is not None else ()
        return handles.get(ids[0], {}) if len(ids) == 1 else {}

    for path, props in NUMERIC.items():
        for key, expected in props.items():
            raw = get(path, key)
            check(raw is not None and cells(raw) == expected, path + ":" + key)
    for path, expected in COMPATIBLE.items():
        raw = get(path, "compatible")
        check(raw is not None and expected in strings(raw), path + ":compatible")
    for path, props in GPIOS.items():
        for key, expected in props.items():
            raw = get(path, key)
            spec = cells(raw) if raw is not None else ()
            check(len(spec) == 3 and spec[0] in handles and spec[1] == expected, path + ":" + key)
    for path, props in SUPPLIES.items():
        for key, expected in props.items():
            raw = target(path, key).get("regulator-name")
            check(raw is not None and strings(raw) == (expected,), path + ":" + key)
    panel = target(DSI, "qcom,dsi-pref-prim-pan")
    raw = panel.get("qcom,mdss-dsi-panel-name")
    check(raw is not None and strings(raw) == ("nt51021b inx wuxga video mode dsi panel",), "preferred panel")
    for key, expected in (("width", 1200), ("height", 1920), ("framerate", 60)):
        raw = panel.get("qcom,mdss-dsi-panel-"+key)
        check(raw is not None and cells(raw) == (expected,), "panel:"+key)
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dtb", type=Path)
    args = parser.parse_args()
    try:
        with args.dtb.open("rb") as stream:
            blob = stream.read(MAX_SIZE+1)
        if hashlib.sha256(blob).hexdigest() != REFERENCE:
            raise ValueError("not the exact selected stock reference")
        nodes = parse(blob)
        errors = audit(nodes)
        if errors:
            raise ValueError("reference mismatch: " + ", ".join(errors))
    except (OSError, ValueError, struct.error) as exc:
        parser.exit(1, "FAIL: " + str(exc) + "\n")
    print("PASS: selected stock reference; %d nodes, %d properties" %
          (len(nodes), sum(map(len, nodes.values()))))
    print("Identity, storage, GPIO references, regulator links, Wi-Fi, GPU, thermal")
    print("and preferred display geometry match recorded observations.")
    print("NOT proof of live hardware, driver compatibility, boot or flash readiness.")


if __name__ == "__main__":
    main()
