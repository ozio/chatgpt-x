// Harness-only mbedtls clock. The app gets it from CGXWebTransport.m; never add
// this file to the app target.
#include <mach/mach_time.h>
#include <mbedtls/platform_time.h>
mbedtls_ms_time_t mbedtls_ms_time(void){mach_timebase_info_data_t s;mach_timebase_info(&s);return (mbedtls_ms_time_t)((double)mach_absolute_time()*s.numer/s.denom/1e6);}
