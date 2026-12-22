#!/usr/bin/env python3
"""Read-only stock-to-modern charger, fuel gauge and TSENS review."""
import argparse
import hashlib
import re
from pathlib import Path
import stock_dtb_audit as stock
from regulator_review import block, require

# Normalize the stock interrupt names by SPMI peripheral and bit.
GROUPS = (
    (0x10, tuple(enumerate(("chg-error", "chg-inhibit", "chg-prechg-sft", "chg-complete-chg-sft",
                            "chg-p2f-thr", "chg-rechg-thr", "chg-taper-thr", "chg-tcc-thr")))),
    (0x11, ((0, "otg-fail"), (1, "otg-oc"), (3, "usbid-change"))),
    (0x12, tuple(enumerate(("batt-hot", "batt-warm", "batt-cold", "batt-cool", "batt-ov",
                            "batt-low", "batt-missing", "batt-term-missing")))),
    (0x13, ((0, "usbin-uv"), (1, "usbin-ov"), (2, "usbin-src-det"), (5, "aicl-done"))),
    (0x14, ((0, "dcin-uv"), (1, "dcin-ov"))),
    (0x16, tuple(enumerate(("power-ok", "temp-shutdown", "wdog-timeout", "flash-fail", "otst2", "otst3")))),
)
EXPECTED = {name: (2, peripheral, bit) for peripheral, members in GROUPS for bit, name in members}
GAUGE = {"soc-delta": (2, 0x40, 4), "mem-avail": (2, 0x44, 0)}
PMIC = "/soc/qcom,spmi@200f000/qcom,pmi8950@2"
HANDLERS = {"batt-hot": "smbchg_handle_batt_temp", "batt-cold": "smbchg_handle_batt_temp",
            "batt-warm": "smbchg_handle_batt_temp", "batt-cool": "smbchg_handle_batt_temp",
            "batt-missing": "smbchg_handle_batt_presence", "temp-shutdown": "smbchg_handle_temp_shutdown",
            "otg-oc": "smbchg_handle_otg_oc", "otg-fail": "smbchg_handle_otg_fail"}


def clean(src):
    return re.sub(r"/\*.*?\*/|//[^\n]*", "", src, flags=re.S)


def prop(src, name):
    hits = re.findall(r"(?<![\w,-])" + re.escape(name) + r"\s*=\s*([^;]+);", src)
    require(len(hits) == 1, "missing or duplicate " + name)
    return hits[0]


def names(src, name):
    return re.findall(r'"([^"]+)"', prop(src, name))


def integers(src, name):
    return [int(x, 0) for x in re.findall(r"0x[0-9a-fA-F]+|\b\d+\b", prop(src, name))]


def source_irq(src):
    labels = names(src, "interrupt-names")
    tuples = [v.split() for v in re.findall(r"<([^>]+)>", prop(src, "interrupts"))]
    require(len(labels) == len(tuples) == len(set(labels)), "invalid IRQ name/tuple count")
    require(all(len(t) == 4 for t in tuples), "invalid SPMI IRQ tuple")
    return dict(zip(labels, (tuple(int(x, 0) for x in t[:3]) for t in tuples)))


