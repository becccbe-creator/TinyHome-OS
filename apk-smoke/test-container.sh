#!/usr/bin/env bash
set -euo pipefail
apk="$1"
out="$(pwd)/android-test-output"
mkdir -p "$out"
exec > >(tee "$out/test.log") 2>&1
test "$(uname -m)" = aarch64
uname -a
sudo apt-get update
sudo apt-get install -y adb
if ! grep -qw binder /proc/filesystems; then
    sudo modprobe binder_linux devices=binder,hwbinder,vndbinder || {
        sudo apt-get install -y "linux-modules-extra-$(uname -r)" &&
        sudo modprobe binder_linux devices=binder,hwbinder,vndbinder
    }
fi
grep -w binder /proc/filesystems
image=redroid/redroid:12.0.0_64only-latest
docker pull --platform linux/arm64 "$image"
digest="$(docker image inspect --format '{{index .RepoDigests 0}}' "$image")"
test -n "$digest"
docker image inspect --format '{{.Architecture}} {{index .RepoDigests 0}}' "$image" | tee "$out/image.txt"
test "$(docker image inspect --format '{{.Architecture}}' "$image")" = arm64
cleanup() {
    docker logs tinyhome-android > "$out/container.log" 2>&1 || true
    adb -s 127.0.0.1:5555 logcat -d > "$out/logcat.txt" 2>&1 || true
    adb disconnect 127.0.0.1:5555 || true
    docker rm -f tinyhome-android >/dev/null 2>&1 || true
}
trap cleanup EXIT
# Privileged vendor container runs only inside the disposable CI VM. No external ADB exposure.
docker run -d --name tinyhome-android --privileged --memory=4g \
    -p 127.0.0.1:5555:5555 "$digest" \
    androidboot.use_memfd=true androidboot.redroid_gpu_mode=guest
adb start-server
ready=0
for attempt in $(seq 1 90); do
    timeout 10 adb connect 127.0.0.1:5555 || true
    if [[ "$(timeout 10 adb -s 127.0.0.1:5555 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then
        ready=1
        break
    fi
    sleep 5
done
test "$ready" -eq 1
echo 'PASS Android boot completed'
adb -s 127.0.0.1:5555 shell getprop ro.product.cpu.abi | tr -d '\r' | grep -Fx arm64-v8a
adb -s 127.0.0.1:5555 shell getprop ro.build.version.release | tee "$out/android-version.txt"
adb -s 127.0.0.1:5555 install -r "$apk" | tee "$out/install.txt"
grep -Fx Success "$out/install.txt"
adb -s 127.0.0.1:5555 shell pm path org.tinyhome.smoke | grep '^package:'
adb -s 127.0.0.1:5555 logcat -c
adb -s 127.0.0.1:5555 shell am start -W -n org.tinyhome.smoke/.MainActivity | tee "$out/activity.txt"
grep -F 'Status: ok' "$out/activity.txt"
sleep 2
adb -s 127.0.0.1:5555 logcat -d -s TinyHomeSmoke:I | tee "$out/app-log.txt"
grep -F ACTIVITY_STARTED "$out/app-log.txt"
printf '%s\n' 'PASS: original APK installed and Activity executed in ARM64 Android container.' | tee "$out/result.txt"
