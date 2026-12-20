#!/bin/bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
finish() {
    rc=$?
    trap - EXIT
    if [ "$rc" -ne 0 ]; then
        echo "TINYHOME_010_FAIL (exit $rc)"
        journalctl -u tinyhome-server -u tinyhome-docker --no-pager -n 100 || true
        docker logs --tail 120 tinyhome-ha || true
    fi
    docker stop -t 45 tinyhome-ha || true
    sync
    /sbin/poweroff -f
}
trap finish EXIT
echo "TinyHome OS 0.10 Linux server validation"
uname -a
test "$(uname -m)" = aarch64
if grep -w binder /proc/filesystems; then echo 'Unexpected Android binder filesystem'; exit 1; fi
systemctl is-enabled tinyhome-server.service
systemctl is-active tinyhome-server.service
test "$(docker inspect --format '{{.HostConfig.RestartPolicy.Name}}' tinyhome-ha)" = unless-stopped
wait_http() {
    local deadline=$((SECONDS + 900)) status
    while (( SECONDS < deadline )); do
        status=$(curl --noproxy '*' -sS -L --max-redirs 5 --max-time 8 -o /tmp/ha-index.html -w '%{http_code}' http://127.0.0.1:8123/ || true)
        if [[ "$status" == 200 ]]; then
            grep -Ei 'home assistant|home-assistant' /tmp/ha-index.html >/dev/null && return 0
        fi
        printf 'Waiting for HA frontend: HTTP %s\n' "$status"
        sleep 10
    done
    echo "Home Assistant failed HTTP readiness check"
    return 1
}
ip -brief address show ci0
ip route show
wait_http
echo 'PASS Home Assistant frontend HTTP 200'
status=$(curl --noproxy '*' -s --max-time 10 -o /dev/null -w '%{http_code}' http://127.0.0.1:8123/api/)
test "$status" = 401
echo 'PASS API requires authentication'
docker exec tinyhome-ha python -m homeassistant --version | tee /tmp/ha-version.txt
grep -Fx '2026.12.2' /tmp/ha-version.txt
echo 'Server resource measurements (virtual guest, synthetic configuration):'
free -m
df -h /
docker stats --no-stream tinyhome-ha
docker inspect --format 'Memory limit: {{.HostConfig.Memory}} bytes' tinyhome-ha
echo 'tinyhome-persistence-check' > /var/lib/tinyhome/config/ci-marker
docker restart -t 60 tinyhome-ha
wait_http
docker exec tinyhome-ha cat /config/ci-marker | grep -Fx tinyhome-persistence-check
echo 'PASS controlled restart and persistent volume'
sleep 15
test "$(docker inspect --format '{{.State.Running}}' tinyhome-ha)" = true
echo 'TINYHOME_010_PASS'
