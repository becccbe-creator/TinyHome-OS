#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
test -n "$sdk"
bt="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)"
jar="$(find "$sdk/platforms" -name android.jar | sort -V | tail -1)"
test -x "$bt/aapt" && test -x "$bt/d8" && test -f "$jar"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
out="$root/apk-output"
mkdir -p "$out" "$work/classes" "$work/dex"
javac --release 8 -classpath "$jar" -d "$work/classes" "$root/apk-smoke/MainActivity.java"
"$bt/d8" --min-api 23 --lib "$jar" --output "$work/dex" "$work/classes/org/tinyhome/smoke/MainActivity.class"
"$bt/aapt" package -f -M "$root/apk-smoke/AndroidManifest.xml" -I "$jar" -F "$work/unsigned.apk"
(cd "$work/dex"; zip -q "$work/unsigned.apk" classes.dex)
"$bt/zipalign" -f 4 "$work/unsigned.apk" "$work/aligned.apk"
keytool -genkeypair -keystore "$work/debug.keystore" -storepass android -keypass android \
    -alias tinyhome-test -keyalg RSA -keysize 2048 -validity 365 -dname "CN=TinyHome CI Test" >/dev/null
"$bt/apksigner" sign --ks "$work/debug.keystore" --ks-pass pass:android --key-pass pass:android \
    --out "$out/tinyhome-smoke.apk" "$work/aligned.apk"
"$bt/apksigner" verify --verbose "$out/tinyhome-smoke.apk"
sha256sum "$out/tinyhome-smoke.apk"
