/* clock.c — monotonic nanoseconds for the voxel suite.
 *
 * QPC on Windows (frequency-independent 64-bit split multiply), otherwise
 * CLOCK_MONOTONIC. Only differences are meaningful; clock readings never enter
 * a checksum.
 */
#include "voxel.h"

#if defined(_WIN32)
#include <windows.h>
int64_t now_ns(void) {
    static LARGE_INTEGER freq;
    LARGE_INTEGER now;
    if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&now);
    {
        long long count = (long long)now.QuadPart;
        long long f = (long long)freq.QuadPart;
        return (count / f) * 1000000000LL + (count % f) * 1000000000LL / f;
    }
}
#else
#include <time.h>
int64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}
#endif
