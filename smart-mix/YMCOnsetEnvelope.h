#ifndef YMC_ONSET_ENVELOPE_H
#define YMC_ONSET_ENVELOPE_H

#include <math.h>
#include <stddef.h>
#include <stdbool.h>
#include <string.h>

#define YMC_ONSET_HZ 100
#define YMC_ONSET_MAX_CHANNELS 8
typedef struct {
    double sampleRate, phase, alpha, low[YMC_ONSET_MAX_CHANNELS];
    double energyLow, energyHigh, previousLow, previousHigh;
    unsigned channels, samples;
    float *output;
    size_t written, capacity;
    bool valid;
} YMCOnsetExtractor;

static inline bool YMCOnsetInit(YMCOnsetExtractor *x, double hz, unsigned channels, float *out, size_t cap) {
    if(!x)return false;
    memset(x,0,sizeof(*x));
    if(!isfinite(hz)||hz<8000||hz>192000||channels<1||channels>YMC_ONSET_MAX_CHANNELS||!out||!cap)return false;
    x->sampleRate=hz;x->channels=channels;x->output=out;x->capacity=cap;
    x->alpha=1-exp(-2*3.14159265358979323846*180.0/hz);x->valid=true;
    return true;
}

// Causal, chunk-invariant onset envelope; energy per channel prevents stereo phase cancellation.
// Fixed storage, no file/network access, no output audio. Frame rate is 100 Hz.
static inline bool YMCOnsetFeed(YMCOnsetExtractor *x, const float *const *planes, size_t frames) {
    if(!x||!x->valid||!planes)return false;
    for(unsigned c=0;c<x->channels;c++)if(!planes[c])return x->valid=false;
    for(size_t i=0;i<frames;i++) {
        for(unsigned c=0;c<x->channels;c++){
            double v=planes[c][i];if(!isfinite(v))return x->valid=false;
            v=fmax(-4,fmin(4,v));
            x->low[c]+=x->alpha*(v-x->low[c]);
            double high=v-x->low[c];
            x->energyLow+=x->low[c]*x->low[c];
            x->energyHigh+=high*high;
        }
        x->samples++;x->phase+=YMC_ONSET_HZ;
        if(x->phase>=x->sampleRate){
            double denom=(double)x->samples*x->channels;
            double lo=log1p(1000*x->energyLow/denom),hi=log1p(1000*x->energyHigh/denom);
            double onset=.65*fmax(0,lo-x->previousLow)+.35*fmax(0,hi-x->previousHigh);
            if(x->written>=x->capacity)return x->valid=false;
            x->output[x->written++]=(float)onset;
            x->previousLow=lo;x->previousHigh=hi;
            x->energyLow=x->energyHigh=0;x->samples=0;x->phase-=x->sampleRate;
        }
    }
    return true;
}
#endif
