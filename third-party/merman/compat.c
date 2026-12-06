#include <Security/SecRandom.h>
#include <errno.h>
#include <limits.h>
#include <mach/mach_time.h>
#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>

/* Darwin clock IDs used by Rust's SystemTime and Instant on Apple targets. */
enum {
    CGXClockRealtime = 0,
    CGXClockUptimeRaw = 8
};

static pthread_once_t CGXTimebaseOnce = PTHREAD_ONCE_INIT;
static mach_timebase_info_data_t CGXTimebase;

static void CGXInitTimebase(void)
{
    if (mach_timebase_info(&CGXTimebase) != KERN_SUCCESS) {
        CGXTimebase.denom = 0;
    }
}

/* Resolve the newer imports inside this probe using public iOS 6 APIs. */
__attribute__((visibility("hidden")))
int CGXLegacyRandom(void *bytes, size_t count) __asm("_CCRandomGenerateBytes");

int CGXLegacyRandom(void *bytes, size_t count)
{
    return count == 0 ? 0 : SecRandomCopyBytes(kSecRandomDefault, count, bytes);
}

__attribute__((visibility("hidden")))
int CGXLegacyClock(int clock, struct timespec *value) __asm("_clock_gettime");

int CGXLegacyClock(int clock, struct timespec *value)
{
    if (!value) {
        errno = EFAULT;
        return -1;
    }
    if (clock == CGXClockRealtime) {
        struct timeval wall;
        if (gettimeofday(&wall, NULL) != 0) {
            return -1;
        }
        value->tv_sec = wall.tv_sec;
        value->tv_nsec = wall.tv_usec * 1000;
        return 0;
    }
    if (clock != CGXClockUptimeRaw) {
        errno = EINVAL;
        return -1;
    }

    pthread_once(&CGXTimebaseOnce, CGXInitTimebase);
    if (!CGXTimebase.denom || !CGXTimebase.numer) {
        errno = EIO;
        return -1;
    }
    const uint64_t ticks = mach_absolute_time();
    const uint64_t fraction = (ticks % CGXTimebase.denom) * CGXTimebase.numer / CGXTimebase.denom;
    const uint64_t whole = ticks / CGXTimebase.denom;
    if (whole > (UINT64_MAX - fraction) / CGXTimebase.numer) {
        errno = EOVERFLOW;
        return -1;
    }
    const uint64_t nanoseconds = whole * CGXTimebase.numer + fraction;
    const uint64_t seconds = nanoseconds / 1000000000;
    if (seconds > LONG_MAX) {
        errno = EOVERFLOW;
        return -1;
    }
    value->tv_sec = (time_t)seconds;
    value->tv_nsec = (long)(nanoseconds % 1000000000);
    return 0;
}

/* Darwin's ARM C ABI returns these ordered fields through a result pointer. */
struct CGXSinCosPair {
    double sine;
    double cosine;
};

__attribute__((visibility("hidden")))
struct CGXSinCosPair CGXLegacySinCos(double angle) __asm("___sincos_stret");

struct CGXSinCosPair CGXLegacySinCos(double angle)
{
    return (struct CGXSinCosPair){sin(angle), cos(angle)};
}

struct CGXSinCosFloatPair {
    float sine;
    float cosine;
};

__attribute__((visibility("hidden")))
struct CGXSinCosFloatPair CGXLegacySinCosFloat(float angle) __asm("___sincosf_stret");

struct CGXSinCosFloatPair CGXLegacySinCosFloat(float angle)
{
    return (struct CGXSinCosFloatPair){sinf(angle), cosf(angle)};
}

__attribute__((visibility("hidden")))
double CGXLegacyExp10(double exponent) __asm("___exp10");

double CGXLegacyExp10(double exponent)
{
    return pow(10.0, exponent);
}

/* The retained font catalogue also contains its filesystem provider. The app
 * feeds the catalogue font bytes from Core Text URLs and never requests that
 * provider. Report a missing API if a dependency reaches this path. */
__attribute__((visibility("hidden")))
int CGXLegacyFStatAt(int directory, const char *path, void *status, int flags) __asm("_fstatat");

int CGXLegacyFStatAt(int directory, const char *path, void *status, int flags)
{
    (void)directory;
    (void)path;
    (void)status;
    (void)flags;
    errno = ENOSYS;
    return -1;
}

int CGXMermanCheckLegacyRuntime(void)
{
    unsigned char first[32], second[32];
    struct timespec wall, start, end;
    const struct CGXSinCosPair pair = CGXLegacySinCos(0.5235987755982988);
    const struct CGXSinCosFloatPair small = CGXLegacySinCosFloat(0.5235987756f);
    return CGXLegacyRandom(first, sizeof(first)) == 0
        && CGXLegacyRandom(second, sizeof(second)) == 0
        && memcmp(first, second, sizeof(first)) != 0
        && CGXLegacyClock(CGXClockRealtime, &wall) == 0 && wall.tv_sec > 0
        && CGXLegacyClock(CGXClockUptimeRaw, &start) == 0
        && CGXLegacyClock(CGXClockUptimeRaw, &end) == 0
        && (end.tv_sec > start.tv_sec || (end.tv_sec == start.tv_sec && end.tv_nsec >= start.tv_nsec))
        && fabs(pair.sine - 0.5) < 1e-12 && fabs(pair.cosine - 0.8660254037844386) < 1e-12
        && fabsf(small.sine - 0.5f) < 1e-6f && fabsf(small.cosine - 0.8660254f) < 1e-6f
        && fabs(CGXLegacyExp10(2.0) - 100.0) < 1e-12;
}
