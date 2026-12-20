#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'sudo rm -rf "$work"' EXIT
test "$(uname -m)" = aarch64
src="$work/linux"
git init "$src"
git -C "$src" remote add origin https://github.com/msm8953-mainline/linux.git
git -C "$src" fetch --no-tags --depth=1 origin 9e921a3c1eeba9c9826824c8aad6b288227c2682
git -C "$src" checkout --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = 9e921a3c1eeba9c9826824c8aad6b288227c2682
cd "$src"
export ARCH=arm64
make defconfig
scripts/config --disable MODULES --disable DEBUG_INFO --enable DEBUG_INFO_NONE
scripts/config --disable ANDROID_BINDER_IPC --disable ANDROID_BINDERFS
for symbol in BLK_DEV_INITRD BINFMT_ELF PRINTK TTY SERIAL_AMBA_PL011 SERIAL_AMBA_PL011_CONSOLE PROC_FS SYSFS DEVTMPFS DEVTMPFS_MOUNT VIRTIO VIRTIO_BLK VIRTIO_MMIO VIRTIO_PCI EXT4_FS OVERLAY_FS SYSVIPC POSIX_MQUEUE FHANDLE MEMCG CPUSETS CGROUP_SCHED CGROUP_CPUACCT CGROUP_BPF BPF_SYSCALL BPF_JIT BLK_CGROUP PSI EPOLL INOTIFY_USER SIGNALFD TIMERFD KEYS SECURITY SECURITYFS INET IPV6 UNIX PACKET IP_MULTICAST DUMMY NETFILTER BRIDGE VETH NAMESPACES UTS_NS IPC_NS USER_NS PID_NS NET_NS SECCOMP SECCOMP_FILTER; do
    scripts/config --enable "$symbol"
done
make olddefconfig
for symbol in VIRTIO_BLK EXT4_FS OVERLAY_FS MEMCG CGROUP_BPF PSI NET_NS SECCOMP_FILTER DUMMY IP_MULTICAST; do
    grep -Fx "CONFIG_$symbol=y" .config
done
if grep -Eq '^CONFIG_ANDROID_BINDER(_IPC|FS|_FS)=y' .config; then echo 'Unexpected Android binder support'; exit 1; fi
make -j"$(nproc)" Image
cp arch/arm64/boot/Image "$work/Image"
cd "$root"
rm -rf "$src"
df -h "$work"

# Disposable Debian ARM64 boot filesystem; never use production data.
guest="$work/rootfs"
sudo debootstrap --arch=arm64 --variant=minbase \
    --include=systemd-sysv,udev,docker.io,ca-certificates,iproute2,kmod,dbus,procps,curl \
    bookworm "$guest" https://deb.debian.org/debian
sudo install -m 755 "$root/server/start-server.sh" "$guest/usr/local/sbin/tinyhome-start"
sudo install -m 755 "$root/server/test-server.sh" "$guest/usr/local/sbin/tinyhome-test"
sudo install -d -m 700 "$guest/var/lib/tinyhome/config"
sudo install -m 600 "$root/server/configuration.yaml" "$guest/var/lib/tinyhome/config/configuration.yaml"
sudo systemctl --root="$guest" mask docker.service docker.socket
sudo tee "$guest/etc/systemd/system/tinyhome-docker.service" >/dev/null <<'UNIT'
[Unit]
Description=TinyHome container engine (isolated CI guest)
After=local-fs.target
[Service]
Type=simple
# A private guest-only interface enables IPv4 multicast without a QEMU NIC.
ExecStartPre=/bin/sh -c 'ip link show ci0 >/dev/null 2>&1 || ip link add ci0 type dummy'
ExecStartPre=/sbin/ip link set ci0 multicast on up
ExecStartPre=/sbin/ip address replace 192.0.2.2/24 dev ci0
ExecStartPre=/sbin/ip route replace default dev ci0
ExecStart=/usr/sbin/dockerd --iptables=false --ip6tables=false --bridge=none --ip-forward=false --ip-masq=false --storage-driver=overlay2
Restart=on-failure
StandardOutput=journal
StandardError=journal
[Install]
WantedBy=multi-user.target
UNIT
# Debian may install dockerd under /usr/bin rather than /usr/sbin.
if ! sudo test -x "$guest/usr/sbin/dockerd"; then
    sudo test -x "$guest/usr/bin/dockerd"
    sudo sed -i 's|/usr/sbin/dockerd|/usr/bin/dockerd|' "$guest/etc/systemd/system/tinyhome-docker.service"
fi
sudo tee "$guest/etc/systemd/system/tinyhome-server.service" >/dev/null <<'UNIT'
[Unit]
Description=TinyHome Home Assistant startup
Requires=tinyhome-docker.service
After=tinyhome-docker.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/tinyhome-start
RemainAfterExit=yes
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=20min
[Install]
WantedBy=multi-user.target
UNIT
sudo tee "$guest/etc/systemd/system/tinyhome-test.service" >/dev/null <<'UNIT'
[Unit]
Description=TinyHome offline server validation
Wants=tinyhome-server.service
After=tinyhome-server.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/tinyhome-test
StandardOutput=journal+console
StandardError=journal+console
TimeoutStartSec=40min
[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl --root="$guest" enable tinyhome-server.service tinyhome-test.service
printf 'tinyhome-ci\n' | sudo tee "$guest/etc/hostname" >/dev/null

# Same HA version as the existing backup; no connection to that server.
image="ghcr.io/home-assistant/home-assistant:2026.12.2"
docker pull --platform linux/arm64 "$image"
test "$(docker image inspect --format '{{.Architecture}}' "$image")" = arm64
docker image inspect --format '{{json .RepoDigests}}' "$image"
docker tag "$image" tinyhome-ha:test
docker save tinyhome-ha:test | gzip -1 | sudo tee "$guest/root/ha-image.tar.gz" >/dev/null
docker image rm tinyhome-ha:test "$image" || true
# Sparse file; sized for the expanded container plus data.
truncate -s 14G "$work/disk.ext4"
sudo mkfs.ext4 -q -F -d "$guest" "$work/disk.ext4"
sudo rm -rf "$guest"
df -h "$work"
accel=(-accel tcg,thread=multi -cpu max)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then accel=(-accel kvm -cpu host); fi
printf 'QEMU options: %s\n' "${accel[*]}"
set +e
timeout 60m qemu-system-aarch64 -machine virt "${accel[@]}" -smp 4 -m 4096 \
    -nographic -no-reboot -nic none -kernel "$work/Image" \
    -drive "file=$work/disk.ext4,format=raw,if=virtio" \
    -append "console=ttyAMA0 root=/dev/vda rw rootwait panic=1 psi=1" 2>&1 | tee "$work/guest.log"
status=${PIPESTATUS[0]}
set -e
echo "QEMU exit status: $status"
test "$status" -eq 0
grep -F TINYHOME_010_PASS "$work/guest.log"
! grep -F TINYHOME_010_FAIL "$work/guest.log"
