#ifndef YMC_SMART_MIX_PLAN_H
#define YMC_SMART_MIX_PLAN_H
#include <float.h>
#include <math.h>
#include <stdbool.h>
#include <stddef.h>

typedef struct { double period, phase, confidence; } YMCBeatGrid;
typedef struct { double outgoingStart, incomingStart, seconds, incomingRate; bool beatAligned; } YMCMixPlan;
typedef struct { double outgoing, incoming; } YMCMixGains;

// Autocorrelation alone can rate a short rhythmic island highly even when
// the head or tail of a mostly silent analysis window has no beat evidence.
// Require separated near-grid transients throughout the window, and at both
// edges, before advertising a beat grid. This is a conservative diagnostic
// gate; syncopation, sparse introductions/outros and tempo changes may fall
// back to the ordinary non-tempo transition.
static inline bool YMCBeatGridHasCoverage(const float *e,size_t n,double hz,
                                          size_t lag,double phaseFrames,double mean,double peak) {
    const double tolerance=fmin(.08*hz,.15*lag);
    const double threshold=fmax(1e-9,.12*peak);
    size_t total=0,hits=0,firstHits=0,tailTotal=0;
    unsigned recent=0;
    // The planner overlaps four beats. Count those actual edge cycles as
    // evidence, even near window boundaries: clip each search to the samples
    // available instead of silently skipping a missing first/last onset.
    // The terminal beat is the end of the overlap, not its fourth onset.
    // Use the four centers preceding the terminal beat for outgoing evidence.
    // Match the planner's endpoint snap at floating-point roundoff only.
    const double roundoff=fmin(1e-9*hz,4*DBL_EPSILON*n);
    for(size_t cycle=0;;cycle++){
        const double center=phaseFrames+(double)cycle*lag;
        if(center>=n)break;
        size_t lo=(size_t)ceil(fmax(0,center-tolerance));
        size_t hi=(size_t)floor(fmin(n-1,center+tolerance));
        bool hit=false;
        for(size_t i=lo;i<=hi;i++){
            if(e[i]-mean>=threshold){hit=true;break;}
        }
        if(total<4&&hit)++firstHits;
        ++total;if(hit)++hits;
        if(center+lag<=n+roundoff){
            ++tailTotal;
            recent=((recent<<1)|(hit?1u:0u))&15u;
        }
    }
    unsigned lastHits=(recent&1u)+((recent>>1)&1u)+((recent>>2)&1u)+((recent>>3)&1u);
    return total>=4 && tailTotal>=4 && hits*5>=total*3 && firstHits>=3 && lastHits>=3;
}

static inline double YMCOnsetCorrelation(const float *e,size_t n,size_t lag,double mean) {
    double cross=0,aa=0,bb=0;
    for(size_t i=lag;i<n;i++){double a=e[i]-mean,b=e[i-lag]-mean;cross+=a*b;aa+=a*a;bb+=b*b;}
    return aa*bb>0?cross/sqrt(aa*bb):NAN;
}

