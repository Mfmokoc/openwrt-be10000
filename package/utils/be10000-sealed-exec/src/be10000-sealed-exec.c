// SPDX-License-Identifier: GPL-2.0-only

#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#define IMAGE_FD 8
#define PEB_SIZE 131072
#define MAX_IMAGE_SIZE 62914560

#define REQUIRED_SEALS \
    (F_SEAL_WRITE | F_SEAL_SHRINK | \
     F_SEAL_GROW | F_SEAL_SEAL)

static void fail(const char *msg)
{
    fprintf(stderr,
            "BE10000 SEALED EXEC: %s: %s\n",
            msg, strerror(errno));

    exit(EXIT_FAILURE);
}

static void require(int condition, const char *msg)
{
    if (!condition) {
        errno = EINVAL;
        fail(msg);
    }
}

static void check_swap(void)
{
    FILE *f;
    char line[1024];

    f = fopen("/proc/swaps", "r");

    if (!f)
        fail("open /proc/swaps");

    require(fgets(line, sizeof(line), f) != NULL,
            "missing swap header");

    require(strncmp(line, "Filename", 8) == 0,
            "invalid swap header");

    require(fgets(line, sizeof(line), f) == NULL,
            "active swap detected");

    require(!ferror(f), "swap state read error");

    if (fclose(f) != 0)
        fail("close /proc/swaps");
}

static void write_all(int fd,
                      const unsigned char *buf,
                      size_t len)
{
    while (len > 0) {

        ssize_t n = write(fd, buf, len);

        if (n < 0 && errno == EINTR)
            continue;

        if (n <= 0)
            fail("memfd write");

        buf += n;
        len -= (size_t)n;
    }
}


static int check_inherited_fd(void)
{
    struct stat st;
    int seals;
    off_t position;

    check_swap();

    if (fstat(IMAGE_FD, &st) < 0)
        fail("inherited FD fstat");

    require(S_ISREG(st.st_mode),
            "inherited FD is not regular");

    require(st.st_size > 0 &&
            st.st_size <= MAX_IMAGE_SIZE &&
            st.st_size % PEB_SIZE == 0,
            "invalid inherited image size");

    seals = fcntl(IMAGE_FD, F_GET_SEALS);

    if (seals < 0)
        fail("inherited F_GET_SEALS");

    require((seals & REQUIRED_SEALS) ==
                REQUIRED_SEALS,
            "inherited required seals missing");

    position = lseek(IMAGE_FD, 0, SEEK_CUR);

    require(position == 0,
            "inherited image position is not zero");

    printf("SEALED_FD_SIZE=%lld\n",
           (long long)st.st_size);

    printf("SEALED_FD_FLAGS=0x%x\n", seals);

    puts("SEALED_FD_POSITION=0");
    puts("SEALED_FD_CHECK=PASS");

    return 0;
}

int main(int argc, char **argv)
{
    int src, memfd, seals, flags;
    struct stat before, after, sealed;
    unsigned char buf[65536];
    off_t total = 0;
    ssize_t n;

    if (argc == 2 &&
        strcmp(argv[1], "--check-fd8") == 0)
        return check_inherited_fd();

    require(argc >= 4, "arguments");
    require(strcmp(argv[2], "--") == 0,
            "missing command separator");

    require(argv[1][0] == '/',
            "image path must be absolute");

    require(argv[3][0] == '/',
            "command path must be absolute");

    errno = 0;

    require(fcntl(IMAGE_FD, F_GETFD) == -1 &&
            errno == EBADF,
            "FD 8 already occupied");

    check_swap();

    src = open(argv[1],
               O_RDONLY | O_CLOEXEC |
               O_NOFOLLOW | O_NONBLOCK);

    if (src < 0)
        fail("open source image");

    if (fstat(src, &before) < 0)
        fail("source fstat");

    require(S_ISREG(before.st_mode),
            "source is not a regular file");

    require(before.st_size > 0 &&
            before.st_size <= MAX_IMAGE_SIZE &&
            before.st_size % PEB_SIZE == 0,
            "invalid source image size");

    memfd = syscall(SYS_memfd_create,
                    "be10000-image",
                    MFD_ALLOW_SEALING | MFD_CLOEXEC);

    if (memfd < 0)
        fail("memfd_create");

    for (;;) {

        n = read(src, buf, sizeof(buf));

        if (n < 0 && errno == EINTR)
            continue;

        if (n < 0)
            fail("source image read");

        if (n == 0)
            break;

        require(n <= before.st_size - total,
                "source image grew during copy");

        write_all(memfd, buf, (size_t)n);

        total += n;
    }

    require(total == before.st_size,
            "source image size changed");

    if (fstat(src, &after) < 0)
        fail("source final fstat");

    require(before.st_dev == after.st_dev &&
            before.st_ino == after.st_ino &&
            before.st_size == after.st_size &&
            before.st_mtim.tv_sec ==
                after.st_mtim.tv_sec &&
            before.st_mtim.tv_nsec ==
                after.st_mtim.tv_nsec &&
            before.st_ctim.tv_sec ==
                after.st_ctim.tv_sec &&
            before.st_ctim.tv_nsec ==
                after.st_ctim.tv_nsec,
            "source changed during copy");

    if (close(src) < 0)
        fail("close source");

    if (fcntl(memfd, F_ADD_SEALS,
              REQUIRED_SEALS) < 0)
        fail("F_ADD_SEALS");

    seals = fcntl(memfd, F_GET_SEALS);

    require(seals >= 0 &&
            (seals & REQUIRED_SEALS) ==
                REQUIRED_SEALS,
            "required seals missing");

    if (fstat(memfd, &sealed) < 0)
        fail("sealed image fstat");

    require(S_ISREG(sealed.st_mode) &&
            sealed.st_size == total,
            "sealed image size mismatch");

    require(lseek(memfd, 0, SEEK_SET) == 0,
            "rewind sealed image");

    if (memfd != IMAGE_FD) {

        if (dup2(memfd, IMAGE_FD) != IMAGE_FD)
            fail("dup2 image FD");

        if (close(memfd) < 0)
            fail("close original memfd");
    }

    flags = fcntl(IMAGE_FD, F_GETFD);

    if (flags < 0)
        fail("F_GETFD");

    if (fcntl(IMAGE_FD, F_SETFD,
              flags & ~FD_CLOEXEC) < 0)
        fail("clear FD_CLOEXEC");

    seals = fcntl(IMAGE_FD, F_GET_SEALS);

    require(seals >= 0 &&
            (seals & REQUIRED_SEALS) ==
                REQUIRED_SEALS,
            "inherited FD seals missing");

    check_swap();

    fprintf(stderr,
            "SEALED_IMAGE_SIZE=%lld\n",
            (long long)total);

    fprintf(stderr,
            "SEALED_IMAGE_FLAGS=0x%x\n", seals);

    fprintf(stderr, "SEALED_IMAGE_FD=8\n");
    fprintf(stderr, "SEALED_IMAGE_READY=PASS\n");

    execv(argv[3], &argv[3]);

    fail("execv");
}
