#ifndef YMC_TRANSPORT_MATH_H
#define YMC_TRANSPORT_MATH_H
#include <math.h>
#include <stdio.h>
#include <stdint.h>
static inline double ymc_total(double t) { return isfinite(t) && t>0 ? t : 0; }
static inline double ymc_position(double t, double duration) {
    duration=ymc_total(duration);
    return !isfinite(t)||t<0 ? 0 : t>duration ? duration : t;
}
static inline double ymc_seek(double ratio, double duration) {
    return ymc_position(ratio, 1.) * ymc_total(duration);
}
static inline void ymc_clock(char *out, size_t cap, double seconds) {
    if (!cap) return;
    if (!isfinite(seconds)||seconds<0||seconds>35999999.) { snprintf(out,cap,"--:--"); return; }
    uint32_t t=(uint32_t)seconds;
    if (t >= 3600) snprintf(out,cap,"%u:%02u:%02u",t/3600,t/60%60,t%60);
    else snprintf(out,cap,"%u:%02u",t/60,t%60);
}
#endif
