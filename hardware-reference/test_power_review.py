import unittest
import power_review as p


def irq_node(label, compat, mapping):
    entries = ", ".join("<%d %d %d IRQ_TYPE_EDGE_BOTH>" % v for v in mapping.values())
    names = ", ".join('"'+k+'"' for k in mapping)
    return f'{label}: node@0 {{ compatible = "{compat}"; interrupts = {entries}; interrupt-names = {names}; }};'


def fixture():
    pmic = irq_node("pmi8950_smbcharger", "qcom,pmi8950-smbchg", p.EXPECTED)
    pmic += irq_node("pmi8950_fg", "qcom,pmi8996-fg", p.GAUGE)
    soc = '''tsens0: thermal-sensor@4a9000 {
        #qcom,sensors = <16>;
        reg = <0x4a9000 0x1000>, <0x4a8000 0x1000>;
        interrupts = <GIC_SPI 184 IRQ_TYPE_LEVEL_HIGH>, <GIC_SPI 314 IRQ_TYPE_LEVEL_HIGH>;
        interrupt-names = "uplow", "critical";
    };
    i2c_2: i2c@78b6000 { reg = <0x78b6000 0x600>; status = "disabled"; };'''
    charger = 'const struct smbchg_irq smbchg_irqs[] = {\n'
    for k in p.EXPECTED:
        charger += '{ "'+k+'", '+p.HANDLERS.get(k,"NULL")+' },\n'
    charger += '''};
    static void smbchg_handle_temp_shutdown(int irq, void *data) {
        hw_protection_trigger("test", 100);
        smbchg_charging_enable(chip, false);
        smbchg_usb_enable(chip, false);
    }
    power_supply_get_battery_info(chip, info);'''
    gauge = '''of_irq_get_byname(pdev->dev.of_node, "soc-delta");
    of_irq_get_byname(pdev->dev.of_node, "mem-avail");
    devm_power_supply_get_by_reference(chip->dev, "power-supplies");'''
    board = "\n".join('&'+k+' { status = "disabled"; };' for k in
                      ("spmi_bus","pmi8950_smbcharger","pmi8950_fg","i2c_2"))
    return [pmic,soc,charger,gauge,board]


class PowerTests(unittest.TestCase):
    def mutate(self,index,old,new,message):
        data=fixture()
        self.assertIn(old,data[index])
        data[index]=data[index].replace(old,new,1)
        with self.assertRaisesRegex(ValueError,message):
            p.modern_review(*data)

    def test_baseline(self):
        self.assertEqual(p.modern_review(*fixture()),8)

    def test_wrong_charger_irq(self):
        self.mutate(0,"<2 16 0 IRQ","<2 16 1 IRQ","charger IRQ")

    def test_changed_gauge_irq(self):
        self.mutate(0,"<2 64 4 IRQ","<2 64 5 IRQ","fuel gauge IRQ")

    def test_wrong_sensor_count(self):
        self.mutate(1,"<16>","<15>","TSENS count")

    def test_changed_critical_callback(self):
        self.mutate(2,'"temp-shutdown", smbchg_handle_temp_shutdown','"temp-shutdown", NULL',"critical callback")

    def test_missing_emergency_shutdown(self):
        self.mutate(2,"smbchg_usb_enable(chip, false);","", "thermal emergency")

    def test_enabled_external_bus(self):
        self.mutate(4,'&i2c_2 { status = "disabled"','&i2c_2 { status = "okay"',"explicitly disabled")

    def test_guessed_battery_profile(self):
        self.mutate(4,'&pmi8950_fg {','&pmi8950_fg { monitored-battery = <&guess>;',"unverified battery")

    def test_missing_gauge_lookup(self):
        self.mutate(3,'"mem-avail"','"wrong"',"gauge handler")


if __name__ == "__main__":
    unittest.main()
