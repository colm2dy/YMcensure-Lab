#ifndef YMC_BACKDROP_TONE_H
#define YMC_BACKDROP_TONE_H
#include <math.h>
#include <stdint.h>
#include "YMCLayoutMetrics.h"
// Low-resolution, two box-blur passes followed by luminance-constrained grading.
// This is an artwork-derived color field, not a live replacement of host UI.
static inline void ymc_grade(float r,float g,float b,uint8_t out[4]) {
    float l=.2126f*r+.7152f*g+.0722f*b;
    float target=.23f+.16f*l;
    float gain=target/fmaxf(l,.045f);
    float mix[3]={r,g,b};
    for(int k=0;k<3;k++) mix[k]=fminf(.58f,fmaxf(.045f,.74f*mix[k]*gain+.26f*target));
    float lum=0; const float weights[]={.2126f,.7152f,.0722f};
    for(int k=0;k<3;k++){
        float c=mix[k];float linear=c<=.04045f?c/12.92f:powf((c+.055f)/1.055f,2.4f);
        lum+=weights[k]*linear;
    }
    float scale=lum>.14f?sqrtf(.14f/lum):1.f;
    for(int k=0;k<3;k++)out[k]=(uint8_t)lrintf(fminf(1,mix[k]*scale)*255.f);
    out[3]=255;
}
static inline void ymc_blur_pass(const uint8_t *src,uint8_t *dst,int n,int radius,bool vertical) {
    for(int y=0;y<n;y++) for(int x=0;x<n;x++) {
        unsigned sum[3]={0,0,0};
        for(int d=-radius;d<=radius;d++){
            int px=vertical?x:x+d,py=vertical?y+d:y;
            if(px<0)px=0;
            if(px>=n)px=n-1;
            if(py<0)py=0;
            if(py>=n)py=n-1;
            for(int k=0;k<3;k++)sum[k]+=src[((py*n+px)*4)+k];
        }
        for(int k=0;k<3;k++)dst[(y*n+x)*4+k]=(uint8_t)(sum[k]/(2*radius+1));
        dst[(y*n+x)*4+3]=255;
    }
}
#endif
