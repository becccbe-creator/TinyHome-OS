#!/bin/sh
# Read-only diagnostic. Does not install software or change kernel settings.
set -eu
printf 'Architecture: %s\n' "$(uname -m)"
printf 'Kernel: %s\n' "$(uname -r)"
for path in /dev/binder /dev/hwbinder /dev/vndbinder /dev/binderfs /dev/ashmem /dev/net/tun; do
  if [ -e "$path" ]; then printf '%s: visible\n' "$path"; else printf '%s: not visible (not proof of absence)\n' "$path"; fi
done
if [ -r /proc/config.gz ]; then
  printf 'Relevant kernel configuration:\n'
  zcat /proc/config.gz | grep -E '^(CONFIG_(ANDROID_BINDER_IPC|ANDROID_BINDERFS|ANDROID_BINDER_DEVICES|ASHMEM|MEMFD_CREATE|NAMESPACES|NET_NS|PID_NS|USER_NS|CGROUPS|OVERLAY_FS|TUN|SECCOMP)=|# CONFIG_(ANDROID_BINDER_IPC|ANDROID_BINDERFS|ASHMEM|MEMFD_CREATE|NAMESPACES|NET_NS|PID_NS|USER_NS|CGROUPS|OVERLAY_FS|TUN|SECCOMP) is not set)' || true
else
  printf 'Kernel configuration unavailable in /proc/config.gz; status unknown.\n'
fi
printf 'Diagnostic only: APK compatibility requires actual Android runtime and app tests.\n'
