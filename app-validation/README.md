# Build 0.9: offline application validation

This opt-in harness extends the successful 0.8.1 virtual ARM64 Android integration test. It does not install anything on a physical device.

Prepare the baseline APK using `bash apk-smoke/build-apk.sh`. In `apk-output/`, provide one or more local APKs named `app-1.apk`, `app-2.apk`, etc., and a newline-terminated, tab-separated file `app-tests.tsv` (filename, package name, launcher activity; no header). Use only APKs you are authorized to test. Run `bash app-validation/prepare-guest.sh` on an ARM64 runner with the same dependencies as the integrated Android workflow.

Each supplied app is installed into the offline guest, launched, checked for a live process and resumed activity after ten seconds, then uninstalled to isolate successive versions. The existing baseline smoke test must pass first. No Home Assistant instance is contacted.

For non-public APKs, run this harness on a private runner/repository and retain any logs and APK artifacts privately. Never commit APKs, credentials or private app configuration to this public repository.

Reports appear in `app-validation-output/`. This test confirms only virtual startup, not graphics quality, hardware support, real networking or complete app functionality.
