// Supply the Flutter tester's Dart wall time through gettimeofday. Leave
// clock_gettime, the Flutter CLI and the rest of the machine on real time.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static time_t frozen;

__attribute__((constructor)) static void read_capture_time(void) {
    char exe[4096];
    ssize_t length = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
    if (length < 0) return;
    exe[length] = '\0';
    const char *name = strrchr(exe, '/');
    const char *stamp = getenv("SIMMER_CAPTURE_EPOCH");
    if (name && strcmp(name + 1, "flutter_tester") == 0 && stamp) {
        frozen = (time_t)strtoll(stamp, NULL, 10);
    }
}

int gettimeofday(struct timeval *result, void *zone) {
    if (frozen && zone == NULL) {
        *result = (struct timeval){.tv_sec = frozen, .tv_usec = 0};
        return 0;
    }
    int (*real_gettimeofday)(struct timeval *, void *) =
        dlsym(RTLD_NEXT, "gettimeofday");
    return real_gettimeofday(result, zone);
}
