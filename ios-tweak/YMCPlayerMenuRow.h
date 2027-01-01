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

// Maple 823: measured portrait gap, not a general layout heuristic.
// Keep the whole hit rectangle inside the gap. Never expand into Play or the row.
static inline bool YMCPlayerSlot(double w,double h,double safeTop,double safeBottom,
                                 bool maple823,bool fullscreen,bool largeText,YMCMenuRect *out) {
    if(!out || !maple823 || !fullscreen || largeText ||
       !isfinite(w)||!isfinite(h)||!isfinite(safeTop)||!isfinite(safeBottom)||
       w<360||w>460||h<800||h>1000||w/h<.457||w/h>.465||
       safeTop<0||safeBottom<0)return false;
    double height=fmin(34,floor(.04*h)-4);
    double y=.79*h-height/2;
    if(height<28||y<safeTop||y+height>h-safeBottom)return false;
    *out=(YMCMenuRect){w/2-43,y,86,height};
    return true;
}
static inline bool YMCSlotReady(bool owner,bool scene,bool visible,bool enabled,unsigned hits) {
    return owner && scene && visible && enabled && hits==9;
}

// Separate safe mounting from playback transitions. A briefly available slot
// does not switch the user's control to a new location.
typedef struct { double since; bool observing; } YMCSlotStability;
static inline bool YMCSlotClearForMount(YMCSlotStability *state, double now, bool clear) {
    if (!state || !isfinite(now)) return false;
    if (!clear) { state->observing=false; return false; }
    if (!state->observing || now<state->since) {
        state->observing=true; state->since=now; return false;
    }
    return now-state->since>=.45;
}

// A player may be retained by the host while the minimized/transitioning
// subtree remains mounted. Style only a normal, active, key window with a
// full-screen player owner. This is eligibility, not proof of visible pixels.
static inline bool YMCPlayerGlassScopeVisible(YMCMenuRect root, YMCMenuRect window,
                                               bool ownerActive, bool keyNormal, bool sceneActive,
                                               bool ancestorFlagsClear) {
    if(!ownerActive || !keyNormal || !sceneActive || !ancestorFlagsClear ||
       !YMCMenuRectValid(root) || !YMCMenuRectValid(window))return false;
    if(!isfinite(root.x+root.w)||!isfinite(root.y+root.h)||!isfinite(window.x+window.w)||!isfinite(window.y+window.h))return false;
    double right=fmin(root.x+root.w,window.x+window.w),left=fmax(root.x,window.x);
    double bottom=fmin(root.y+root.h,window.y+window.h),top=fmax(root.y,window.y);
    if(!isfinite(right)||!isfinite(left)||!isfinite(bottom)||!isfinite(top))return false;
    return right-left>=.85*window.w && bottom-top>=.85*window.h;
}

// A bounded follow-up scan detects late-arriving identified host views when
// the enclosing controller is no longer issuing layout callbacks.
typedef struct { double last; bool scanning; } YMCPlayerGlassRefresh;
static inline bool YMCPlayerGlassRefreshDue(YMCPlayerGlassRefresh *state,double now,bool eligible) {
    if(!state)return false;
    if(!eligible||!isfinite(now)){state->scanning=false;return false;}
    if(!state->scanning||now<state->last||now-state->last>=1.15){
        state->scanning=true;state->last=now;return true;
    }
    return false;
}
