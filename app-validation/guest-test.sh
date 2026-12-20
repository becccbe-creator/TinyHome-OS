#!/bin/bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
finish() {
    rc=$?
    trap - EXIT
    if [ "$rc" -ne 0 ]; then
        echo "TINYHOME_09_FAIL (exit $rc)"
        tail -n 100 /var/log/tinyhome-docker.log || true
        docker logs --tail 100 tinyhome-android || true
        echo 'Android diagnostics (netd, zygote, BPF, iptables):'
        timeout 30 docker exec tinyhome-android /system/bin/logcat -b all -d 2>&1 | grep -Ei 'netd|iptables|bpf|zygote|fatal|cgroup|avc:' | tail -n 180 || true
        timeout 10 docker exec tinyhome-android /system/bin/getprop || true
    fi
    docker rm -f tinyhome-android >/dev/null 2>&1 || true
    sync
    /sbin/poweroff -f
}
trap finish EXIT
echo 'TinyHome integrated guest test'
uname -a
cat /proc/meminfo | head -n 3
test "$(uname -m)" = aarch64
grep -w binder /proc/filesystems
echo 'Guest legacy netfilter smoke checks:'
for cmd in iptables-legacy ip6tables-legacy; do
    for table in filter nat mangle raw; do
        "$cmd" -t "$table" -S || { echo "FAIL $cmd $table"; exit 1; }
    done
done
echo 'PASS legacy netfilter tables'
# This guest has no external NIC. Import the verified image from disk.
dockerd --iptables=false --ip6tables=false --bridge=none --ip-forward=false --ip-masq=false \
    --storage-driver=overlay2 > /var/log/tinyhome-docker.log 2>&1 &
ready=0
for i in $(seq 1 60); do
    if docker info >/dev/null 2>&1; then ready=1; break; fi
    sleep 2
done
test "$ready" -eq 1
gzip -dc /root/android-image.tar.gz | docker load
rm /root/android-image.tar.gz
test "$(docker image inspect --format '{{.Architecture}}' tinyhome-test-android:0.8)" = arm64
docker run -d --name tinyhome-android --privileged --network none --memory=3g \
    tinyhome-test-android:0.8 androidboot.use_memfd=true androidboot.redroid_gpu_mode=guest
ready=0
for i in $(seq 1 120); do
    if [[ "$(timeout 10 docker exec tinyhome-android /system/bin/getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == 1 ]]; then ready=1; break; fi
    sleep 5
done
test "$ready" -eq 1
echo 'PASS Android booted on TinyHome kernel'
docker exec tinyhome-android /system/bin/getprop ro.product.cpu.abi | tr -d '\r' | grep -Fx arm64-v8a
docker cp /root/tinyhome-smoke.apk tinyhome-android:/data/local/tmp/tinyhome-smoke.apk
docker exec tinyhome-android /system/bin/pm install -r /data/local/tmp/tinyhome-smoke.apk | tee /tmp/install.txt
grep -Fx Success /tmp/install.txt
docker exec tinyhome-android /system/bin/pm path org.tinyhome.smoke | grep '^package:'
docker exec tinyhome-android /system/bin/logcat -c
docker exec tinyhome-android /system/bin/am start -W -n org.tinyhome.smoke/.MainActivity | tee /tmp/activity.txt
grep -F 'Status: ok' /tmp/activity.txt
sleep 3
docker exec tinyhome-android /system/bin/logcat -d -s TinyHomeSmoke:I | tee /tmp/app.txt
grep -F ACTIVITY_STARTED /tmp/app.txt
echo 'PASS baseline smoke APK'
# Test each supplied APK independently, without a network or existing app data.
count=0
while IFS=$'\t' read -r name package activity; do
    [[ "$name" =~ ^app-[0-9]+\.apk$ ]]
    docker cp "/root/app-tests/$name" "tinyhome-android:/data/local/tmp/$name"
    docker exec tinyhome-android /system/bin/pm uninstall "$package" >/dev/null 2>&1 || true
    docker exec tinyhome-android /system/bin/pm install "/data/local/tmp/$name" | tee /tmp/install.txt
    grep -Fx Success /tmp/install.txt
    docker exec tinyhome-android /system/bin/pm path "$package" | grep '^package:'
    docker exec tinyhome-android /system/bin/am start -W -n "$package/$activity" | tee /tmp/activity.txt
    grep -F 'Status: ok' /tmp/activity.txt
    sleep 10
    docker exec tinyhome-android /system/bin/pidof "$package"
    docker exec tinyhome-android /system/bin/dumpsys activity activities > /tmp/activities.txt
    grep -E 'mResumedActivity|topResumedActivity' /tmp/activities.txt | grep -F "$package/"
    echo "PASS: $name installed, launched and remained resumed for 10 seconds"
    docker exec tinyhome-android /system/bin/am force-stop "$package"
    docker exec tinyhome-android /system/bin/pm uninstall "$package" | grep -Fx Success
    count=$((count + 1))
done < /root/app-tests/app-tests.tsv
test "$count" -gt 0
echo "Validated $count supplied APK(s)"
echo 'TINYHOME_09_PASS'
