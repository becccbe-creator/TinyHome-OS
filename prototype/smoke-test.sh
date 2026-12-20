#!/bin/sh
set -eu
test "$(uname -m)" = aarch64
test -r /etc/alpine-release
test -x /usr/local/bin/tinyhome-inspect-android
printf 'TinyHome OS 0.1 ARM64 userspace smoke test\n'
printf 'Alpine: %s\n' "$(cat /etc/alpine-release)"
/usr/local/bin/tinyhome-inspect-android
printf 'PASS: userspace smoke test (not a device boot or APK test)\n'
