#ifndef YMC_MENU_PRESET_H
#define YMC_MENU_PRESET_H
#include <math.h>
#include <stdbool.h>

// Only appearance parameters, never track/database/account information.
typedef struct {
    double transparency;
    int dock;
    bool hasPosition;
    double x,y;
} YMCMenuPreset;
static inline bool YMCMenuPresetValid(YMCMenuPreset p) {
    return isfinite(p.transparency)&&p.transparency>=0&&p.transparency<=1&&
        p.dock>=-1&&p.dock<=1&&(!p.hasPosition||
        (isfinite(p.x)&&isfinite(p.y)&&p.x>=0&&p.x<=1&&p.y>=0&&p.y<=1));
}
static inline YMCMenuPreset YMCMenuPresetDefault(void) {
    return (YMCMenuPreset){.transparency=.5,.dock=0,.hasPosition=false,.x=0,.y=0};
}
#endif
