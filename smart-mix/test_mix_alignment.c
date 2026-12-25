#include "YMCMixAlignment.h"
#include <stdio.h>
#include <assert.h>

static void pulse(float *e,size_t n,double center,double amp) {
    for(size_t i=0;i<n;i++)e[i]+=(float)(amp*exp(-pow((i-center)/2.0,2)));
}
int main(void) {
    enum{N=240}; float a[N]={0},b[N]={0};
    double positions[]={34,70,113,158,198};
    for(size_t i=0;i<5;i++)pulse(a,N,positions[i],.8+.1*i);
    for(int j=0;j<2;j++) {
        double rate=j?1.05:.95; int lag=j?8:-6;
        for(size_t k=0;k<N;k++)b[k]=0;
        for(size_t i=0;i<5;i++)pulse(b,N,positions[i]/rate+lag,.8+.1*i);
        YMCMixAlignment d=YMCMeasureAlignment(a,N,b,N,rate);
        printf("rate %.2f true lag %d measured %.0fms corr %.3f margin %.3f peaks %u dev %.0fms\n",rate,lag,d.delay*1000,d.correlation,d.margin,d.peakCount,d.maxDeviation*1000);
        assert(d.usable && fabs(d.delay-lag/100.0)<=.01 && d.peakCount>=3);
    }
    // Local timing changes, silence, flat and invalid inputs must fail closed.
    for(size_t k=0;k<N;k++)b[k]=0;
    for(size_t i=0;i<5;i++)pulse(b,N,positions[i]+(i%2?12:-12),1);
    assert(!YMCMeasureAlignment(a,N,b,N,1).usable);
    for(size_t k=0;k<N;k++)b[k]=0;
    assert(!YMCMeasureAlignment(a,N,b,N,1).usable);
    for(size_t k=0;k<N;k++)b[k]=1;
    assert(!YMCMeasureAlignment(b,N,b,N,1).usable);
    b[10]=NAN;
    assert(!YMCMeasureAlignment(a,N,b,N,1).usable);
    puts("alignment: delayed, advanced, drifted, silent, flat and invalid test signals checked");
    return 0;
}
