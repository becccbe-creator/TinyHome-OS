/* SPDX-License-Identifier: MIT */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/android/binder.h>
#include <linux/android/binderfs.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <unistd.h>

static void shutdown_guest(int success)
{
    puts(success ? "TINYHOME_RUNTIME_PASS" : "TINYHOME_RUNTIME_FAIL");
    sync();
    reboot(RB_POWER_OFF);
    for (;;) pause();
}

static void require(int ok, const char *description)
{
    if (!ok) {
        perror(description);
        shutdown_guest(0);
    }
    printf("PASS %s\n", description);
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    puts("TinyHome 0.6 ARM64 virtual runtime test");

    require(mount("proc", "/proc", "proc", 0, NULL) == 0, "proc mount");
    require(unshare(CLONE_NEWUTS | CLONE_NEWIPC) == 0, "UTS and IPC namespaces");

    int fd = memfd_create("tinyhome-test", MFD_CLOEXEC);
    require(fd >= 0, "memfd_create");
    const char message[] = "TinyHome";
    require(ftruncate(fd, sizeof(message)) == 0, "memfd sizing");
    char *shared = mmap(NULL, sizeof(message), PROT_READ | PROT_WRITE,
                        MAP_SHARED, fd, 0);
    require(shared != MAP_FAILED, "memfd shared mapping");
    memcpy(shared, message, sizeof(message));
    char readback[sizeof(message)] = {0};
    require(pread(fd, readback, sizeof(readback), 0) == sizeof(readback) &&
            memcmp(readback, message, sizeof(message)) == 0, "memfd readback");
    munmap(shared, sizeof(message));
    close(fd);

    require(mount("binder", "/binderfs", "binder", 0, NULL) == 0, "binderfs mount");
    int ctl = open("/binderfs/binder-control", O_RDWR | O_CLOEXEC);
    require(ctl >= 0, "binder-control open");
    struct binderfs_device device = { .name = "tinyhome-binder" };
    require(ioctl(ctl, BINDER_CTL_ADD, &device) == 0, "binder device allocation");
    int binder = open("/binderfs/tinyhome-binder", O_RDWR | O_CLOEXEC);
    require(binder >= 0, "binder device open");
    struct binder_version version = {0};
    require(ioctl(binder, BINDER_VERSION, &version) == 0, "binder protocol query");
    printf("Binder protocol version: %d\n", version.protocol_version);
    require(version.protocol_version == BINDER_CURRENT_PROTOCOL_VERSION,
            "binder protocol matches userspace headers");
    close(binder);
    close(ctl);
    shutdown_guest(1);
    return 0;
}