// A periodic onset-strength envelope (not audio samples). No network or decoding.
// Input frame rate is Hz; phase is the first estimated beat relative to this window.
static inline YMCBeatGrid YMCBeatGridEstimate(const float *e,size_t n,double hz) {
    YMCBeatGrid bad={0,0,0};
    if (!e || !isfinite(hz) || hz<25 || hz>200 || n<(size_t)(hz*5) || n>(size_t)(hz*180)) return bad;
    double mean=0, energy=0;
    for(size_t i=0;i<n;i++){ if(!isfinite(e[i])||e[i]<0) return bad; mean+=e[i]; }
    mean/=n;
    for(size_t i=0;i<n;i++){double x=e[i]-mean;energy+=x*x;}
    if(energy<1e-8) return bad;
    size_t minLag=(size_t)ceil(hz*60/175),maxLag=(size_t)floor(hz*60/65);
    double best=-1, bestCorr=0;size_t lag=0;
    for(size_t k=minLag;k<=maxLag;k++){
        double corr=YMCOnsetCorrelation(e,n,k,mean);
        if(!isfinite(corr))continue;
        double bpm=60*hz/k;
        // Prefer conventional half/double-time interpretation only when nearly tied.
        double score=corr-0.045*fabs(log(bpm/120));
        if(score>best){best=score;bestCorr=corr;lag=k;}
    }
    if(!lag||bestCorr<0.42)return bad;
    bool shorter=false;
    for(;;){
        double sum=0,s=0,c=0,peak=0;
        for(size_t i=0;i<n;i++){
            double w=fmax(0,e[i]-mean),a=2*3.14159265358979323846*(i%lag)/(double)lag;
            sum+=w;s+=w*sin(a);c+=w*cos(a);peak=fmax(peak,w);
        }
        double concentration=sum>0?hypot(s,c)/sum:0;
        // A nearly tied double-period autocorrelation can win the tempo
        // preference but cancel opposite-phase onsets. Retry only its exact
        // shorter harmonic, not arbitrary lower-scoring grids or coverage
        // failures. Require very strong evidence on the shorter grid.
        if(concentration<0.30&&!shorter&&lag%2==0&&lag/2>=minLag&&bestCorr>=.90){
            const double corr=YMCOnsetCorrelation(e,n,lag/2,mean);
            if(isfinite(corr)&&corr>=.90&&corr>=bestCorr-.005){
                lag/=2;bestCorr=corr;shorter=true;continue;
            }
        }
        if(concentration<(shorter?.80:.30))return bad;
        double angle=atan2(s,c);if(angle<0)angle+=2*3.14159265358979323846;
        double phaseFrames=angle*lag/(2*3.14159265358979323846);
        if(!YMCBeatGridHasCoverage(e,n,hz,lag,phaseFrames,mean,peak))return bad;
        return (YMCBeatGrid){lag/hz,phaseFrames/hz,fmin(bestCorr,concentration)};
    }
}

static inline YMCMixPlan YMCMixPlanForGrids(double aDuration,double bDuration,YMCBeatGrid a,YMCBeatGrid b) {
    YMCMixPlan fallback={0,0,0,1,false};
    if(!isfinite(aDuration)||!isfinite(bDuration)||aDuration<1||bDuration<1)return fallback;
    fallback.seconds=fmin(3,fmin(aDuration/2,bDuration/2));
    fallback.outgoingStart=aDuration-fallback.seconds;
    if(!isfinite(a.period)||!isfinite(b.period)||!isfinite(a.phase)||!isfinite(b.phase)||
       a.period<.32||a.period>1||b.period<.32||b.period>1||a.phase<0||b.phase<0||
       a.phase>=a.period||b.phase>=b.period||a.confidence<.60||b.confidence<.60||
       !isfinite(a.confidence)||!isfinite(b.confidence))return fallback;
    double rate=b.period/a.period;
    if(rate<.92||rate>1.08)return fallback;
    const double position=(aDuration-a.phase)/a.period;
    double endBeat=a.phase+floor(position)*a.period;
    // A real sample-frame boundary can round to 186.99999999999997 beats.
    // Snap only to a numerically identical endpoint, not to an audible window.
    const double nearestEnd=a.phase+round(position)*a.period;
    const double roundoff=fmin(1e-9,4*DBL_EPSILON*aDuration);
    if(isfinite(nearestEnd)&&fabs(nearestEnd-aDuration)<=roundoff)endBeat=aDuration;
    double length=4*a.period,start=endBeat-length,in=b.phase;
    if(start<0||in+length*rate>bDuration||endBeat>aDuration+1e-8||in>.8)return fallback;
    // Subtracting and re-adding the overlap may round up by one ULP.
    if(start+length>aDuration)start=nextafter(start,0.0);
    return (YMCMixPlan){start,in,length,rate,true};
}

// Peak-safe equal-power-shaped law. Normalize overlapping gain sum <=1 for
// correlated signals; do not make a promise of perceptual loudness normalization.
static inline YMCMixGains YMCMixGainsAt(double progress) {
    double p=isfinite(progress)?fmax(0,fmin(1,progress)):0;
    const double halfPi=1.57079632679489661923;
    double a=cos(p*halfPi),b=sin(p*halfPi),sum=fmax(1,a+b);
    return (YMCMixGains){a/sum,b/sum};
}
#endif
