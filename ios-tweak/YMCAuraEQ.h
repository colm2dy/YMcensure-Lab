// SPDX-License-Identifier: MIT
// Three independent peaking filters for PCM from explicitly selected local files.
// No live audio session, network source, player tap or third-party DSP.
#ifndef YMC_AURA_EQ_H
#define YMC_AURA_EQ_H

#include <math.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

enum { YMCAuraBands = 3, YMCAuraBlock = 4096, YMCAuraMaxAudioBytes = 128 * 1024 * 1024 };
typedef struct { double db[YMCAuraBands]; } YMCAuraGains;
typedef struct { double b0, b1, b2, a1, a2, s1, s2; } YMCAuraBiquad;
typedef struct {
    YMCAuraBiquad sections[2][YMCAuraBands];
    unsigned channels;
    double peak;
} YMCAuraEQ;

static inline bool YMCAuraAudioAllowed(double rate, unsigned channels, int64_t frames) {
    return channels >= 1 && channels <= 2 && isfinite(rate) && rate >= 22050 && rate <= 96000 &&
           frames > 0 && frames <= 900 * rate && frames <= (YMCAuraMaxAudioBytes - 4096) / (2 * channels);
}

static inline bool YMCAuraEQInit(YMCAuraEQ *eq, double rate, unsigned channels, YMCAuraGains gains) {
    if (!eq) return false;
    *eq = (YMCAuraEQ){0};
    if (!YMCAuraAudioAllowed(rate, channels, 1)) return false;
    const double center[YMCAuraBands] = {120, 1000, 6000};
    const double quality[YMCAuraBands] = {.76, .9, .8};
    for (unsigned i = 0; i < YMCAuraBands; ++i) {
        double gain = gains.db[i];
        if (!isfinite(gain) || fabs(gain) > 6) return false;
        double w = (2 * 3.14159265358979323846 * center[i]) / rate;
        double a = pow(10., gain / 40.), k = sin(w) / (2 * quality[i]);
        double den = 1 + k / a;
        YMCAuraBiquad f = {(1 + k * a) / den, -2 * cos(w) / den, (1 - k * a) / den,
                           -2 * cos(w) / den, (1 - k / a) / den, 0, 0};
        if (gain == 0) f = (YMCAuraBiquad){1, 0, 0, 0, 0, 0, 0};
        eq->sections[0][i] = eq->sections[1][i] = f;
    }
    eq->channels = channels;
    return true;
}

// Process planar floats in bounded blocks. Pass one measures the actual peak.
// Pass two attenuates only when necessary. Never amplify quiet sections.
static inline double YMCAuraHeadroom(double peak) {
    return peak > .985 ? .985 / peak : 1;
}
static inline bool YMCAuraEQProcess(YMCAuraEQ *eq, float *const *planes, size_t frames, double trim) {
    if (!eq || eq->channels < 1 || eq->channels > 2 || !planes || frames > YMCAuraBlock ||
        !isfinite(trim) || trim <= 0 || trim > 1) return false;
    for (unsigned ch = 0; ch < eq->channels; ++ch) {
        if (!planes[ch]) return false;
        for (size_t j = 0; j < frames; ++j) {
            double sample = planes[ch][j];
            if (!isfinite(sample) || fabs(sample) > 16) return false;
            for (unsigned band = 0; band < YMCAuraBands; ++band) {
                YMCAuraBiquad *f = &eq->sections[ch][band];
                double y = f->b0 * sample + f->s1;
                f->s1 = f->b1 * sample - f->a1 * y + f->s2;
                f->s2 = f->b2 * sample - f->a2 * y;
                if (fabs(f->s1) < 1e-25) f->s1 = 0;
                if (fabs(f->s2) < 1e-25) f->s2 = 0;
                sample = y;
            }
            if (!isfinite(sample)) return false;
            sample *= trim;
            eq->peak = fmax(eq->peak, fabs(sample));
            planes[ch][j] = (float)sample;
        }
    }
    return true;
}
#endif
