#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="$1"
out="$root/compat-output"
mkdir -p "$out"
test "$(git -C "$src" rev-parse HEAD)" = "9e921a3c1eeba9c9826824c8aad6b288227c2682"
export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
cd "$src"
make defconfig
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    symbol="${line#CONFIG_}"
    scripts/config --enable "${symbol%=y}"
done < "$root/compat/android-candidate.config"
make olddefconfig
cp .config "$out/resolved-kernel-config.txt"
failed=0
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    if grep -Fxq "$line" .config; then
        printf 'PASS %s\n' "$line"
    else
        printf 'FAIL %s\n' "$line"
        failed=1
    fi
done < "$root/compat/android-candidate.config" | tee "$out/config-check.txt"
# A pipeline runs the loop in a subshell: check the resulting report explicitly.
if grep -q '^FAIL ' "$out/config-check.txt"; then exit 1; fi
grep -q '^PASS ' "$out/config-check.txt"
printf '%s\n' 'Kconfig prerequisites resolved; no kernel or Android image built.' | tee "$out/result.txt"
