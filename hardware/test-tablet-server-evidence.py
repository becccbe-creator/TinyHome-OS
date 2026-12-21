#!/usr/bin/env python3
"""Exercise collector against file fixtures only, never the CI host hardware."""
from pathlib import Path
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("tablet-server-evidence.sh")

class EvidenceTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.addCleanup(self.tmp.cleanup)
        self.put("model", b"TB-X704F\n")

    def put(self, path, data):
        p = self.root / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
        return p

    def collect(self):
        return subprocess.run(["sh", str(SCRIPT), "--fixture", str(self.root)],
                              text=True, capture_output=True, check=False)

    def test_nodes_and_big_endian_cells(self):
        self.put("proc/device-tree/soc/i2c@7af5000/fusb30x@22/compatible", b"fairchild,fusb302\0")
        self.put("proc/device-tree/soc/sdhci@7864900/cd-gpios", bytes.fromhex("000000010000008500000000"))
        self.put("proc/device-tree/soc/tsens@4a8000/qcom,sensors", bytes.fromhex("00000010"))
        result = self.collect()
        self.assertEqual(result.returncode, 0)
        self.assertIn("DT_TYPEC_COMPATIBLE=fairchild,fusb302,", result.stdout)
        self.assertIn("DT_SD_CD_GPIOS=000000010000008500000000", result.stdout)
        self.assertIn("DT_TSENS_SENSOR_COUNT=00000010", result.stdout)

    def test_missing_is_unknown_not_negative_confirmation(self):
        result = self.collect()
        self.assertEqual(result.returncode, 0)
        self.assertIn("mode=FIXTURE", result.stdout)
        self.assertIn("DT_SD_CD_GPIOS=UNAVAILABLE", result.stdout)
        self.assertIn("WLAN_DRIVER=UNAVAILABLE", result.stdout)
        self.assertIn("BATTERY_temp=UNAVAILABLE", result.stdout)
        self.assertNotIn("FIRMWARE_VISIBLE=", result.stdout)
        self.assertIn("visibility_only_not_presence_or_compatibility_proof", result.stdout)

    def test_firmware_and_driver_without_sensitive_contents(self):
        self.put("vendor/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin", b"PRIVATE_CALIBRATION")
        self.put("sys/class/net/wlan0/address", b"PRIVATE_MAC")
        self.put("sys/block/mmcblk0/device/cid", b"PRIVATE_CID")
        driver = self.root / "sys/class/net/wlan0/device/driver"
        driver.parent.mkdir(parents=True, exist_ok=True)
        driver.symlink_to("/sys/bus/platform/drivers/wcnss_wlan")
        self.put("sys/block/mmcblk0/device/type", b"MMC\n")
        self.put("sys/block/mmcblk0/size", b"123456\n")
        result = self.collect()
        self.assertEqual(result.returncode, 0)
        self.assertIn("WLAN_DRIVER=wcnss_wlan", result.stdout)
        self.assertIn("FIRMWARE_VISIBLE=/vendor/firmware/wlan/prima/WCNSS_qcom_wlan_nv.bin", result.stdout)
        self.assertIn("mmcblk0_SECTORS=123456", result.stdout)
        self.assertNotIn("PRIVATE_", result.stdout)

    def test_thermal_and_battery_values_are_read_only(self):
        self.put("sys/class/thermal/thermal_zone0/type", b"cpu0\n")
        self.put("sys/class/thermal/thermal_zone0/temp", b"37000\n")
        p = self.put("sys/class/power_supply/battery/temp", b"277\n")
        result = self.collect()
        self.assertEqual(result.returncode, 0)
        self.assertIn("thermal_zone0_TEMP_RAW=37000", result.stdout)
        self.assertIn("BATTERY_temp=277", result.stdout)
        self.assertEqual(p.read_bytes(), b"277\n")

    def test_wrong_model_rejected(self):
        self.put("model", b"TB-X704L\n")
        result = self.collect()
        self.assertEqual(result.returncode, 2)
        self.assertNotIn("EVIDENCE_COMPLETE", result.stdout)

    def test_multiline_value_rejected(self):
        self.put("sys/class/power_supply/battery/health", b"Good\nINJECTED=secret\n")
        result = self.collect()
        self.assertIn("BATTERY_health=UNAVAILABLE", result.stdout)
        self.assertNotIn("INJECTED", result.stdout)

if __name__ == "__main__":
    unittest.main(verbosity=2)
