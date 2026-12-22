"""Synthetic tests only; no Lenovo binaries or private device data."""
import struct
import unittest
import stock_dtb_audit as a


def cell(*values):
    return struct.pack(">%dI" % len(values), *values)


def string(value):
    return value.encode("ascii") + b"\0"


def fixture():
    # Build artificial nodes with arbitrary phandle IDs, not copied DTB data.
    nodes = {
        "/": {"compatible": string("qcom,msm8953-qrd-sku3"),
              "qcom,board-id": cell(11, 0), "qcom,msm-id": cell(293, 0, 304, 0)},
        a.EMMC: {"qcom,bus-width": cell(8), "qcom,nonremovable": b""},
        a.SD: {"qcom,bus-width": cell(4), "cd-gpios": cell(100, 133, 0)},
        a.TOUCH: {"compatible": string("goodix,gt9xx"), "reg": cell(0x5d),
                  "goodix,rst-gpio": cell(100, 64, 0), "goodix,irq-gpio": cell(100, 65, 0)},
        a.TYPEC: {"compatible": string("fairchild,fusb302"), "reg": cell(0x22),
                  "fairchild,int_n": cell(100, 46, 0), "qcom,vconn_en": cell(100, 87, 0),
                  "qcom,usb_id": cell(101, 8, 0)},
        a.WIFI: {"compatible": string("qcom,wcnss_wlan"), "qcom,is-pronto-v3": b""},
        a.USB: {},
        a.USB+"/dwc3@7000000": {"compatible": string("snps,dwc3")},
        a.GPU: {"qcom,chipid": cell(0x05000600)},
        a.THERMAL: {"qcom,sensors": cell(16)},
        a.GAUGE: {"compatible": string("qcom,couloMeter"), "reg": cell(0x55)},
        a.DSI: {"qcom,dsi-pref-prim-pan": cell(102)},
        "/synthetic-gpio": {"phandle": cell(100)},
        "/synthetic-pmic": {"phandle": cell(101)},
        "/synthetic-panel": {"phandle": cell(102),
            "qcom,mdss-dsi-panel-name": string("nt51021b inx wuxga video mode dsi panel"),
            "qcom,mdss-dsi-panel-width": cell(1200), "qcom,mdss-dsi-panel-height": cell(1920),
            "qcom,mdss-dsi-panel-framerate": cell(60)},
    }
    # Supply targets are generated from the normalized contract; negative tests
    # independently assert that wrong and unresolved references are rejected.
    for path, supplies in a.SUPPLIES.items():
        for key, name in supplies.items():
            ident = 200 + len(nodes)
            nodes["/synthetic-regulator-"+str(ident)] = {
                "phandle": cell(ident), "regulator-name": string(name)}
            nodes[path][key] = cell(ident)
    return nodes


def encode(nodes):
    # Minimal standards-shaped FDT serializer for tests.
    nodes = {p: dict(v) for p, v in nodes.items()}
    for path in list(nodes):
        while path != "/":
            path = path.rsplit("/", 1)[0] or "/"
            nodes.setdefault(path, {})
    names = bytearray()
    body = bytearray()
    def padded(data):
        return data + bytes((-len(data)) % 4)
    def visit(path):
        body.extend(cell(1))
        body.extend(padded(string(path.rsplit("/", 1)[-1])))
        for key, value in nodes[path].items():
            off = len(names)
            names.extend(string(key))
            body.extend(cell(3, len(value), off))
            body.extend(padded(value))
        for child in sorted(nodes):
            if child != "/" and (child.rsplit("/", 1)[0] or "/") == path:
                visit(child)
        body.extend(cell(2))
    visit("/")
    body.extend(cell(9))
    st = 56
    ss = st + len(body)
    return cell(0xd00dfeed, ss+len(names), st, ss, 40, 17, 16, 0, len(names), len(body)) + bytes(16) + body + names


class AuditTests(unittest.TestCase):
    def test_synthetic_round_trip(self):
        self.assertEqual(a.audit(a.parse(encode(fixture()))), [])

    def test_wrong_board(self):
        n = fixture()
        n["/"]["qcom,board-id"] = cell(12, 0)
        self.assertIn("/:qcom,board-id", a.audit(a.parse(encode(n))))

    def test_missing_nonremovable(self):
        n = fixture()
        del n[a.EMMC]["qcom,nonremovable"]
        self.assertIn(a.EMMC+":qcom,nonremovable", a.audit(n))

    def test_wrong_and_missing_supply(self):
        n = fixture()
        n[a.EMMC]["vdd-supply"] = n[a.SD]["vdd-supply"]
        n[a.TOUCH]["vcc_i2c-supply"] = cell(999)
        errors = a.audit(n)
        self.assertIn(a.EMMC+":vdd-supply", errors)
        self.assertIn(a.TOUCH+":vcc_i2c-supply", errors)

    def test_wrong_gpio_and_panel(self):
        n = fixture()
        n[a.SD]["cd-gpios"] = cell(100, 132, 0)
        n["/synthetic-panel"]["qcom,mdss-dsi-panel-width"] = cell(1920)
        self.assertIn(a.SD+":cd-gpios", a.audit(n))
        self.assertIn("panel:width", a.audit(n))

    def test_duplicate_handle(self):
        n = fixture()
        n["/synthetic-pmic"]["phandle"] = cell(100)
        with self.assertRaises(ValueError):
            a.audit(n)

    def test_corrupt_header_and_truncation(self):
        blob = encode(fixture())
        for corrupt in (bytes(4)+blob[4:], blob[:-1], blob[:56]+cell(99)+blob[60:]):
            with self.subTest():
                with self.assertRaises(ValueError):
                    a.parse(corrupt)


if __name__ == "__main__":
    unittest.main()
