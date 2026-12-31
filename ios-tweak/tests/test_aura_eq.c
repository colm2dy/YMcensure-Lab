// SPDX-License-Identifier: MIT
#include "../YMCAuraEQ.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

// Synthetic signals only. No input files or audio device required.
static double response(double rate, unsigned band, double gain, double frequency, double amplitude, double trim, double *peak) {
    YMCAuraEQ state;
    YMCAuraGains gains = {{0}};
    gains.db[band] = gain;
    assert(YMCAuraEQInit(&state, rate, 2, gains));
    float l[1024], r[1024], *channels[] = {l, r};
    double input = 0, output = 0;
    for (int base = 0; base < (int)rate; ) {
        int n = (int)rate - base;
        if (n > 1024) n = 1024;
        for (int i = 0; i < n; ++i) {
            l[i] = (float)(amplitude * sin(2 * 3.141592653589793 * frequency * (base + i) / rate));
            if (base + i >= rate * .5) input += (double)l[i] * l[i];
            r[i] = 0;
        }
        assert(YMCAuraEQProcess(&state, channels, (size_t)n, trim));
        for (int i = 0; i < n; ++i) {
            if (base + i >= rate * .5) output += (double)l[i] * l[i];
            assert(r[i] == 0);
        }
        base += n;
    }
    if (peak) *peak = state.peak;
    return 10 * log10(output / input);
}

int main(void) {
    double center[] = {120, 1000, 6000};
    double rates[] = {22050, 32000, 44100, 48000, 88200, 96000};
    double maxError = 0;
    for (int i = 0; i < 6; ++i) {
        for (unsigned band = 0; band < 3; ++band) {
            for (int gain = -6; gain <= 6; ++gain) {
                double dB = response(rates[i], band, gain, center[band], .25, 1, NULL);
                assert(fabs(dB - gain) < .02);
                maxError = fmax(maxError, fabs(dB - gain));
            }
        }
    }
    printf("PASS EQ: 234 center-frequency responses, 22.05-96 kHz, -6..+6 dB, max error %.8f dB; silent channel isolated\n", maxError);
    double raw, corrected;
    response(48000, 0, 6, 120, .97, 1, &raw);
    assert(raw > 1.8);
    response(48000, 0, 6, 120, .97, YMCAuraHeadroom(raw), &corrected);
    assert(fabs(corrected - .985) < 1e-6);
    assert(YMCAuraHeadroom(0) == 1 && YMCAuraHeadroom(.5) == 1);
    YMCAuraEQ e, split;
    float samples[4096] = {0}, original[4096], *ptr[] = {samples};
    for (int i = 0; i < 4096; ++i) samples[i] = i % 2 ? .5f : -.4f;
    memcpy(original, samples, sizeof(samples));
    assert(YMCAuraEQInit(&e, 44100, 1, (YMCAuraGains){{0}}));
    assert(YMCAuraEQProcess(&e, ptr, 4096, 1));
    assert(!memcmp(samples, original, sizeof(samples)));
    assert(YMCAuraEQInit(&e, 44100, 1, (YMCAuraGains){{-2, 4, -1}}));
    split = e;
    assert(YMCAuraEQProcess(&e, ptr, 4096, 1));
    float *first[] = {original}, *second[] = {original + 103};
    assert(YMCAuraEQProcess(&split, first, 103, 1));
    assert(YMCAuraEQProcess(&split, second, 3993, 1));
    assert(!memcmp(samples, original, sizeof(samples)));
    assert(!YMCAuraEQProcess(&e, ptr, 4097, 1));
    assert(!YMCAuraEQProcess(&e, ptr, 32, NAN));
    samples[0] = NAN;
    assert(!YMCAuraEQProcess(&e, ptr, 32, 1));
    assert(!YMCAuraEQInit(&e, 44100, 1, (YMCAuraGains){{0, 15, 0}}));
    assert(!YMCAuraEQInit(&e, 44100, 1, (YMCAuraGains){{NAN, 1, 0}}));
    assert(!YMCAuraEQProcess(&e, ptr, 0, 1));
    assert(!YMCAuraAudioAllowed(48000, 0, 100) && !YMCAuraAudioAllowed(48000, 6, 100));
    assert(!YMCAuraAudioAllowed(48000, 1, -1) && !YMCAuraAudioAllowed(48000, 1, 0));
    assert(!YMCAuraAudioAllowed(44100, 1, 900 * 44100 + 1));
    assert(YMCAuraAudioAllowed(44100, 1, 900 * 44100));
    assert(!YMCAuraAudioAllowed(96000, 2, 900 * 96000));
    assert(!YMCAuraAudioAllowed(NAN, 2, 44100) && !YMCAuraAudioAllowed(8000, 1, 8000));
    printf("PASS EQ: chunk continuity, flat bit identity, invalid inputs, peak %.6f -> %.6f, size and duration guards\n", raw, corrected);
    return 0;
}
