// SPDX-License-Identifier: MIT
#include "../YMCPlayerMenuRow.h"
#include "../YMCAuraCore.h"
#include <assert.h>
#include <stdio.h>
static void portrait(double w,double h) {
    YMCMenuRect r;
    assert(YMCPlayerSlot(w,h,59,34,true,true,false,&r));
    assert(fabs(r.x+r.w/2-w/2)<1e-6 && fabs(r.y+r.h/2-h*.79)<1e-6);
    assert(r.y>=.77*h+1.99 && r.y+r.h<=.81*h-1.99);
    assert(r.h>=28 && r.h<=34 && r.w==86);
    printf("%.2f x %.2f center=%.2f,%.2f height=%.0f bounds=%.4f..%.4f\n",w,h,w/2,r.y+r.h/2,r.h,r.y/h,(r.y+r.h)/h);
}
int main(void) {
    portrait(393,393*2048./943);
    portrait(393,393*1536./707);
    portrait(375,812);portrait(390,844);portrait(393,852);
    portrait(402,874);portrait(430,932);portrait(440,956);
    YMCMenuRect r;
    double bad[][2]={{852,393},{320,568},{375,667},{768,1024},{390,780},{0,0},{NAN,852},{393,INFINITY}};
    for(unsigned i=0;i<sizeof bad/sizeof bad[0];i++)
        assert(!YMCPlayerSlot(bad[i][0],bad[i][1],0,0,true,true,false,&r));
    assert(!YMCPlayerSlot(393,852,59,220,true,true,false,&r));
    assert(!YMCPlayerSlot(393,852,59,34,false,true,false,&r));
    assert(!YMCPlayerSlot(393,852,59,34,true,false,false,&r));
    assert(!YMCPlayerSlot(393,852,59,34,true,true,true,&r));
    for(unsigned bits=0;bits<16;bits++)for(unsigned hits=0;hits<=9;hits++)
        assert(YMCSlotReady(bits&1,bits&2,bits&4,bits&8,hits)==(bits==15 && hits==9));
    YMCSlotStability stable={0};
    assert(!YMCSlotClearForMount(&stable,0,true));
    assert(!YMCSlotClearForMount(&stable,.2,true));
    assert(!YMCSlotClearForMount(&stable,.3,false));
    assert(!YMCSlotClearForMount(&stable,.4,true));
    assert(!YMCSlotClearForMount(&stable,.8,true));
    assert(YMCSlotClearForMount(&stable,.86,true));
    assert(!YMCSlotClearForMount(&stable,.9,false));
    assert(!YMCSlotClearForMount(&stable,1.0,true));
    assert(!YMCSlotClearForMount(&stable,.5,true)); // clock reset
    assert(YMCSlotClearForMount(&stable,1.0,true));
    assert(!YMCSlotClearForMount(&stable,NAN,true));
    YMCAuraMotionState s={true,true,true,true,true,false,false,false};
    assert(YMCAuraPlayback(s,1)==YMCWashMoving);
    s.reduceMotion=true;assert(YMCAuraPlayback(s,1)==YMCWashStill);
    s.reduceMotion=false;s.seriousThermalState=true;assert(YMCAuraPlayback(s,1)==YMCWashStill);
    s.consent=false;assert(YMCAuraPlayback(s,1)==YMCWashNone);
    // Worst case for white text over the badge at 36% tint.
    assert(1.05/(.05+YMCAuraLinear(.065*.64+.36))>=4.5);
    puts("PASS 8 portrait layouts, 12 fallback cases, 160 hit/owner states, stability transitions, motion and contrast");
}