def modern_review(pmic, soc, charger, gauge, board):
    pmic, soc, board = map(clean, (pmic, soc, board))
    ch = block(pmic, r"pmi8950_smbcharger:\s*[\w@-]+")
    fg = block(pmic, r"pmi8950_fg:\s*[\w@-]+")
    require(source_irq(ch) == EXPECTED, "charger IRQ routes differ")
    require(source_irq(fg) == GAUGE, "fuel gauge IRQ routes differ")
    require(names(ch, "compatible") == ["qcom,pmi8950-smbchg"], "charger identity")
    require(names(fg, "compatible") == ["qcom,pmi8996-fg"], "fuel gauge identity")
    table = re.search(r"smbchg_irqs\[\]\s*=\s*\{(.*?)\n\};", charger, re.S)
    require(table is not None, "driver IRQ table missing")
    rows = re.findall(r'\{\s*"([^"]+)"\s*,\s*(\w+)\s*\}', table[1])
    mappings = dict(rows)
    require(len(rows) == len(mappings) == 31 and set(mappings) == set(EXPECTED), "driver IRQ names differ")
    require(all(mappings[k] == v for k,v in HANDLERS.items()), "critical callback mapping differs")
    emergency = block(charger, r"smbchg_handle_temp_shutdown\([^)]*\)")
    require(all(t in emergency for t in ('hw_protection_trigger(', 'smbchg_charging_enable(chip, false)',
                                         'smbchg_usb_enable(chip, false)')), "thermal emergency path changed")
    require("power_supply_get_battery_info" in charger, "battery info lookup missing")
    require(all('of_irq_get_byname(pdev->dev.of_node, "'+k+'")' in gauge for k in GAUGE),
            "gauge handler lookup missing")
    require('devm_power_supply_get_by_reference(chip->dev, "power-supplies")' in gauge, "gauge supply lookup missing")
    ts = block(soc, r"tsens0:\s*[\w@-]+")
    require(integers(ts, "#qcom,sensors") == [16], "TSENS count")
    require(integers(ts, "reg") == [0x4a9000, 0x1000, 0x4a8000, 0x1000], "TSENS TM/SROT geometry")
    require(names(ts, "interrupt-names") == ["uplow", "critical"], "TSENS IRQ names")
    tuples = [v.split() for v in re.findall(r"<([^>]+)>", prop(ts, "interrupts"))]
    require(len(tuples) == 2 and all(len(t) == 3 and t[0] == "GIC_SPI" for t in tuples)
            and [int(t[1],0) for t in tuples] == [184,314], "TSENS IRQ routes")
    bus = block(soc, r"i2c_2:\s*[\w@-]+")
    require(integers(bus, "reg") == [0x78b6000, 0x600] and names(bus,"status") == ["disabled"], "external gauge bus")
    for label in ("spmi_bus", "pmi8950_smbcharger", "pmi8950_fg", "i2c_2"):
        node = block(board, r"&"+label)
        require(names(node, "status") == ["disabled"], label+" must be explicitly disabled")
        require(not re.search(r"\b(?:monitored-battery|power-supplies|constant-charge-current-max-microamp|constant-charge-voltage-max-microvolt)\s*=", node),
                "unverified battery properties")
    require("simple-battery" not in board and "couloMeter" not in board,
            "unverified battery or external gauge instantiated")
    return sum(v != "NULL" for v in mappings.values())


def private_review(blob):
    require(hashlib.sha256(blob).hexdigest() == stock.REFERENCE, "not selected reference")
    nodes = stock.parse(blob)
    require(not stock.audit(nodes), "stock audit failed")
    charger = PMIC+"/qcom,qpnp-smbcharger"
    fg = PMIC+"/qcom,fg"
    def irq_map(parent):
        result = {}
        for path, props in nodes.items():
            if path.rsplit("/", 1)[0] != parent or "interrupt-names" not in props:
                continue
            labels = stock.strings(props["interrupt-names"])
            cells = stock.cells(props["interrupts"])
            require(len(cells) == 3*len(labels), "legacy IRQ shape")
            for i, label in enumerate(labels):
                require(label not in result, "duplicate stock IRQ")
                result[label] = cells[3*i:3*i+3]
        return result
    require(irq_map(charger) == EXPECTED, "stock charger IRQ map")
    irq = irq_map(fg)
    require(irq["delta-soc"] == GAUGE["soc-delta"] and irq["mem-avail"] == GAUGE["mem-avail"], "stock gauge map")
    ts = nodes[stock.THERMAL]
    require(stock.cells(ts["qcom,sensors"]) == (16,) and
            stock.cells(ts["reg"])[:2] == (0x4a8000,0x2000) and
            stock.cells(ts["interrupts"]) == (0,184,0,0,314,0), "stock TSENS")
    profile = nodes["/qcom,battery-data"]
    for path in (charger, fg):
        require(nodes[path]["qcom,battery-data"] == profile["phandle"], "stock profile reference")
    options = []
    for path, props in nodes.items():
        if path.rsplit("/",1)[0] == "/qcom,battery-data":
            options.append(tuple(stock.cells(props[k])[0] for k in
                           ("qcom,batt-id-kohm","qcom,nom-batt-capacity-mah")))
    require(sorted(options) == [(100,7000),(1000,7000)], "stock battery alternatives")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("pmic","soc","charger","gauge","board"):
        parser.add_argument(name, type=Path)
    parser.add_argument("--private-stock", type=Path)
    args = parser.parse_args()
    try:
        count = modern_review(*(getattr(args,n).read_text() for n in ("pmic","soc","charger","gauge","board")))
        if args.private_stock:
            with args.private_stock.open("rb") as stream:
                private_review(stream.read(stock.MAX_SIZE+1))
            print("PASS private stock IRQ, sensor and battery-profile references")
    except (ValueError, KeyError, OSError) as exc:
        parser.exit(1, "FAIL: "+str(exc)+"\n")
    print("PASS 31 charger IRQ routes, 2 gauge routes, 16 TSENS declarations")
    print("Driver has %d/31 non-NULL IRQ callbacks; hardware protection not established" % count)
    print("BLOCKED: battery identity, external gauge, temperature calibration, physical charging")


if __name__ == "__main__":
    main()
