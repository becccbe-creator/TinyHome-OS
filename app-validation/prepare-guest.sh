#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'sudo rm -rf "$work"' EXIT
out="$root/app-validation-output"
mkdir -p "$out"
test "$(uname -m)" = aarch64
src="$work/linux"
git init "$src"
git -C "$src" remote add origin https://github.com/msm8953-mainline/linux.git
git -C "$src" fetch --no-tags --depth=1 origin 9e921a3c1eeba9c9826824c8aad6b288227c2682
git -C "$src" checkout --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "9e921a3c1eeba9c9826824c8aad6b288227c2682"
cd "$src"
export ARCH=arm64
make defconfig
# Build a virtual guest kernel only; avoid building thousands of unused modules.
scripts/config --disable MODULES --disable DEBUG_INFO --enable DEBUG_INFO_NONE
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    symbol="${line#CONFIG_}"
    scripts/config --enable "${symbol%=y}"
done < "$root/compat/android-candidate.config"
for symbol in BLK_DEV_INITRD BINFMT_ELF PRINTK TTY SERIAL_AMBA_PL011 SERIAL_AMBA_PL011_CONSOLE PROC_FS SYSFS DEVTMPFS DEVTMPFS_MOUNT VIRTIO VIRTIO_BLK VIRTIO_MMIO VIRTIO_PCI EXT4_FS OVERLAY_FS SYSVIPC POSIX_MQUEUE FHANDLE MEMCG CPUSETS CGROUP_SCHED CGROUP_CPUACCT CGROUP_BPF BPF_SYSCALL BPF_JIT BLK_CGROUP PSI EPOLL INOTIFY_USER SIGNALFD TIMERFD KEYS SECURITY SECURITYFS INET IPV6 UNIX PACKET NETFILTER BRIDGE VETH; do
    scripts/config --enable "$symbol"
done
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    symbol="${line#CONFIG_}"
    scripts/config --enable "${symbol%=y}"
done < "$root/support/netd-candidate.config"
make olddefconfig
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    grep -Fx "$line" .config
done < "$root/support/netd-candidate.config"
while IFS= read -r line; do
    [[ "$line" == CONFIG_*=y ]] || continue
    grep -Fx "$line" .config
done < "$root/compat/android-candidate.config"
for symbol in VIRTIO_BLK EXT4_FS OVERLAY_FS MEMCG CGROUP_BPF PSI; do
    grep -Fx "CONFIG_$symbol=y" .config
done
cp .config "$out/kernel-config.txt"
make -j"$(nproc)" Image 2>&1 | tee "$out/kernel-build.log"
cp arch/arm64/boot/Image "$work/Image"
cd "$root"
rm -rf "$src"
df -h "$work"

# Prepare a disposable, offline Debian ARM64 guest with no host secrets.
guest="$work/rootfs"
sudo debootstrap --arch=arm64 --variant=minbase \
    --include=systemd-sysv,udev,docker.io,ca-certificates,iproute2,kmod,dbus,procps \
    bookworm "$guest" https://deb.debian.org/debian
sudo install -m 755 "$root/app-validation/guest-test.sh" "$guest/usr/local/sbin/tinyhome-test"
sudo install -m 644 "$root/apk-output/tinyhome-smoke.apk" "$guest/root/tinyhome-smoke.apk"
# Only local, explicitly supplied test APKs are copied to the disposable guest.
test -s "$root/apk-output/app-tests.tsv"
sudo install -d -m 700 "$guest/root/app-tests"
sudo install -m 600 "$root/apk-output/app-tests.tsv" "$guest/root/app-tests/app-tests.tsv"
while IFS=$'\t' read -r name package activity extra; do
    [[ "$name" =~ ^app-[0-9]+\.apk$ ]]
    [[ "$package" =~ ^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$ ]]
    [[ "$activity" =~ ^[A-Za-z0-9_.$]+$ ]]
    test -z "$extra"
    sudo install -m 600 "$root/apk-output/$name" "$guest/root/app-tests/$name"
done < "$root/apk-output/app-tests.tsv"
sudo systemctl --root="$guest" mask docker.service docker.socket
sudo tee "$guest/etc/systemd/system/tinyhome-test.service" >/dev/null <<'UNIT'
[Unit]
Description=TinyHome integrated Android test (disposable guest)
After=local-fs.target systemd-udev-settle.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/tinyhome-test
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=40min
[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl --root="$guest" enable tinyhome-test.service
printf 'tinyhome-virtual\n' | sudo tee "$guest/etc/hostname" >/dev/null

image="redroid/redroid@sha256:a6c464bbedcf1dcb67dbf91f329fbb19bee5b50631f0ca6bda6ed7c41b0e64e2"
docker pull --platform linux/arm64 "$image"
test "$(docker image inspect --format '{{.Architecture}}' "$image")" = arm64
docker tag "$image" tinyhome-test-android:0.8
printf '%s\n' "$image" > "$out/image-digest.txt"
docker save tinyhome-test-android:0.8 | gzip | sudo tee "$guest/root/android-image.tar.gz" >/dev/null
docker image rm tinyhome-test-android:0.8 "$image" || true

truncate -s 10G "$work/disk.ext4"
sudo mkfs.ext4 -q -F -d "$guest" "$work/disk.ext4"
sudo rm -rf "$guest"
df -h "$work"
accel=(-accel tcg,thread=multi -cpu max)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
    accel=(-accel kvm -cpu host)
fi
printf 'QEMU options: %s\n' "${accel[*]}" | tee "$out/qemu-mode.txt"
set +e
timeout 35m qemu-system-aarch64 -machine virt "${accel[@]}" -smp 4 -m 4096 \
    -nographic -no-reboot -nic none -kernel "$work/Image" \
    -drive "file=$work/disk.ext4,format=raw,if=virtio" \
    -append "console=ttyAMA0 root=/dev/vda rw rootwait panic=1 psi=1" 2>&1 | tee "$out/guest.log"
status=${PIPESTATUS[0]}
set -e
echo "QEMU exit status: $status" | tee "$out/result.txt"
test "$status" -eq 0
grep -F TINYHOME_09_PASS "$out/guest.log"
! grep -F TINYHOME_09_FAIL "$out/guest.log"
echo 'PASS: integrated ARM64 kernel + Android + supplied APK launch tests (virtual machine only)' | tee -a "$out/result.txt"
