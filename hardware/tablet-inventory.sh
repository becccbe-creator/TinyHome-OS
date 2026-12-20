#!/system/bin/sh
# Read-only diagnostic for the existing Android installation. No root required.
# No serials, MAC addresses, credentials, Wi-Fi names, user files or raw partitions.
if ! command -v getprop >/dev/null 2>&1; then
    echo "Run on the actual Android tablet, not the phone or CI host."
    exit 2
fi
model="$(getprop ro.product.model)"
case "$model" in
    *TB-X704F*|*tb-x704f*) ;;
    *) printf 'Unexpected model: %s\n' "$model"; exit 2 ;;
esac
for key in ro.product.model ro.product.device ro.product.board ro.board.platform ro.hardware ro.product.cpu.abi ro.build.version.release ro.boot.verifiedbootstate ro.boot.flash.locked; do
    printf '%s=%s\n' "$key" "$(getprop "$key")"
done
printf 'Kernel: '; uname -r
printf 'Architecture: '; uname -m
grep '^MemTotal:' /proc/meminfo 2>/dev/null || true
for f in /proc/device-tree/model /proc/device-tree/compatible; do
    if [ -r "$f" ]; then
        printf '%s:\n' "$f"
        tr '\000' '\n' < "$f"
    else
        printf '%s: unavailable without additional permissions\n' "$f"
    fi
done
printf '\nStorage partition labels (names only):\n'
for folder in /dev/block/bootdevice/by-name /dev/block/by-name; do
    if [ -d "$folder" ] && [ -r "$folder" ]; then
        ls -1 "$folder" 2>/dev/null
        break
    fi
done
printf '\nRead-only inventory finished. No changes were made.\n'
