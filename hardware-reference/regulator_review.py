#!/usr/bin/env python3
"""Compare normalized stock PM8953 observations to pinned Linux source.
Offline, read-only; representable voltage != safe electrical operation.
"""
import argparse
import hashlib
import re
from pathlib import Path
import stock_dtb_audit as stock

# Observed bounds, not design recommendations.
RAILS = {
    "l5": (1800000, 1800000), "l6": (1800000, 1800000),
    "l7": (1800000, 1900000), "l8": (2900000, 2900000),
    "l9": (3000000, 3300000), "l10": (2850000, 2850000),
    "l11": (2950000, 2950000), "l12": (1800000, 2950000),
    "l15": (1800000, 3300000), "l19": (1200000, 1350000),
}
LEVELS = {"s2_level": (16, 384), "s7_level_ao": (16, 384)}
STORAGE = {"sdhc_1": ("l8", "l5"), "sdhc_2": ("l11", "l12")}
GROUPS = {
    "l5": "vdd_l4_l5_l6_l7_l16_l19",
    "l6": "vdd_l4_l5_l6_l7_l16_l19",
    "l7": "vdd_l4_l5_l6_l7_l16_l19",
    "l8": "vdd_l8_l11_l12_l13_l14_l15",
    "l9": "vdd_l9_l10_l17_l18_l22",
    "l10": "vdd_l9_l10_l17_l18_l22",
    "l11": "vdd_l8_l11_l12_l13_l14_l15",
    "l12": "vdd_l8_l11_l12_l13_l14_l15",
    "l15": "vdd_l8_l11_l12_l13_l14_l15",
    "l19": "vdd_l4_l5_l6_l7_l16_l19",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def modern_map(source):
    require(bool(re.search(r'\.compatible\s*=\s*"qcom,rpm-pm8953-regulators"\s*,\s*\.data\s*=\s*&rpm_pm8953_regulators', source)),
            "PM8953 match table missing")
    table = re.search(r"rpm_pm8953_regulators\[\]\s*=\s*\{(.*?)\n\};", source, re.S)
    require(table is not None, "PM8953 regulator table missing")
    rows = {}
    for rail, kind, ident, desc, supply in re.findall(
            r'\{\s*"([ls]\d+)"\s*,\s*QCOM_SMD_RPM_(LDOA|SMPA)\s*,\s*(\d+)\s*,\s*&(\w+)\s*,\s*"(\w+)"\s*\}', table[1]):
        require(rail not in rows and int(rail[1:]) == int(ident)
                and kind == ("LDOA" if rail[0] == "l" else "SMPA"), "invalid resource mapping")
        rows[rail] = (desc, supply)
    return rows


def voltage_values(source, descriptor):
    match = re.search(r"static const struct regulator_desc " + re.escape(descriptor)
                      + r"\s*=\s*\{(.*?)\n\};", source, re.S)
    require(match is not None, "missing descriptor " + descriptor)
    ranges = re.findall(r"REGULATOR_LINEAR_RANGE\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)", match[1])
    require(bool(ranges), "unsupported voltage representation")
    values = {}
    for base, first, last, step in (map(int, row) for row in ranges):
        require(0 <= first <= last <= 4096 and step > 0, "invalid voltage range")
        for selector in range(first, last+1):
            require(selector not in values, "overlapping voltage selectors")
            values[selector] = base + (selector-first)*step
    count = re.search(r"\.n_voltages\s*=\s*(\d+)", match[1])
    require(count is not None and set(values) == set(range(int(count[1]))), "selector count mismatch")
    return set(values.values())


def source_review(source):
    rows = modern_map(source)
    for rail, bounds in RAILS.items():
        require(rail in rows, "missing rail " + rail)
        descriptor, supply = rows[rail]
        require(supply == GROUPS[rail], "changed input group " + rail)
        values = voltage_values(source, descriptor)
        require(all(v in values for v in bounds), "unrepresentable stock endpoint " + rail)
    # Presence of ordinary s2/s7 descriptors does not translate RPM-level votes.
    require(all(s in rows for s in ("s2", "s7")), "missing SMPS resources")


def block(source, marker):
    match = re.search(marker + r"\s*\{", source)
    require(match is not None, "missing review node " + marker)
    start = match.end()
    level = 1
    for pos in range(start, len(source)):
        if source[pos] == "{":
            level += 1
        elif source[pos] == "}":
            level -= 1
            if not level:
                return source[start:pos]
    raise ValueError("unbalanced review node")


def board_review(source):
    # Narrow source check, complementing (not replacing) compiled DTB checks.
    source = re.sub(r"/\*.*?\*/|//[^\n]*", "", source, flags=re.S)
    provider = block(source, r"tinyhome_review_regulators:\s*regulators")
    require(re.findall(r'\bstatus\s*=\s*"([^"]+)"', provider) == ["disabled"],
            "review provider must remain disabled")
    require(not re.search(r"[\w-]+-supply\s*=", provider), "unverified upstream supply")
    require(set(re.findall(r"review_(l\d+):", provider)) == {"l5", "l8", "l11", "l12"},
            "unexpected review rail set")
    for rail in ("l5", "l8", "l11", "l12"):
        node = block(provider, r"review_" + rail + r":\s*" + rail)
        for key, value in zip(("min", "max"), RAILS[rail]):
            require(re.findall(r"regulator-"+key+r"-microvolt\s*=\s*<(\d+)>\s*;", node) == [str(value)],
                    "review voltage mismatch " + rail)
    for controller, rails in STORAGE.items():
        node = block(source, r"&" + controller)
        require(re.findall(r'\bstatus\s*=\s*"([^"]+)"', node) == ["disabled"],
                "storage must remain disabled")
        for key, rail in zip(("vmmc", "vqmmc"), rails):
            require(re.findall(key+r"-supply\s*=\s*<&(\w+)>\s*;", node) == ["review_"+rail],
                    "review storage supply mismatch")
        require("cd-gpios" not in node, "unverified card detection")


def stock_review(blob):
    require(hashlib.sha256(blob).hexdigest() == stock.REFERENCE, "not selected private stock FDT")
    nodes = stock.parse(blob)
    require(not stock.audit(nodes), "stock identity/consumer audit failed")
    for name, bounds in {**RAILS, **LEVELS}.items():
        matches = [(p, v) for p, v in nodes.items() if v.get("regulator-name") == ("pm8953_"+name).encode()+b"\0"]
        require(len(matches) == 1, "stock regulator identity " + name)
        path, props = matches[0]
        base = name.split("_")[0]
        parent = nodes[path.rsplit("/", 1)[0]]
        require(stock.cells(parent["qcom,resource-id"]) == (int(base[1:]),), "stock resource id " + name)
        require(stock.strings(parent["qcom,resource-name"]) == ("ldoa" if base[0]=="l" else "smpa",),
                "stock resource kind " + name)
        require(tuple(stock.cells(props["regulator-"+k+"-microvolt"])[0] for k in ("min","max")) == bounds,
                "stock range " + name)
    for path, rails in ((stock.EMMC, STORAGE["sdhc_1"]), (stock.SD, STORAGE["sdhc_2"])):
        for key, rail in zip(("qcom,vdd-voltage-level","qcom,vdd-io-voltage-level"), rails):
            require(stock.cells(nodes[path][key]) == RAILS[rail], "stock consumer voltage mismatch")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("driver", type=Path)
    p.add_argument("board", type=Path)
    p.add_argument("--private-stock", type=Path)
    args = p.parse_args()
    try:
        source_review(args.driver.read_text())
        board_review(args.board.read_text())
        if args.private_stock:
            with args.private_stock.open("rb") as stream:
                stock_review(stream.read(stock.MAX_SIZE+1))
            print("PASS private stock regulator reference and storage consumer bounds")
    except (ValueError, KeyError, OSError) as exc:
        p.exit(1, "FAIL: "+str(exc)+"\n")
    print("PASS: 10 LDO endpoint pairs and input group mappings; 4 disabled storage rails")
    print("BLOCKED: upstream supply wiring, s2/s7 level-vote translation and all physical operation")


if __name__ == "__main__":
    main()
