#!/usr/bin/env bash
# Build and boot on a disposable ARM64 Linux CI host only.
set -euo pipefail
test "$(uname -m)" = aarch64
mkdir -p out
out="$(realpath out)"
root="$(mktemp -d)"
cid=""
cleanup() {
  if [[ -n "$cid" ]]; then docker rm -f "$cid" >/dev/null || true; fi
  sudo rm -rf "$root"
}
trap cleanup EXIT
docker build --pull -f prototype/Dockerfile -t tinyhome-os:0.1 .
cid="$(docker create tinyhome-os:0.1)"
docker export "$cid" | sudo tar -xf - -C "$root"
docker rm "$cid" >/dev/null
cid=""
docker run --rm -v "$out:/out" alpine:3.25 sh -ec '
  apk add --no-cache linux-virt
  cp /boot/vmlinuz-virt /out/vmlinuz-virt
  if [ -f /boot/config-virt ]; then cp /boot/config-virt /out/config-virt; fi
'
sudo install -m 0755 vm/init "$root/init"
sudo mkdir -p "$root"/{dev,proc,sys}
if [[ ! -e "$root/dev/console" ]]; then sudo mknod -m 600 "$root/dev/console" c 5 1; fi
if [[ ! -e "$root/dev/null" ]]; then sudo mknod -m 666 "$root/dev/null" c 1 3; fi
(cd "$root"; sudo find . -print0 | sudo cpio --null -o -H newc 2>/dev/null | gzip -n > "$out/initramfs.cpio.gz")
# TCG avoids requiring KVM access on the public runner.
timeout 120 qemu-system-aarch64 -machine virt,accel=tcg -cpu cortex-a53 -smp 2 -m 512 -nographic -no-reboot -nic none \
  -kernel "$out/vmlinuz-virt" -initrd "$out/initramfs.cpio.gz" \
  -append 'console=ttyAMA0 rdinit=/init panic=-1' 2>&1 | tee "$out/qemu-serial.log"
grep -q '^TINYHOME_VM_BOOT_PASS' "$out/qemu-serial.log"
(cd "$out"; sha256sum vmlinuz-virt initramfs.cpio.gz > SHA256SUMS)
