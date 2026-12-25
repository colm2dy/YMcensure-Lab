#include "../YMCLabRules.h"
#include <assert.h>
#include <stdio.h>
static void near(double a,double b){assert(fabs(a-b)<1e-8);}
int main(void){
    near(YMCLabLrcSeconds(0,2,30,2,0.1),2.4);
    near(YMCLabLrcSeconds(1,0,1,1,-1),59.1);
    near(YMCLabLrcSeconds(0,0,0,0,-0.5),0);
    assert(YMCLabLrcSeconds(0,60,0,0,0)<0);
    assert(YMCLabLrcSeconds(0,2,100,2,0)<0);
    assert(YMCLabLrcSeconds(0,2,0,4,0)<0);
    assert(YMCLabLrcSeconds(0,2,0,0,NAN)<0);
    double lines[]={2.4,4.6,4.6,6.1};
    assert(YMCLabActiveLine(lines,4,2.39)==-1);
    assert(YMCLabActiveLine(lines,4,2.4)==0);
    assert(YMCLabActiveLine(lines,4,4.6)==2);
    assert(YMCLabActiveLine(lines,4,99)==3);
    assert(YMCLabActiveLine(lines,0,1)==-1);
    assert(YMCLabActiveLine(lines,4,NAN)==-1);
    near(YMCLabListeningDelta(10,10.25,1),.25);
    near(YMCLabListeningDelta(10,12,0),0);
    near(YMCLabListeningDelta(10,40,1),0);
    near(YMCLabListeningDelta(10,9,1),0);
    for(size_t n=1;n<100;n++)for(ptrdiff_t i=-1;i<(ptrdiff_t)n;i++){
        ptrdiff_t f=YMCLabQueueStep(n,i,1),p=YMCLabQueueStep(n,i,-1);
        assert(f==(i+1<(ptrdiff_t)n?i+1:-1));
        assert(p==(i>0?i-1:-1));
    }
    near(YMCLabFadeDuration(180,120,4),4);
    near(YMCLabFadeDuration(6,10,8),3);
    near(YMCLabFadeDuration(6,10,0),0);
    near(YMCLabFadeProgress(120,122,4),0.5);
    near(YMCLabFadeProgress(120,125,4),1);
    near(YMCLabFadeProgress(120,119,4),0);
    for(int i=0;i<=100;i++){YMCLabFadeGains g=YMCLabCrossfadeGains(i/100.0);assert(g.outgoing>=0&&g.incoming>=0&&g.outgoing+g.incoming<=1.000000001);}
    near(YMCLabCrossfadeGains(0).outgoing,1);near(YMCLabCrossfadeGains(1).incoming,1);
    puts("Lab portable rules: LRC timestamps, active lines, listening time and queue boundaries OK");
    return 0;
}
