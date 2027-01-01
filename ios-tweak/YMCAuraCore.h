// SPDX-License-Identifier: MIT
// Independent YMcensure implementation. Concept credit: Aura for Spotify
// Copyright © 2026 fuckmmw
// Original source https://github.com/fuckmmw-afk/aura-spotify
#ifndef YMC_AURA_CORE_H
#define YMC_AURA_CORE_H

#include <math.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

typedef struct { double r, g, b; } YMCAuraRGB;
typedef struct { YMCAuraRGB accent, top, bottom; bool chromatic; } YMCAuraPalette;
enum { YMCAuraSampleSide = 32, YMCAuraMaxThumbnail = 768, YMCAuraMaxImageBytes = 20 * 1024 * 1024 };

static inline bool YMCAuraAcceptImage(size_t bytes, double width, double height) {
    return bytes > 0 && bytes <= YMCAuraMaxImageBytes &&
           isfinite(width) && isfinite(height) && width >= 1 && height >= 1 &&
           width <= 8192 && height <= 8192 && width * height <= 36000000 &&
           width == floor(width) && height == floor(height);
}

static inline double YMCAuraLinear(double c) {
    return c <= .04045 ? c / 12.92 : pow((c + .055) / 1.055, 2.4);
}
static inline double YMCAuraLuminance(YMCAuraRGB c) {
    return .2126 * YMCAuraLinear(c.r) + .7152 * YMCAuraLinear(c.g) + .0722 * YMCAuraLinear(c.b);
}
static inline YMCAuraRGB YMCAuraMix(YMCAuraRGB a, YMCAuraRGB b, double t) {
    return (YMCAuraRGB){a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t};
}
static inline YMCAuraPalette YMCAuraGold(void) {
    return (YMCAuraPalette){{1, .84, .30}, {.19, .145, .10}, {.063, .055, .074}, false};
}

// Input is a bounded, row-major sRGB thumbnail, RGBA8 premultiplied last.
// Weight actual color coverage. Clear pixels, faint fringes and gray borders
// must not turn a two-color album into a muddy one-pixel average.
static inline YMCAuraPalette YMCAuraSample(const uint8_t *rgba, size_t count) {
    if (!rgba || !count || count > YMCAuraSampleSide * YMCAuraSampleSide) return YMCAuraGold();
    typedef struct { double r, g, b, weight; } Bucket;
    Bucket bins[512] = {0};
    for (size_t i = 0; i < count; ++i) {
        const uint8_t *p = rgba + 4 * i;
        if (p[3] < 64) continue;
        unsigned r = (p[0] * 255u + p[3] / 2u) / p[3];
        unsigned g = (p[1] * 255u + p[3] / 2u) / p[3];
        unsigned b = (p[2] * 255u + p[3] / 2u) / p[3];
        if (r > 255 || g > 255 || b > 255) continue;
        double hi = fmax(r, fmax(g, b)), lo = fmin(r, fmin(g, b));
        if (hi < 28 || hi - lo < 20) continue;
        double weight = (p[3] / 255.) * (.35 + (hi - lo) / 255.);
        Bucket *bucket = &bins[((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5)];
        bucket->weight += weight;
        bucket->r += r * weight; bucket->g += g * weight; bucket->b += b * weight;
    }
    YMCAuraRGB colors[2] = {{0}};
    for (size_t rank = 0; rank < 2; ++rank) {
        double best = 0;
        for (size_t i = 0; i < 512; ++i) {
            Bucket v = bins[i];
            if (v.weight <= 0) continue;
            double scale = 1 / (255 * v.weight);
            YMCAuraRGB c = {v.r * scale, v.g * scale, v.b * scale};
            double score = v.weight;
            if (rank == 1) {
                double d = fabs(c.r - colors[0].r) + fabs(c.g - colors[0].g) + fabs(c.b - colors[0].b);
                if (d < .5) continue;
                score *= d;
            }
            if (score > best) { best = score; colors[rank] = c; }
        }
        if (!best) {
            if (rank == 0) return YMCAuraGold();
            colors[1] = colors[0];
        }
    }
    YMCAuraRGB ink = {.045, .045, .062};
    YMCAuraRGB top = YMCAuraMix(ink, colors[0], .19);
    YMCAuraRGB bottom = YMCAuraMix(ink, colors[1], .105);
    YMCAuraRGB accent = colors[0];
    // Both gradient endpoints (and each interpolated channel) are <= .241.
    // Reserve contrast against an even lighter dark surface, including rounding.
    for (int step = 1; step <= 20 && YMCAuraLuminance(accent) < .465; ++step)
        accent = YMCAuraMix(colors[0], (YMCAuraRGB){1, 1, 1}, step / 20.);
    return (YMCAuraPalette){accent, top, bottom, true};
}

typedef struct {
    bool consent, hasArtwork, visible, foreground, active, reduceMotion, lowPower, seriousThermalState;
} YMCAuraMotionState;
static inline bool YMCAuraShouldMove(YMCAuraMotionState state) {
    return state.consent && state.hasArtwork && state.visible && state.foreground && state.active &&
           !state.reduceMotion && !state.lowPower && !state.seriousThermalState;
}

// The only destination is a literal HTTPS search page. Encode UTF-8 bytes,
// including '+', '#', '%' and '&'. Never infer a query from playback metadata.
enum { YMCAuraQueryLimit = 384, YMCAuraURLCapacity = 3 * YMCAuraQueryLimit + 48 };
static inline bool YMCAuraSearchURL(const uint8_t *query, size_t length, char *out, size_t size) {
    static const char prefix[] = "https://soundcloud.com/search?q=";
    static const char digits[] = "0123456789ABCDEF";
    if (!out || !size) return false;
    out[0] = 0;
    if (!query || !length || length > YMCAuraQueryLimit || size < sizeof(prefix) + 3 * length) return false;
    bool content = false;
    for (size_t i = 0; i < length; ++i) {
        if (query[i] < 32 || query[i] == 127) return false;
        if (query[i] != ' ') content = true;
    }
    if (!content) return false;
    memcpy(out, prefix, sizeof(prefix) - 1);
    size_t pos = sizeof(prefix) - 1;
    for (size_t i = 0; i < length; ++i) {
        uint8_t c = query[i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
            (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~') out[pos++] = (char)c;
        else { out[pos++] = '%'; out[pos++] = digits[c >> 4]; out[pos++] = digits[c & 15]; }
    }
    out[pos] = 0;
    return true;
}
// A missing rate permits a static palette only. No inferred playback.
typedef enum { YMCWashNone, YMCWashStill, YMCWashMoving } YMCAuraPlaybackMode;
static inline YMCAuraPlaybackMode YMCAuraPlayback(YMCAuraMotionState state, double rate) {
    if (!state.consent || !state.visible || !state.foreground || !state.hasArtwork) return YMCWashNone;
    state.active = isfinite(rate) && rate > 0;
    return YMCAuraShouldMove(state) ? YMCWashMoving : YMCWashStill;
}

#endif
