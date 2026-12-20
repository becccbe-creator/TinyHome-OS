# Build 0.7 — APK execution experiment

Build and sign an original, minimal Java Android APK on an x64 CI runner.
Then attempt boot, install and Activity execution using an ARM64 Android 12
reDroid container on a disposable standard ARM64 GitHub runner.

Why reDroid here: it provides an ARM64 Android userspace that can be driven
headlessly by ADB. Waydroid remains the primary target for tablet integration,
and is not tested by this job. This experiment uses the **runner's Linux kernel**,
not the pinned TinyHome kernel from Build 0.6. A successful result demonstrates
a separate working ARM64 Android userspace and APK execution, not compatibility
with TinyHome or the real TB-X704F. The runner's kernel may lack the necessary
Binder support; that is an infrastructure failure, not proof against TinyHome.

The container is run only in the disposable GitHub VM, with no secrets and
ADB bound to loopback. The upstream image digest is recorded (the initial tag
is mutable), and the container is removed at exit. No physical tablet or Home
Assistant server is touched. The generated APK is only a CI test.

Sources:
- https://github.com/remote-android/redroid-doc
- https://docs.waydro.id/debugging/getting-essential-information
- https://docs.github.com/en/actions/reference/runners/github-hosted-runners
