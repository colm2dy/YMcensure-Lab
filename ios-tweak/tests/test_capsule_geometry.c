#include "../YMCCapsuleGeometry.h"
#include <assert.h>
#include <stdio.h>
static void fits(YMCCapsuleArea a,YMCCapsuleSize s,YMCCapsulePoint p) {
    assert(p.x>=a.left && p.y>=a.top && p.x+s.width<=a.right+0.001 && p.y+s.height<=a.bottom+0.001);
    assert(s.width>=0 && s.height>=0 && s.labelWidth>=0);
}
int main(void) {
    YMCCapsuleArea a=YMCCapsuleAvailableArea(393,852,0,0,59,34);
    YMCCapsuleSize s=YMCCapsuleMeasure(a,180,76,true,false);
    assert(s.showBadge && s.height==44 && s.width==316);
    fits(a,s,YMCCapsulePlace(a,s.width,s.height,-100,999,0));
    YMCCapsuleSize dock=YMCCapsuleMeasure(a,180,76,true,true);
    assert(dock.width==44 && dock.height==44 && !dock.showBadge);
    fits(a,dock,YMCCapsulePlace(a,dock.width,dock.height,0,0,-1));
    fits(a,dock,YMCCapsulePlace(a,dock.width,dock.height,0,0,1));
    YMCCapsuleArea landscape=YMCCapsuleAvailableArea(852,393,59,59,0,21);
    YMCCapsulePoint p=YMCCapsulePlace(landscape,dock.width,dock.height,NAN,NAN,-1);
    assert(p.x==63 && p.y==0);
    fits(landscape,dock,p);
    YMCCapsuleArea narrow=YMCCapsuleAvailableArea(180,300,20,20,20,20);
    s=YMCCapsuleMeasure(narrow,250,100,true,false);
    assert(!s.showBadge && s.labelWidth==68 && s.width==132);
    fits(narrow,s,YMCCapsulePlace(narrow,s.width,s.height,99,99,0));
    assert(YMCCapsuleDock(a,200,a.left)==-1 && YMCCapsuleDock(a,200,a.right-200)==1);
    assert(YMCCapsuleDock(a,200,90)==0);
    for(int w=0;w<900;w+=11) for(int h=0;h<850;h+=37) {
        YMCCapsuleArea q=YMCCapsuleAvailableArea(w,h,47,47,44,34);
        YMCCapsuleSize z=YMCCapsuleMeasure(q,250,84,true,false);
        fits(q,z,YMCCapsulePlace(q,z.width,z.height,1e9,-1e9,0));
        z=YMCCapsuleMeasure(q,250,84,true,true);
        fits(q,z,YMCCapsulePlace(q,z.width,z.height,0,0,1));
    }
    puts("Capsule geometry: safe area, dock, narrow display, and invalid saved position OK");
}
