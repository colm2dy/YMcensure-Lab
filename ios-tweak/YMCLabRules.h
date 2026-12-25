#ifndef YMC_LAB_RULES_H
#define YMC_LAB_RULES_H
#include <stddef.h>
#include <math.h>

// All of these helpers are pure; they are used both by UIKit and the portable tests.
static inline double YMCLabLrcSeconds(unsigned minutes,unsigned seconds,unsigned fraction,unsigned digits,double offset) {
    if(minutes>999||seconds>59||digits>3||!isfinite(offset))return -1;
    unsigned divisor=1;for(unsigned i=0;i<digits;i++)divisor*=10;
    if(fraction>=divisor)return -1;
    offset=fmax(-60,fmin(60,offset));
    return fmax(0,minutes*60.0+seconds+(double)fraction/divisor+offset);
}
static inline ptrdiff_t YMCLabActiveLine(const double *times,size_t count,double seconds) {
    if(!times||!count||!isfinite(seconds)||seconds<0)return -1;
    size_t lo=0,hi=count;
    while(lo<hi){size_t mid=lo+(hi-lo)/2;if(times[mid]<=seconds)lo=mid+1;else hi=mid;}
    return lo?(ptrdiff_t)(lo-1):-1;
}
static inline double YMCLabListeningDelta(double previous,double now,int samePlayingTrack) {
    double d=now-previous;
    return samePlayingTrack&&isfinite(d)&&previous>0&&d>0&&d<=5?d:0;
}
static inline ptrdiff_t YMCLabQueueStep(size_t count,ptrdiff_t current,int offset) {
    if(!count||current< -1||current>=(ptrdiff_t)count)return -1;
    if(current==-1)return offset>0?0:-1;
    ptrdiff_t next=current+(offset>0?1:-1);
    return next>=0&&next<(ptrdiff_t)count?next:-1;
}
// Short tracks cannot be faded for more than half of either recording.
static inline double YMCLabFadeDuration(double outgoing,double incoming,double wanted) {
    if(!isfinite(outgoing)||!isfinite(incoming)||!isfinite(wanted)||outgoing<=0||incoming<=0||wanted<=0)return 0;
    return fmin(8,fmin(wanted,fmin(outgoing/2,incoming/2)));
}
static inline double YMCLabFadeProgress(double start,double position,double length) {
    if(!isfinite(start)||!isfinite(position)||!isfinite(length)||length<=0)return 0;
    return fmax(0,fmin(1,(position-start)/length));
}
typedef struct { double outgoing,incoming; } YMCLabFadeGains;
static inline YMCLabFadeGains YMCLabCrossfadeGains(double progress) {
    if(!isfinite(progress))progress=0;
    progress=fmax(0,fmin(1,progress));const double halfPi=1.5707963267948966;
    double a=cos(progress*halfPi),b=sin(progress*halfPi),headroom=fmax(1,a+b);
    return (YMCLabFadeGains){a/headroom,b/headroom};
}
#endif
