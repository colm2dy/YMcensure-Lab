#ifndef YMC_SHEET_FLICK_H
#define YMC_SHEET_FLICK_H

#include <math.h>
#include <stdbool.h>

// Signed distance from the resting top in UIKit points, including adjusted top inset.
// Admit only fractional rounding at rest, not an already stretched rubber band.
static inline bool YMCSheetFlickAtRest(double offset, double inset) {
    return isfinite(offset) && isfinite(inset) && fabs(offset + inset) <= 1.0;
}

// Track disqualifying excursions, including a reversal before a fast final movement.
// The jitter allowance is intentionally much smaller than the closing travel.
static inline bool YMCSheetFlickAdvance(double dx, double dy, double *peakY) {
    if (!isfinite(dx) || !isfinite(dy) || dy < -8.0 || dy < *peakY - 12.0 ||
        (fabs(dx) >= 16.0 && fabs(dx) > fmax(dy, 0.0))) return false;
    *peakY = fmax(*peakY, dy);
    return true;
}

static inline bool YMCSheetFlickRelease(double dx, double dy, double vx, double vy) {
    // Translation in points, pan velocity in points/second; both must be downward.
    return isfinite(dx) && isfinite(dy) && isfinite(vx) && isfinite(vy) &&
           dy >= 56.0 && vy >= 800.0 && dy >= 1.5 * fabs(dx) && vy >= 1.5 * fabs(vx);
}
#endif
