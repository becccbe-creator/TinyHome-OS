#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="$1"
out="$root/board-output"
mkdir -p "$out"
pin=9e921a3c1eeba9c9826824c8aad6b288227c2682
test "$(git -C "$src" rev-parse HEAD)" = "$pin"
printf '%s\n' "$pin" > "$out/upstream-commit.txt"
cpp -nostdinc -I "$src/include" -I "$src/arch/arm64/boot/dts/qcom" \
    -undef -D__DTS__ -x assembler-with-cpp \
    "$root/board/msm8953-lenovo-tbx704f-COMPILE-ONLY.dts" > "$out/board.preprocessed.dts"
dtc -I dts -O dtb -o "$out/COMPILE-ONLY.dtb" "$out/board.preprocessed.dts" 2> "$out/dtc-warnings.txt" || {
    cat "$out/dtc-warnings.txt" >&2
    exit 1
}
fdtget "$out/COMPILE-ONLY.dtb" / compatible | grep -Fx 'lenovo,tbx704f qcom,msm8953'
for address in i2c@78b7000 i2c@78b7000/touchscreen@5d mmc@7824900 mmc@7864900 usb@7000000 display-subsystem@1a00000 gpu@1c00000 remoteproc@a204000; do
    test "$(fdtget "$out/COMPILE-ONLY.dtb" "/soc@0/$address" status)" = disabled
    printf 'Verified disabled: %s\n' "$address"
done
test "$(fdtget -t x "$out/COMPILE-ONLY.dtb" /soc@0/i2c@78b7000/touchscreen@5d reg)" = 5d
# Never publish a binary that could be mistaken for an installable image.
rm "$out/COMPILE-ONLY.dtb" "$out/board.preprocessed.dts"
printf '%s\n' 'DTC and disabled-node checks passed. Not a boot image. Do not flash.' | tee "$out/result.txt"
