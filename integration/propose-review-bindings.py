#!/usr/bin/env python3
"""Propose two narrowly scoped binding fixes in a disposable kernel checkout."""
from pathlib import Path
import re

base = Path("Documentation/devicetree/bindings")
def replace_exact(path, old, new):
    p = base / path
    text = p.read_text()
    if text.count(old) != 1:
        raise SystemExit("FAIL unexpected pinned binding context: " + str(p))
    p.write_text(text.replace(old, new))
    print("PROPOSED_BINDING_CHANGE", path)

# The exact Lenovo model is corroborated by the owner and archived sources.
# Register our own board string next to the msm8953 family, not a different
# manufacturer's model.
replace_exact("arm/qcom.yaml",
    "              - flipkart,rimob\n              - motorola,potter\n",
    "              - flipkart,rimob\n              - lenovo,tb-x704f\n              - motorola,potter\n")

# The original ungrouped alternation matches the first letter of 'status'
# as if it were a regulator child. Anchor the whole expression; keep the
# existing allowed names/quantifiers, and leave standard status validation
# to the core schema. Do not remove any regulator property validation.
old = r"^((s|l|lvs|5vs)[0-9]*)|(boost-bypass)|(bob)$"
new = r"^((s|l|lvs|5vs)[0-9]*|boost-bypass|bob)$"
assert re.search(old, "status") and not re.search(new, "status")
for name in ("s1", "l5", "lvs1", "5vs1", "boost-bypass", "bob"):
    assert re.fullmatch(new, name)
replace_exact("regulator/qcom,smd-rpm-regulator.yaml",
    '  "' + old + '":', '  "' + new + '":')
