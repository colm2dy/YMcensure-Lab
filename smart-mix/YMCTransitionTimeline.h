#ifndef YMC_TRANSITION_TIMELINE_H
#define YMC_TRANSITION_TIMELINE_H
#include "YMCSmartMixPlan.h"
#include "YMCMixAlignment.h"
#include <stdint.h>

// All source intervals are [start,end) in decoded file frames.
// Incoming read end includes DSP lookahead; it is not the continuation frame.
// Continuation is a nominal tempo-grid estimate, not an observed sample-exact
// position within a time-pitch DSP unit. No player, seeking, or I/O here.
typedef struct {
    double sampleRate, appliedRate;
    int64_t outgoingStartFrame, outgoingEndFrame;
    int64_t incomingStartFrame, incomingReadEndFrame, incomingContinuationFrame;
    uint32_t outputFrames;
    YMCMixAlignment alignment;
} YMCTransitionTimeline;

static inline bool YMCBuildTransitionTimeline(YMCMixPlan p,double sr,int64_t aLength,int64_t bLength,
                                             uint32_t outputFrames,YMCTransitionTimeline *out) {
    if(!out)return false;
    *out=(YMCTransitionTimeline){0};
    if(!isfinite(sr)||sr<32000||sr>96000||aLength<=0||bLength<=0||
       !isfinite(p.seconds)||p.seconds<.25||p.seconds>4||
       !isfinite(p.incomingRate)||p.incomingRate<.92||p.incomingRate>1.08||
       (!p.beatAligned&&fabs(p.incomingRate-1)>1e-8))return false;
    double a=p.outgoingStart*sr,b=p.incomingStart*sr;
    if(!isfinite(a)||!isfinite(b)||a<0||b<0||a>0x1p52||b>0x1p52||
       outputFrames!=(uint32_t)llround(sr*p.seconds))return false;
    bool stretch=fabs(p.incomingRate-1)>1e-8;
    // AVAudioUnitTimePitch receives a Float32 rate, so account for its rounding.
    // Keep the more conservative of requested and applied rates for read bounds.
    double applied=stretch?(double)(float)p.incomingRate:1.0;
    int64_t startA=llround(a),startB=llround(b);
    int64_t continuation=llround(outputFrames*applied);
    int64_t need=(int64_t)ceil(outputFrames*fmax(p.incomingRate,applied))+(stretch?(int64_t)ceil(.5*sr):0);
    if(need>6*sr||startA>aLength||startB>bLength||outputFrames>aLength-startA||
       need>bLength-startB||continuation>need)return false;
    *out=(YMCTransitionTimeline){
        .sampleRate=sr,.appliedRate=applied,.outgoingStartFrame=startA,.outgoingEndFrame=startA+outputFrames,
        .incomingStartFrame=startB,.incomingReadEndFrame=startB+need,
        .incomingContinuationFrame=startB+continuation,.outputFrames=outputFrames
    };
    return true;
}
#endif
