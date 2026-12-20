#!/usr/bin/env python3
"""Compare primary diagnostic lines without treating exit 0 as approval."""
from collections import Counter
from pathlib import Path
import sys

def primary(path):
    lines = Path(path).read_text(encoding="utf-8").splitlines()
    result = Counter()
    for line in lines:
        if ".dtb: " in line:
            result[line.split(".dtb: ", 1)[1]] += 1
        elif "Traceback (most recent call last)" in line:
            raise SystemExit("FAIL validator traceback in " + path)
    return result

if len(sys.argv) != 4:
    raise SystemExit("Usage: compare-schema-diagnostics.py BASELINE CANDIDATE PROPOSED")
baseline, candidate, proposed = map(primary, sys.argv[1:])
for name, data in (("BASELINE", baseline), ("CANDIDATE_STOCK", candidate),
                   ("CANDIDATE_PROPOSED_BINDINGS", proposed)):
    print(name, "primary diagnostic count:", sum(data.values()))
for name, data in (("CANDIDATE_ADDED_VS_012", candidate - baseline),
                   ("CANDIDATE_REMOVED_VS_012", baseline - candidate),
                   ("PROPOSAL_REMOVED", candidate - proposed),
                   ("PROPOSAL_ADDED", proposed - candidate)):
    print(name, "count:", sum(data.values()))
    for item, count in sorted(data.items()):
        print(f"  {count}x {item}")

def board_error(s):
    return s.startswith("/ (lenovo,tb-x704f): compatible:")
def provider_error(s):
    return "regulators" in s and "status:" in s and "is not of type 'object'" in s
for test, label in ((board_error, "Lenovo root compatible"),
                    (provider_error, "RPM status misclassified as regulator")):
    if not any(test(s) for s in candidate):
        raise SystemExit("FAIL expected stock diagnostic missing: " + label)
    if any(test(s) for s in proposed):
        raise SystemExit("FAIL proposed fix not effective: " + label)
    print("PASS proposed binding fix:", label)
if proposed - candidate:
    raise SystemExit("FAIL proposed bindings introduced new diagnostics")
print("TINYHOME_0122_BINDING_PROPOSAL_PASS (local review only)")
if proposed:
    print("SCHEMA_REVIEW_REQUIRED — remaining diagnostics; not approved for boot")
else:
    print("SCHEMA_NO_PRIMARY_DIAGNOSTICS — not approval for boot")
