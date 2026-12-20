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
# A slow software-emulated ARM64 guest may exceed Android's fixed am start -W
# deadline. Ask Android to launch, then wait for actual foreground/first-frame
# evidence. Require both versions to pass independently.
android() { timeout 25 docker exec tinyhome-android "$@"; }
foreground() {
    android /system/bin/dumpsys activity activities > /tmp/activities.txt &&
        grep -E 'mResumedActivity|topResumedActivity' /tmp/activities.txt | grep -F "$package/"
}
test_app() {
    docker cp "/root/app-tests/$name" "tinyhome-android:/data/local/tmp/$name" || return 1
    android /system/bin/pm uninstall "$package" >/dev/null 2>&1 || true
    timeout 180 docker exec tinyhome-android /system/bin/pm install "/data/local/tmp/$name" | tee /tmp/install.txt || return 1
    grep -Fx Success /tmp/install.txt || return 1
    android /system/bin/pm path "$package" | grep '^package:' || return 1
    android /system/bin/logcat -b all -c || return 1
    timeout 60 docker exec tinyhome-android /system/bin/am start -n "$package/$activity" | tee /tmp/activity.txt || return 1
    grep -F 'Starting: Intent' /tmp/activity.txt || return 1
    local deadline=$((SECONDS + 180)) pid current_pid
    while (( SECONDS < deadline )); do
        pid=$(android /system/bin/pidof "$package" 2>/dev/null) || { sleep 5; continue; }
        if foreground && android /system/bin/logcat -d -s ActivityTaskManager:I ActivityManager:I > /tmp/launch.txt &&
            grep -F "Displayed $package/" /tmp/launch.txt; then
            echo "First-frame and foreground evidence for $name; PID $pid"
            sleep 10
            current_pid=$(android /system/bin/pidof "$package") || return 1
            test "$pid" = "$current_pid" || return 1
            foreground || return 1
            echo "PASS: $name installed, displayed, and stayed resumed for 10 seconds"
            return 0
        fi
        sleep 5
    done
    echo "FAIL: $name did not produce confirmed foreground and first-frame evidence within 180 seconds"
    return 1
}
count=0
failures=0
while IFS=$'\t' read -r name package activity; do
    [[ "$name" =~ ^app-[0-9]+\.apk$ ]]
    echo "Testing $name"
    if test_app; then
        count=$((count + 1))
    else
        failures=$((failures + 1))
        echo "FAIL: $name"
        android /system/bin/logcat -b crash -d || true
        android /system/bin/logcat -d -s ActivityTaskManager:I ActivityManager:I AndroidRuntime:E | tail -n 100 || true
        android /system/bin/dumpsys activity activities | grep -E 'ResumedActivity|topResumedActivity|mLastPausedActivity' || true
    fi
    android /system/bin/am force-stop "$package" || true
    timeout 60 docker exec tinyhome-android /system/bin/pm uninstall "$package" || true
done < /root/app-tests/app-tests.tsv
echo "Validated $count supplied APK(s); failures: $failures"
test "$count" -gt 0
test "$failures" -eq 0
echo 'TINYHOME_09_PASS'
