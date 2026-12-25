#include "YMCTransitionTimeline.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    YMCTransitionTimeline t;
    YMCMixPlan p={.500011,.100011,2,1,false};
    assert(YMCBuildTransitionTimeline(p,48000,200000,200000,96000,&t));
    assert(t.outgoingStartFrame==24001 && t.outgoingEndFrame==120001 &&
           t.incomingStartFrame==4801 && t.incomingReadEndFrame==100801 &&
           t.incomingContinuationFrame==100801 && t.outputFrames==96000);
    p=(YMCMixPlan){1,0,2,1.04,true};
    assert(YMCBuildTransitionTimeline(p,48000,144000,200000,96000,&t));
    assert(t.outgoingEndFrame==144000 && t.incomingContinuationFrame==99840 &&
           t.incomingReadEndFrame>=123840 && t.incomingReadEndFrame<=123841);
    int64_t exact=t.incomingReadEndFrame;
    assert(YMCBuildTransitionTimeline(p,48000,144000,exact,96000,&t));
    assert(!YMCBuildTransitionTimeline(p,48000,144000,exact-1,96000,&t) && !t.outputFrames);
    assert(!YMCBuildTransitionTimeline(p,48000,143999,exact,96000,&t));
    assert(!YMCBuildTransitionTimeline(p,48000,144000,exact,95999,&t));
    p.incomingRate=.95;
    assert(YMCBuildTransitionTimeline(p,48000,144000,200000,96000,&t));
    assert(t.incomingContinuationFrame==91200 && t.incomingReadEndFrame>=115200);
    p.incomingStart=NAN; assert(!YMCBuildTransitionTimeline(p,48000,144000,200000,96000,&t));
    p.incomingStart=1e100; assert(!YMCBuildTransitionTimeline(p,48000,144000,200000,96000,&t));
    p.incomingStart=-.000001; assert(!YMCBuildTransitionTimeline(p,48000,144000,200000,96000,&t));
    puts("PASS: rounded source intervals, requested output count, nominal continuation, DSP lookahead and fail-closed bounds");
}
