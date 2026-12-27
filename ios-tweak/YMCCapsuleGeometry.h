#ifndef YMC_CAPSULE_GEOMETRY_H
#define YMC_CAPSULE_GEOMETRY_H

#include <math.h>
#include <stdbool.h>

// UIKit-independent geometry; all coordinates are in points in the root view.
typedef struct { double left, right, top, bottom; } YMCCapsuleArea;
typedef struct { double width, height, labelWidth; bool showBadge; } YMCCapsuleSize;
typedef struct { double x, y; } YMCCapsulePoint;
static inline double YMCGClamp(double value,double low,double high) {
    return isfinite(value) ? fmax(low,fmin(value,high)) : low;
}
static inline YMCCapsuleArea YMCCapsuleAvailableArea(double w,double h,double l,double r,double t,double b) {
    w=fmax(0,w); h=fmax(0,h);
    double left=YMCGClamp(l+4,0,w), right=YMCGClamp(w-r-4,left,w);
    double top=YMCGClamp(t,0,h), bottom=YMCGClamp(h-b,top,h);
    return (YMCCapsuleArea){left,right,top,bottom};
}
static inline YMCCapsuleSize YMCCapsuleMeasure(YMCCapsuleArea a,double label,double badge,bool wantsBadge,bool collapsed) {
    double available=fmax(0,a.right-a.left), h=fmin(44,fmax(0,a.bottom-a.top));
    if (collapsed) return (YMCCapsuleSize){fmin(44,available),h,0,false};
    // Keep the label before the optional badge; the status dot remains visible.
    bool show=wantsBadge && badge>0 && available>=60+badge+fmin(56,fmax(0,label));
    double reserved=show ? 60+badge : 64;
    double lw=fmin(fmax(0,label),fmax(0,available-reserved));
    return (YMCCapsuleSize){fmin(available,fmax(44,lw+reserved)),h,lw,show};
}
// Expanded large-text presentation only. Keep the text rectangle between the
// rounded ends, even when two lines make the lens taller than 44 points.
static inline double YMCCapsuleReadingLeading(double h) { return fmax(36,ceil(h/2)); }
static inline double YMCCapsuleReadingWidth(YMCCapsuleArea a,double h) {
    return fmax(0,a.right-a.left-YMCCapsuleReadingLeading(h)-fmax(28,ceil(h/2)));
}
static inline YMCCapsuleSize YMCCapsuleReadingSize(YMCCapsuleArea a,double textW,double textH,double badge,bool wantsBadge) {
    double h=fmax(44,ceil(textH)+8), w=ceil(textW), available=a.right-a.left;
    if(!isfinite(textW)||!isfinite(textH)||w<=0||textH<=0||h>a.bottom-a.top||w>YMCCapsuleReadingWidth(a,h))
        return (YMCCapsuleSize){0,0,0,false}; // caller tries shorter text, then the existing compact glyph
    double left=YMCCapsuleReadingLeading(h), end=ceil(h/2);
    bool show=wantsBadge && isfinite(badge) && badge>0 && left+w+10+ceil(badge)+end<=available;
    double width=left+w+(show?10+ceil(badge)+end:fmax(28,end));
    return (YMCCapsuleSize){width,h,w,show};
}
static inline YMCCapsulePoint YMCCapsulePlace(YMCCapsuleArea a,double w,double h,double x,double y,int dock) {
    double right=fmax(a.left,a.right-w), bottom=fmax(a.top,a.bottom-h);
    return (YMCCapsulePoint){dock<0?a.left:dock>0?right:YMCGClamp(x,a.left,right),YMCGClamp(y,a.top,bottom)};
}
static inline int YMCCapsuleDock(YMCCapsuleArea a,double w,double x) {
    double l=fabs(x-a.left),r=fabs(a.right-w-x);
    if (fmin(l,r)>12) return 0;
    return l<=r ? -1 : 1;
}
// When both 12 pt snap zones consume the entire horizontal range there is
// no neutral resting x. Keep a vertical drag free (or on its current dock),
// but still allow a deliberate sideways gesture to choose a dock.
static inline int YMCCapsuleDockAfterDrag(YMCCapsuleArea a,double w,double x,int oldDock,double dx,double dy) {
    if (a.right-a.left-w>24.0) return YMCCapsuleDock(a,w,x);
    if (!isfinite(dx)||!isfinite(dy)||fabs(dx)<12.0||fabs(dx)<=fabs(dy))
        return oldDock<0?-1:oldDock>0?1:0;
    return dx<0?-1:1;
}
#endif
