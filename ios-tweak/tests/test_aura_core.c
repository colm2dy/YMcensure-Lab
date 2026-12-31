// SPDX-License-Identifier: MIT
#include "../YMCAuraCore.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

static void checkPalette(YMCAuraPalette p) {
    YMCAuraRGB c[] = {p.accent, p.top, p.bottom};
    for (int i = 0; i < 3; ++i) {
        assert(c[i].r >= 0 && c[i].r <= 1.000001 && c[i].g >= 0 && c[i].g <= 1.000001 &&
               c[i].b >= 0 && c[i].b <= 1.000001);
    }
    for (int i = 0; i <= 16; ++i) {
        double lum = YMCAuraLuminance(YMCAuraMix(p.top, p.bottom, i / 16.));
        assert((YMCAuraLuminance(p.accent) + .05) / (lum + .05) >= 4.5);
        assert(1.05 / (lum + .05) >= 7);
    }
}

static void palettes(void) {
    uint8_t sample[4 * 32 * 32] = {0};
    assert(!YMCAuraSample(NULL, 4).chromatic && !YMCAuraSample(sample, 1025).chromatic);
    assert(!YMCAuraSample(sample, 1024).chromatic);
    memset(sample, 255, sizeof(sample));
    assert(!YMCAuraSample(sample, 1024).chromatic);
    const uint8_t redBlue[] = {0,0,255,255, 255,0,0,255, 255,0,0,255, 0,0,0,0};
    YMCAuraPalette p = YMCAuraSample(redBlue, 4);
    assert(p.chromatic && p.accent.r > p.accent.b && p.top.r > p.top.b && p.bottom.b > p.bottom.r);
    const uint8_t translucent[] = {0,80,0,80, 5,0,0,5, 255,255,255,255};
    p = YMCAuraSample(translucent, 3);
    assert(p.chromatic && p.accent.g > .999);
    checkPalette(p); checkPalette(YMCAuraGold());
    unsigned n = 0;
    for (int r = 0; r <= 255; r += 15)
        for (int g = 0; g <= 255; g += 15)
            for (int b = 0; b <= 255; b += 15) {
                uint8_t v[] = {(uint8_t)r, (uint8_t)g, (uint8_t)b, 255};
                checkPalette(YMCAuraSample(v, 1));
                ++n;
            }
    srand(7501);
    for (int i = 0; i < 512; ++i) {
        for (size_t j = 0; j < sizeof(sample); ++j) sample[j] = (uint8_t)rand();
        checkPalette(YMCAuraSample(sample, 1024));
    }
    printf("PASS palettes: %u RGB samples + 512 seeded RGBA thumbnails, contrast over 17 stops, alpha, grayscale, secondary hue\n", n);
}

static void controls(void) {
    assert(!YMCAuraAcceptImage(0, 100, 100) && !YMCAuraAcceptImage(1, NAN, 1));
    assert(!YMCAuraAcceptImage(10, -1, 200) && !YMCAuraAcceptImage(1, INFINITY, 3));
    assert(!YMCAuraAcceptImage(1, 1.2, 1) && !YMCAuraAcceptImage(1, 1, 8193));
    assert(!YMCAuraAcceptImage(1, 6000, 6001) && !YMCAuraAcceptImage(YMCAuraMaxImageBytes + 1, 128, 128));
    assert(YMCAuraAcceptImage(YMCAuraMaxImageBytes, 6000, 6000));
    for (unsigned i = 0; i < 256; ++i) {
        YMCAuraMotionState s = {i & 1, i & 2, i & 4, i & 8, i & 16, i & 32, i & 64, i & 128};
        assert(YMCAuraShouldMove(s) == (i == 31));
    }
    puts("PASS image limits and all 256 motion permission, lifecycle, power, accessibility and thermal combinations");
}

static void search(void) {
    char buf[YMCAuraURLCapacity];
    const char *q = "Ё +&%?=/~#";
    assert(YMCAuraSearchURL((const uint8_t *)q, strlen(q), buf, sizeof(buf)));
    assert(!strcmp(buf, "https://soundcloud.com/search?q=%D0%81%20%2B%26%25%3F%3D%2F~%23"));
    uint8_t bytes[YMCAuraQueryLimit + 1];
    memset(bytes, 0xFF, sizeof(bytes));
    assert(YMCAuraSearchURL(bytes, YMCAuraQueryLimit, buf, sizeof(buf)));
    assert(!YMCAuraSearchURL(bytes, sizeof(bytes), buf, sizeof(buf)) && !*buf);
    assert(!YMCAuraSearchURL(bytes, 1, buf, 2));
    assert(!YMCAuraSearchURL(NULL, 1, buf, sizeof(buf)));
    assert(!YMCAuraSearchURL((const uint8_t *)"  ", 2, buf, sizeof(buf)));
    for (int i = 0; i <= 127; ++i) {
        uint8_t val[] = {'z', (uint8_t)i};
        bool valid = i >= 32 && i != 127;
        assert(YMCAuraSearchURL(val, 2, buf, sizeof(buf)) == valid);
        if (!valid) continue;
        assert(!strncmp(buf, "https://soundcloud.com/search?q=z", strlen("https://soundcloud.com/search?q=z")));
        assert(!strpbrk(buf + strlen("https://soundcloud.com/search?q=z"), "#+=?&/"));
    }
    puts("PASS SoundCloud URL: fixed HTTPS host and path, reserved characters, UTF-8, length and control bounds");
}
int main(void) {
    palettes();
    controls();
    search();
    return 0;
}
