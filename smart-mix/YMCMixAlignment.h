#ifndef YMC_MIX_ALIGNMENT_H
#define YMC_MIX_ALIGNMENT_H
#include <math.h>
#include <stdbool.h>
#include <stdlib.h>
#include <stddef.h>

#define YMC_ALIGN_HZ 100
#define YMC_ALIGN_MAX 600
#define YMC_ALIGN_LAG 25

typedef struct {
    double delay, correlation, margin, maxDeviation;
    unsigned peakCount;
    bool usable;
} YMCMixAlignment;

static inline double YMCAlignInterpolate(const float *e,size_t n,double i) {
    if(i<0||i>n-1)return 0;
    size_t k=(size_t)i;
    return k+1<n?e[k]+(i-k)*(e[k+1]-e[k]):e[k];
}

// Match the input's time-scaled onset envelope against the actual rendered
// output. Bounded +/-250ms search; require several distinct peaks, a unique
// correlation maximum and small per-peak deviations. No audio or file access.
static inline YMCMixAlignment YMCMeasureAlignment(const float *source,size_t ns,
                                  const float *rendered,size_t nr,double rate) {
    YMCMixAlignment result={0,0,0,0,0,false};
    if(!source||!rendered||ns<100||nr<100||ns>YMC_ALIGN_MAX||nr>YMC_ALIGN_MAX||
       !isfinite(rate)||rate<.92||rate>1.08)return result;
    for(size_t i=0;i<ns;i++)if(!isfinite(source[i])||source[i]<0)return result;
    for(size_t i=0;i<nr;i++)if(!isfinite(rendered[i])||rendered[i]<0)return result;
    size_t lo=YMC_ALIGN_LAG,hi=nr-YMC_ALIGN_LAG;
    size_t sourceLimit=(size_t)floor((ns-1)/rate)+1;
    if(hi>sourceLimit)hi=sourceLimit;
    if(hi<=lo+45)return result;
    double expected[YMC_ALIGN_MAX]={0},maxSource=0,maxOutput=0,energy=0;
    for(size_t i=lo;i<hi;i++){
        expected[i]=YMCAlignInterpolate(source,ns,i*rate);
        maxSource=fmax(maxSource,expected[i]);energy+=expected[i]*expected[i];
    }
    for(size_t i=0;i<nr;i++)maxOutput=fmax(maxOutput,rendered[i]);
    if(maxSource<1e-5||maxOutput<1e-5||energy<1e-6)return result;
    size_t peaks[YMC_ALIGN_MAX];unsigned peakCount=0;
    for(size_t i=lo+1;i+1<hi;i++){
        if(expected[i]>=maxSource*.25&&expected[i]>expected[i-1]&&expected[i]>=expected[i+1]){
            // Collapse neighbouring peaks; keep the strongest within 100ms.
            if(peakCount&&i-peaks[peakCount-1]<10) {
                if(expected[i]>expected[peaks[peakCount-1]])peaks[peakCount-1]=i;
            }else peaks[peakCount++]=i;
        }
    }
    result.peakCount=peakCount;
    if(peakCount<3)return result;
    double correlations[2*YMC_ALIGN_LAG+1],best=-1;int bestLag=0;
    for(int lag=-YMC_ALIGN_LAG;lag<=YMC_ALIGN_LAG;lag++){
        double cross=0,bb=0;
        for(size_t i=lo;i<hi;i++){
            double b=rendered[(int)i+lag];cross+=expected[i]*b;bb+=b*b;
        }
        double score=bb>1e-10?cross/sqrt(energy*bb):0;
        correlations[lag+YMC_ALIGN_LAG]=score;
        if(score>best){best=score;bestLag=lag;}
    }
    double alternate=0;
    for(int lag=-YMC_ALIGN_LAG;lag<=YMC_ALIGN_LAG;lag++)
        if(abs(lag-bestLag)>4)alternate=fmax(alternate,correlations[lag+YMC_ALIGN_LAG]);
    result.delay=bestLag/(double)YMC_ALIGN_HZ;
    result.correlation=fmax(0,fmin(1,best));
    result.margin=fmax(0,best-alternate);
    double maxDev=0;bool peaksMatched=true;
    for(unsigned p=0;p<peakCount;p++){
        int center=(int)peaks[p]+bestLag,hit=center;
        double maxAt=0;
        for(int j=center-5;j<=center+5;j++){
            if(j>=0&&(size_t)j<nr&&rendered[j]>maxAt){maxAt=rendered[j];hit=j;}
        }
        if(maxAt<maxOutput*.18)peaksMatched=false;
        maxDev=fmax(maxDev,abs(hit-center)/(double)YMC_ALIGN_HZ);
    }
    result.maxDeviation=maxDev;
    result.usable=best>=.60&&result.margin>=.10&&abs(bestLag)<YMC_ALIGN_LAG&&peaksMatched&&maxDev<=.03;
    return result;
}
#endif
