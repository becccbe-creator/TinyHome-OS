#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="$1"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
out="$root/runtime-output"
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

# Generic virtual machine only: no board DTB or boot partition image.
for symbol in BLK_DEV_INITRD RD_GZIP BINFMT_ELF PRINTK TTY SERIAL_AMBA_PL011 SERIAL_AMBA_PL011_CONSOLE PROC_FS; do
    scripts/config --enable "$symbol"
done
scripts/config --disable DEBUG_INFO --enable DEBUG_INFO_NONE
make olddefconfig
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    grep -Fx "$line" .config
done < "$root/compat/android-candidate.config"

make -j"$(nproc)" Image 2>&1 | tee "$out/kernel-build.log"
make headers_install INSTALL_HDR_PATH="$work/headers"
mkdir -p "$work/initramfs"/{dev,proc,binderfs}
aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra \
    -I "$work/headers/include" "$root/runtime/binder-smoke.c" \
    -o "$work/initramfs/init"
sudo mknod -m 600 "$work/initramfs/dev/console" c 5 1
(cd "$work/initramfs"; find . -print0 | cpio --null -o -H newc --owner=0:0) | gzip > "$work/initramfs.cpio.gz"
set +e
timeout 240s qemu-system-aarch64 -machine virt -cpu cortex-a53 -smp 2 -m 1024 \
    -nographic -no-reboot -kernel arch/arm64/boot/Image \
    -initrd "$work/initramfs.cpio.gz" \
    -append "console=ttyAMA0 rdinit=/init panic=1" 2>&1 | tee "$out/runtime.log"
qemu_status=${PIPESTATUS[0]}
set -e
printf 'QEMU exit status: %s\n' "$qemu_status" | tee "$out/result.txt"
test "$qemu_status" -eq 0
grep -q '^TINYHOME_RUNTIME_PASS' "$out/runtime.log"
! grep -q '^TINYHOME_RUNTIME_FAIL' "$out/runtime.log"
printf '%s\n' 'Virtual Binder/memfd smoke test passed; not an APK or tablet test.' | tee -a "$out/result.txt"
