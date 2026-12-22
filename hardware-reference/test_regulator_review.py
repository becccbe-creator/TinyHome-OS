import unittest
import regulator_review as r


def fixture_driver():
    result = ['{ .compatible = "qcom,rpm-pm8953-regulators", .data = &rpm_pm8953_regulators },',
              'static const struct rpm_regulator_data rpm_pm8953_regulators[] = {']
    for rail, group in r.GROUPS.items():
        result.append(f'{{ "{rail}", QCOM_SMD_RPM_LDOA, {rail[1:]}, &fixture_ldo, "{group}" }},')
    for num in (2, 7):
        result.append(f'{{ "s{num}", QCOM_SMD_RPM_SMPA, {num}, &unused, "vdd_s{num}" }},')
    result.extend(['};', 'static const struct regulator_desc fixture_ldo = {',
                   'REGULATOR_LINEAR_RANGE(1000000, 0, 240, 10000),',
                   '.n_voltages = 241,', '};'])
    return "\n".join(result)


def fixture_board():
    result = ['tinyhome_review_regulators: regulators { status = "disabled";']
    for rail in ("l5", "l8", "l11", "l12"):
        lo, hi = r.RAILS[rail]
        result.append(f'review_{rail}: {rail} {{ regulator-min-microvolt = <{lo}>; regulator-max-microvolt = <{hi}>; }};')
    result.append('};')
    for controller, (main, io) in r.STORAGE.items():
        result.append(f'&{controller} {{ status = "disabled"; vmmc-supply = <&review_{main}>; vqmmc-supply = <&review_{io}>; }};')
    return "\n".join(result)


class ReviewTests(unittest.TestCase):
    def test_synthetic_source_and_board(self):
        r.source_review(fixture_driver())
        r.board_review(fixture_board())

    def test_wrong_supply_group(self):
        with self.assertRaisesRegex(ValueError, "input group"):
            r.source_review(fixture_driver().replace("vdd_l8_l11_l12_l13_l14_l15", "vdd_wrong"))

    def test_unrepresentable_voltage(self):
        with self.assertRaisesRegex(ValueError, "unrepresentable"):
            r.source_review(fixture_driver().replace("240, 10000", "240, 100000"))

    def test_bad_resource_id(self):
        with self.assertRaisesRegex(ValueError, "resource"):
            r.source_review(fixture_driver().replace('"l8", QCOM_SMD_RPM_LDOA, 8', '"l8", QCOM_SMD_RPM_LDOA, 9'))

    def test_active_provider_and_controller(self):
        for changed in (fixture_board().replace('disabled', 'okay', 1),
                        fixture_board().replace('&sdhc_1 { status = "disabled"', '&sdhc_1 { status = "okay"')):
            with self.assertRaisesRegex(ValueError, "disabled"):
                r.board_review(changed)

    def test_wrong_review_voltage_and_supply(self):
        for changed in (fixture_board().replace("<2900000>", "<3000000>"),
                        fixture_board().replace("vmmc-supply = <&review_l8>", "vmmc-supply = <&review_l5>")):
            with self.assertRaisesRegex(ValueError, "mismatch"):
                r.board_review(changed)

    def test_no_guessed_upstream_supply(self):
        with self.assertRaisesRegex(ValueError, "upstream"):
            r.board_review(fixture_board().replace('regulators {', 'regulators { vdd-x-supply = <&guess>;'))

    def test_no_guessed_card_detect(self):
        with self.assertRaisesRegex(ValueError, "card detection"):
            r.board_review(fixture_board().replace('&sdhc_2 {', '&sdhc_2 { cd-gpios = <&guess 133 0>;'))


if __name__ == "__main__":
    unittest.main()
