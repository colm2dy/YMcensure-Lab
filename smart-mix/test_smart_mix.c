#include "YMCSmartMixPlan.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static void pulse(float *v,size_t n,size_t period,size_t phase) {
    memset(v,0,n*sizeof(float));
    for(size_t i=phase;i<n;i+=period){v[i]=1; if(i+1<n)v[i+1]=.4f;}
}
int main(void){
    float a[1600],b[1600],quiet[1600]={0};pulse(a,1600,50,12);pulse(b,1600,52,16);
    YMCBeatGrid ga=YMCBeatGridEstimate(a,1600,100),gb=YMCBeatGridEstimate(b,1600,100);
    assert(fabs(ga.period-.50)<.011&&ga.confidence>.8);
    assert(fabs(gb.period-.52)<.011&&gb.confidence>.8);
    assert(fabs(ga.phase-.12)<.02&&fabs(gb.phase-.16)<.02);
    YMCMixPlan p=YMCMixPlanForGrids(16,16,ga,gb);
    assert(p.beatAligned&&fabs(p.incomingRate-1.04)<.03&&fabs(p.seconds-2)<.05);
    assert(p.outgoingStart>=0&&p.outgoingStart+p.seconds<=16&&p.incomingStart+p.seconds*p.incomingRate<=16);
    assert(YMCBeatGridEstimate(quiet,1600,100).confidence==0);
    assert(YMCBeatGridEstimate(a,100,100).confidence==0);
    quiet[1]=NAN;assert(YMCBeatGridEstimate(quiet,1600,100).confidence==0);
    assert(!YMCMixPlanForGrids(16,16,ga,(YMCBeatGrid){.8,0,.9}).beatAligned);
    assert(!YMCMixPlanForGrids(1,1,ga,gb).beatAligned);
    assert(!YMCMixPlanForGrids(NAN,16,ga,gb).beatAligned);
    for(int i=0;i<=1000;i++){YMCMixGains g=YMCMixGainsAt(i/1000.0);assert(g.outgoing>=0&&g.incoming>=0&&g.outgoing+g.incoming<=1.00000001);}
    assert(YMCMixGainsAt(0).outgoing==1&&fabs(YMCMixGainsAt(1).incoming-1)<1e-9);
    printf("PASS: synthetic 120/115.4 BPM onset grids, phase, transition bounds, safe fallback and bounded gain\n");
}
