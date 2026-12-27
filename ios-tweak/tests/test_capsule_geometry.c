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
    // Large text: keep the original closed target, but size an expanded
    // reading lens around the actual measured line(s) and optional chip.
    YMCCapsuleSize line=YMCCapsuleReadingSize(a,121.2,45.1,74,true);
    assert(line.height==54 && line.labelWidth==122 && line.showBadge);
    assert(line.width==36+122+10+74+27);
    fits(a,line,YMCCapsulePlace(a,line.width,line.height,1e6,1e6,1));
    YMCCapsuleSize two=YMCCapsuleReadingSize(a,220,89,85,true);
    assert(two.height==97 && two.width==49+220+49 && !two.showBadge);
    assert(YMCCapsuleReadingWidth(a,97)==385-98);
    // On a 393 pt canvas large text can leave only 3 pt of horizontal travel.
    // Its vertical relocation must not accidentally collapse the whole lens.
    YMCCapsuleSize wide=YMCCapsuleReadingSize(a,284,89,0,false);
    assert(wide.width==382 && a.right-a.left-wide.width==3);
    assert(YMCCapsuleDockAfterDrag(a,wide.width,5.5,0,0,100)==0);
    assert(YMCCapsuleDockAfterDrag(a,wide.width,7,1,5,100)==1);
    assert(YMCCapsuleDockAfterDrag(a,wide.width,7,0,20,3)==1);
    assert(YMCCapsuleDockAfterDrag(a,wide.width,4,0,-20,3)==-1);
    assert(YMCCapsuleDockAfterDrag(a,200,a.left,0,0,100)==-1);
    assert(YMCCapsuleDockAfterDrag(a,200,90,0,0,100)==0);
    assert(YMCCapsuleReadingSize(a,999,44,0,false).width==0);
    assert(YMCCapsuleReadingSize(a,20,999,0,false).width==0);
    assert(YMCCapsuleReadingSize(a,NAN,30,0,false).width==0);
    assert(YMCCapsuleReadingSize(a,30,INFINITY,0,false).width==0);
    for(int w=0;w<900;w+=11)for(int h=0;h<850;h+=37){
        YMCCapsuleArea q=YMCCapsuleAvailableArea(w,h,47,47,44,34);
        YMCCapsuleSize m=YMCCapsuleReadingSize(q,129.25,69.5,84,true);
        if(m.width){
            assert(m.labelWidth==130 && m.height>=78);
            assert(YMCCapsuleReadingLeading(m.height)+m.labelWidth<=m.width);
            fits(q,m,YMCCapsulePlace(q,m.width,m.height,1e9,-1e9,0));
        }else{
            m=YMCCapsuleMeasure(q,0,0,false,true);
            assert(m.width<=44 && m.height<=44 && !m.showBadge);
        }
    }
    puts("Capsule geometry: safe area, dock, narrow display, and invalid saved position OK");
}
