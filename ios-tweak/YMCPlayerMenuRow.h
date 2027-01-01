#pragma once
#include <stdbool.h>
#include <math.h>

typedef struct { double x, y, w, h; } YMCMenuRect;
static inline bool YMCMenuRectValid(YMCMenuRect r) {
    return isfinite(r.x) && isfinite(r.y) && isfinite(r.w) && isfinite(r.h) && r.w >= 44 && r.h >= 44;
}
// Do not change the host's distribution or spacing. Equal spacing keeps the
// original widths; fill equally may resize the four equally sized controls.
static inline bool YMCMenuRowFits(double available, double spacing, const YMCMenuRect old[3], bool fillEqually) {
    if (!isfinite(available) || !isfinite(spacing) || spacing < 0 || available < 176) return false;
    for (int i=0;i<3;i++) {
        if (!YMCMenuRectValid(old[i]) || fabs(old[i].w-old[0].w)>2 || fabs(old[i].h-old[0].h)>2) return false;
    }
    double needed=fillEqually?176:old[0].w+old[1].w+old[2].w+old[0].w;
    return available + 0.25 >= needed + 3*spacing;
}
// Prefer unchanged spacing; otherwise reduce only the stack spacing, keeping
// the existing equal-width controls as close as possible to their native size.
static inline double YMCMenuRowSpacing(double available, double spacing, const YMCMenuRect old[3], bool fillEqually) {
    if(YMCMenuRowFits(available,spacing,old,fillEqually)) return spacing;
    if(!isfinite(spacing)||spacing<0) return -1;
    double needed=fillEqually?176:old[0].w+old[1].w+old[2].w+old[0].w;
    double maxSpacing=(available-needed)/3;
    if(!isfinite(maxSpacing)||maxSpacing<0) return -1;
    double preferred=(available-4*old[0].w)/3;
    double reduced=fmin(spacing,fmin(maxSpacing,fmax(8,preferred)));
    return YMCMenuRowFits(available,reduced,old,fillEqually)?reduced:-1;
}
// Accept either reading direction, and verify actual laid-out frames, not a
// prediction based on the parent. Tolerance is two points for pixel rounding.
static inline bool YMCMenuRowSymmetric(const YMCMenuRect arranged[4]) {
    for(int i=0;i<4;i++) if(!YMCMenuRectValid(arranged[i])) return false;
    bool reversed=arranged[0].x>arranged[3].x;
    YMCMenuRect r[4]; for(int i=0;i<4;i++) r[i]=arranged[reversed?3-i:i];
    double gap=r[1].x-r[0].x-r[0].w;
    if(gap<0) return false;
    for(int i=1;i<4;i++) {
        if(fabs(r[i].w-r[0].w)>2 || fabs(r[i].h-r[0].h)>2 || fabs((r[i].y+r[i].h/2)-(r[0].y+r[0].h/2))>2) return false;
        double g=r[i].x-r[i-1].x-r[i-1].w;
        if(g<0 || fabs(g-gap)>2) return false;
    }
    return true;
}
