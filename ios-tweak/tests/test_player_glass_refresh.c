#include "../YMCPlayerMenuRow.h"
#include <assert.h>
#include <float.h>
#include <stdio.h>
int main(void){
    YMCMenuRect window={0,0,393,852}, full=window;
    for(unsigned flags=0;flags<16;flags++)
        assert(YMCPlayerGlassScopeVisible(full,window,flags&1,flags&2,flags&4,flags&8)==(flags==15));
    // Known device snapshot: retained player begins at y=83% and intersects
    // only the bottom of the window. It must not be mistaken for fullscreen.
    assert(!YMCPlayerGlassScopeVisible((YMCMenuRect){0,852*.83,393,852},window,1,1,1,1));
    assert(!YMCPlayerGlassScopeVisible((YMCMenuRect){393*.20,0,393,852},window,1,1,1,1));
    assert(YMCPlayerGlassScopeVisible((YMCMenuRect){0,65,393,852},window,1,1,1,1));
    assert(!YMCPlayerGlassScopeVisible((YMCMenuRect){0,-900,393,852},window,1,1,1,1));
    assert(!YMCPlayerGlassScopeVisible((YMCMenuRect){NAN,0,393,852},window,1,1,1,1));
    assert(!YMCPlayerGlassScopeVisible((YMCMenuRect){DBL_MAX,0,DBL_MAX,852},window,1,1,1,1));
    assert(!YMCPlayerGlassScopeVisible(full,(YMCMenuRect){0,0,0,852},1,1,1,1));
    YMCPlayerGlassRefresh r={0};
    assert(!YMCPlayerGlassRefreshDue(&r,0,false));
    assert(YMCPlayerGlassRefreshDue(&r,.4,true));
    assert(!YMCPlayerGlassRefreshDue(&r,.8,true));
    assert(!YMCPlayerGlassRefreshDue(&r,1.2,true));
    assert(YMCPlayerGlassRefreshDue(&r,1.6,true));
    assert(!YMCPlayerGlassRefreshDue(&r,1.7,false));
    assert(YMCPlayerGlassRefreshDue(&r,1.8,true)); // a newly eligible owner
    assert(!YMCPlayerGlassRefreshDue(&r,1.9,true));
    assert(!YMCPlayerGlassRefreshDue(&r,NAN,true));
    assert(YMCPlayerGlassRefreshDue(&r,2,true));
    assert(YMCPlayerGlassRefreshDue(&r,1,true)); // clock reset
    assert(!YMCPlayerGlassRefreshDue(NULL,1,true));
    puts("PASS player row scope (16 lifecycle combinations, observed minimized geometry, nonfinite/offscreen rejection) and bounded refresh transitions");
}
