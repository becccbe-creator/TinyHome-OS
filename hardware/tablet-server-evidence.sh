#!/system/bin/sh
# Read-only evidence collector for the existing TB-X704F Android installation.
# No root, device writes, firmware reads, network requests or identity secrets.
set -u
export LC_ALL=C
root=
if [ "$#" -eq 2 ] && [ "$1" = "--fixture" ]; then
    root=$2
    [ -n "$root" ] && [ -d "$root" ] || exit 2
    model=$(cat "$root/model" 2>/dev/null) || exit 2
    mode=FIXTURE
elif [ "$#" -eq 0 ]; then
    command -v getprop >/dev/null 2>&1 || { echo 'Run on the actual Android tablet'; exit 2; }
    model=$(getprop ro.product.model)
    mode=LIVE
else
    echo 'Usage: sh tablet-server-evidence.sh'; exit 2
fi
case "$model" in
    TB-X704F|tb-x704f) ;;
    *) echo 'Wrong or unverified tablet model'; exit 2 ;;
esac
printf 'TINYHOME_TABLET_EVIDENCE_V1 mode=%s model=TB-X704F\n' "$mode"

# Only fixed properties; values are bounded and validated. Never dump uevent,
# MAC/SSID, serial, CID, calibration data, raw partitions or kernel logs.
emit() {
    label=$1 value=$2
    if [ -n "$value" ] && [ "${#value}" -le 160 ] &&
       [ "$(printf '%s' "$value" | tr -d 'A-Za-z0-9_.,:+ /-')" = "" ]; then
        printf '%s=%s\n' "$label" "$value"
    else
        printf '%s=UNAVAILABLE\n' "$label"
    fi
}
read_text() {
    value=$(cat "$root$2" 2>/dev/null) || value=
    emit "$1" "$value"
}
read_link() {
    value=$(readlink "$root$2" 2>/dev/null) || value=
    emit "$1" "${value##*/}"
}
dt_text() {
    value=$(tr '\000' ',' 2>/dev/null < "$root/proc/device-tree/$2" 2>/dev/null) || value=
    emit "$1" "$value"
}
dt_cells() {
    value=$(od -An -v -tx1 "$root/proc/device-tree/$2" 2>/dev/null) || value=
    value=$(printf '%s' "$value" | tr -d ' \n\t')
    # Preserve big-endian bytes exactly; never infer active polarity from flags.
    case "$value" in
        ''|*[!0-9a-f]*) value= ;;
    esac
    emit "$1" "$value"
}

# Paths from Lenovo f21bb40: msm8953.dtsi and tbx704 board overrides.
wlan=soc/qcom,wcnss-wlan@0a000000
usb=soc/ssusb@7000000
typec=soc/i2c@7af5000/fusb30x@22
emmc=soc/sdhci@7824900
sd=soc/sdhci@7864900
gauge=soc/i2c@78b6000/couloMeter@55
tsens=soc/tsens@4a8000
for pair in "WLAN:$wlan" "USB:$usb" "TYPEC:$typec" "EMMC:$emmc" "SD:$sd" "EXT_GAUGE:$gauge" "TSENS:$tsens"; do
    key=${pair%%:*} node=${pair#*:}
    dt_text "DT_${key}_COMPATIBLE" "$node/compatible"
    dt_text "DT_${key}_STATUS" "$node/status"
done
dt_cells DT_SD_CD_GPIOS "$sd/cd-gpios"
dt_cells DT_TYPEC_INTERRUPTS "$typec/interrupts"
dt_cells DT_TYPEC_INT_N "$typec/fairchild,int_n"
dt_cells DT_TYPEC_USB_ID "$typec/qcom,usb_id"
dt_cells DT_TYPEC_VCONN "$typec/qcom,vconn_en"
dt_cells DT_TSENS_SENSOR_COUNT "$tsens/qcom,sensors"
dt_text DT_WLAN_FIRMWARE_NAME "$wlan/firmware-name"
read_link WLAN_DRIVER /sys/class/net/wlan0/device/driver
# Names only; file contents, hashes and calibration are NOT read.
for prefix in /firmware/image /vendor/firmware /system/etc/firmware /vendor/firmware/wlan/prima /system/etc/firmware/wlan/prima; do
    for name in wcnss.mdt wcnss.b00 WCNSS_qcom_wlan_nv.bin; do
        if [ -f "$root$prefix/$name" ]; then
            printf 'FIRMWARE_VISIBLE=%s/%s\n' "$prefix" "$name"
        fi
    done
done
echo 'FIRMWARE_SCAN_DONE visibility_only_not_presence_or_compatibility_proof'

# Read enumerated MMC card type and capacity only (512-byte sectors).
for card in mmcblk0 mmcblk1; do
    read_text "${card}_TYPE" "/sys/block/$card/device/type"
    read_text "${card}_SECTORS" "/sys/block/$card/size"
    read_text "${card}_REMOVABLE" "/sys/block/$card/removable"
done
# Existing thermal reports only. No polling, load test, limit changes or writes.
for zone in "$root"/sys/class/thermal/thermal_zone[0-9]*; do
    [ -d "$zone" ] || continue
    idx=${zone##*/}
    case "$idx" in *[!a-z_0-9]*) continue ;; esac
    read_text "${idx}_TYPE" "/sys/class/thermal/$idx/type"
    read_text "${idx}_TEMP_RAW" "/sys/class/thermal/$idx/temp"
done
for prop in status health temp voltage_now current_now charge_full_design; do
    read_text "BATTERY_$prop" "/sys/class/power_supply/battery/$prop"
done
echo 'EVIDENCE_COMPLETE only_observations_no_hardware_approval'
