#include "YMCOnsetEnvelope.h"
#include "YMCSmartMixPlan.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#define FS 48000
#define SEC 16
#define N (FS*SEC)
#define M (SEC*YMC_ONSET_HZ)
static void impulses(float *left,float *right,double period,double phase) {
    for(double t=phase;t<SEC;t+=period){
        size_t k=(size_t)(t*FS+.5);
        for(unsigned j=0;j<320&&k+j<N;j++){
            // A short engineering test impulse, not a recording or song.
            float v=(float)(.65*exp(-(double)j/48.0)*(j%2?1:-1));
            left[k+j]=v;right[k+j]=-v;
        }
    }
}
int main(void){
    float *left=calloc(N,sizeof(float)),*right=calloc(N,sizeof(float));
    assert(left&&right);
    float env[M],split[M],next[M];
    impulses(left,right,.50,.12);
    YMCOnsetExtractor a,b;const float *planes[2]={left,right};
    assert(YMCOnsetInit(&a,FS,2,env,M));
    assert(YMCOnsetFeed(&a,planes,N)&&a.written==M);
    assert(YMCOnsetInit(&b,FS,2,split,M));
    for(size_t off=0;off<N;){size_t n=N-off<777?N-off:777; const float *p[2]={left+off,right+off};assert(YMCOnsetFeed(&b,p,n));off+=n;}
    assert(b.written==M && !memcmp(env,split,sizeof(env)));
    YMCBeatGrid ga=YMCBeatGridEstimate(env,M,YMC_ONSET_HZ);
    assert(ga.confidence>.65&&fabs(ga.period-.50)<.011&&fabs(ga.phase-.12)<.03);
    memset(left,0,N*sizeof(float));memset(right,0,N*sizeof(float));
    impulses(left,right,.52,.16);
    assert(YMCOnsetInit(&a,FS,2,next,M)&&YMCOnsetFeed(&a,planes,N));
    YMCBeatGrid gb=YMCBeatGridEstimate(next,M,YMC_ONSET_HZ);
    assert(gb.confidence>.65&&fabs(gb.period-.52)<.011&&fabs(gb.phase-.16)<.03);
    YMCMixPlan p=YMCMixPlanForGrids(16,16,ga,gb);
    assert(p.beatAligned&&fabs(p.incomingRate-1.04)<.03);
    memset(left,0,N*sizeof(float));memset(right,0,N*sizeof(float));
    assert(YMCOnsetInit(&a,FS,2,env,M)&&YMCOnsetFeed(&a,planes,N));
    assert(YMCBeatGridEstimate(env,M,YMC_ONSET_HZ).confidence==0);
    for(size_t j=0;j<N;j++) { left[j]=(float)(.2*sin(2*3.14159265358979323846*440*j/FS)); right[j]=left[j]; }
    assert(YMCOnsetInit(&a,FS,2,env,M)&&YMCOnsetFeed(&a,planes,N));
    assert(YMCBeatGridEstimate(env,M,YMC_ONSET_HZ).confidence<.60);
    memset(left,0,N*sizeof(float));memset(right,0,N*sizeof(float));
    left[1]=NAN;assert(YMCOnsetInit(&a,FS,2,env,M)&&!YMCOnsetFeed(&a,planes,100));
    left[1]=0;assert(YMCOnsetInit(&a,FS,2,env,1)&&!YMCOnsetFeed(&a,planes,FS));
    free(left);free(right);
    printf("PASS: PCM impulses, opposite stereo phase, chunk invariance, 120/115.4 BPM, silence, invalid input and capacity\n");
}
