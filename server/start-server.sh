#!/bin/bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo "Linux baseline (before starting Home Assistant):"
free -m
df -h /
ready=0
for i in $(seq 1 90); do
    if docker info >/dev/null 2>&1; then ready=1; break; fi
    sleep 2
done
test "$ready" -eq 1
if ! docker image inspect tinyhome-ha:test >/dev/null 2>&1; then
    gzip -dc /root/ha-image.tar.gz | docker load
    rm /root/ha-image.tar.gz
fi
test "$(docker image inspect --format '{{.Architecture}}' tinyhome-ha:test)" = arm64
if ! docker container inspect tinyhome-ha >/dev/null 2>&1; then
    docker create --name tinyhome-ha --network host --restart unless-stopped \
        --memory=3g --mount type=bind,source=/var/lib/tinyhome/config,target=/config \
        -e TZ=Europe/Copenhagen tinyhome-ha:test
fi
docker start tinyhome-ha
echo "Home Assistant container started"
