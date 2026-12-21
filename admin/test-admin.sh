#!/bin/sh
set -eu
cd "$(dirname "$0")"
sh -n tinyhome
# Guard against unexpected apk execution, even when it is on PATH.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
printf '%s\n' '#!/bin/sh' 'touch "$TINYHOME_TEST_APK_CALLED"; exit 99' > "$tmp/apk"
chmod +x "$tmp/apk"
export TINYHOME_TEST_APK_CALLED="$tmp/called"
export PATH="$tmp:$PATH"
expect() {
    wanted_rc="$1"; wanted_text="$2"; shift 2
    rc=0
    out="$(sh tinyhome "$@" 2>&1)" || rc=$?
    [ "$rc" -eq "$wanted_rc" ]
    printf '%s\n' "$out" | grep -F "$wanted_text" >/dev/null
}
expect 0 'planning-only' status
expect 0 'apk detected' status
expect 0 'PLAN ONLY: apk update' plan update
expect 0 'PLAN ONLY: apk add ca-certificates iproute2' plan install network-tools
expect 0 'PLAN ONLY: apk add openssh' plan install ssh
expect 3 'BLOCKED:' plan install gui
expect 3 'BLOCKED:' plan install drivers
expect 3 'BLOCKED:' plan upgrade
expect 3 'BLOCKED:' plan kernel-update
expect 3 'BLOCKED:' plan rollback
expect 3 'BLOCKED:' plan backup
expect 2 'tinyhome status' plan install 'ssh; touch /tmp/unwanted'
expect 2 'tinyhome status' install ssh
expect 2 'tinyhome status' plan update unexpected
test ! -e "$TINYHOME_TEST_APK_CALLED"
echo 'PASS: 14 command cases; no apk execution'
