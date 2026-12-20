#!/usr/bin/env python3
"""Find exact TB-X704F board descriptions, never substitute another tablet."""
import argparse
import pathlib
import re
import sys
import tempfile

EXACT = re.compile(r"(?<![a-z0-9])(?:tb[-_ ]?)?x704[-_ ]?f(?![a-z0-9])", re.I)
NEAR = re.compile(r"x704|tab\s*4\s*10\s*plus", re.I)

def inspect(root):
    boards = []
    near = []
    for p in sorted((root / "arch/arm64/boot/dts").rglob("*.dts")):
        raw = p.read_text(errors="replace")
        clean = re.sub(r"/\*.*?\*/|//[^\n]*", "", raw, flags=re.S)
        props = re.findall(r'\b(?:model|compatible)\s*=\s*([^;]+);', clean)
        values = " ".join(props)
        relative = p.relative_to(root / "arch/arm64/boot/dts").as_posix()
        if EXACT.search(values) and "lenovo" in values.lower():
            boards.append(relative)
        elif NEAR.search(values + " " + relative):
            near.append(relative)
    return boards, near

def self_test():
    with tempfile.TemporaryDirectory() as d:
        root = pathlib.Path(d)
        folder = root / "arch/arm64/boot/dts/qcom"
        folder.mkdir(parents=True)
        (folder / "test-f.dts").write_text('/ { model = "Lenovo TB-X704F"; compatible = "lenovo,tb-x704f", "qcom,msm8953"; };')
        (folder / "test-l.dts").write_text('/ { model = "Lenovo TB-X704L"; compatible = "lenovo,tb-x704l"; };')
        (folder / "comment.dts").write_text('/* model = "Lenovo TB-X704F"; */ / { model = "other"; };')
        (folder / "test-fake.dts").write_text('/ { model = "Lenovo X704FA"; };')
        assert inspect(root) == (["qcom/test-f.dts"], ["qcom/test-fake.dts", "qcom/test-l.dts"])
        (folder / "test-f.dts").unlink()
        assert not inspect(root)[0]
    print("PASS board identity fixtures (F vs L, suffix and comment rejection)")

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--kernel", type=pathlib.Path)
    parser.add_argument("--targets", type=pathlib.Path)
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.kernel:
        if not (args.kernel / "arch/arm64/boot/dts").is_dir():
            parser.error("kernel source lacks ARM64 device trees")
        boards, near = inspect(args.kernel)
        print("Exact TB-X704F matches:", boards)
        print("Related but NOT approved:", near)
        if args.targets:
            args.targets.write_text("".join(p.removesuffix(".dts") + ".dtb\n" for p in boards))
        if not boards:
            print("HARDWARE_GATE_BLOCKED: No exact board description in the pinned kernel.")
            return 2
        print("BOARD_SOURCE_FOUND: compilation only; physical hardware remains unverified.")
    elif not args.self_test:
        parser.error("provide --kernel or --self-test")
    return 0

if __name__ == "__main__":
    sys.exit(main())
