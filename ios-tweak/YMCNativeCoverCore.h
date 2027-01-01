#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <math.h>
#include <stdlib.h>

// Small, memory-only signature of artwork the host is already displaying.
#define YMCCOVER_SIDE 16
#define YMCCOVER_PIXELS (YMCCOVER_SIDE*YMCCOVER_SIDE)
typedef struct { uint8_t rgba[YMCCOVER_PIXELS*4]; } YMCCoverSample;
typedef struct { double x,y,w,h; } YMCCoverRect;
static inline bool YMCCoverFinite(YMCCoverRect a){
    return isfinite(a.x)&&isfinite(a.y)&&isfinite(a.w)&&isfinite(a.h)&&a.w>0&&a.h>0;
}
static inline bool YMCCoverGeometry(YMCCoverRect r,YMCCoverRect viewport){
    if(!YMCCoverFinite(r)||!YMCCoverFinite(viewport))return false;
    double ratio=r.w/r.h,center=(r.y+r.h*.5-viewport.y)/viewport.h;
    return ratio>=.86&&ratio<=1.16&&r.w>=.43*viewport.w&&r.w<=1.01*viewport.w&&
        r.x>=viewport.x-1&&r.y>=viewport.y-1&&
        r.x+r.w<=viewport.x+viewport.w+1&&r.y+r.h<=viewport.y+viewport.h+1&&center<=.68;
}
static inline bool YMCCoverInformative(const YMCCoverSample *s){
    if(!s)return false;
    double sum=0,sq=0;
    for(size_t i=0;i<YMCCOVER_PIXELS;i++){
        const uint8_t *p=s->rgba+i*4;
        if(p[3]<245)return false;
        // Color/brightness spatial variation, not simply saturation.
        double l=.2126*p[0]+.7152*p[1]+.0722*p[2];
        sum+=l;sq+=l*l;
    }
    double v=sq/YMCCOVER_PIXELS-pow(sum/YMCCOVER_PIXELS,2);
    return v>=100.0;
}
static inline bool YMCCoverMatch(const YMCCoverSample *a,const YMCCoverSample *b){
    if(!YMCCoverInformative(a)||!YMCCoverInformative(b))return false;
    unsigned sum=0,large=0;
    for(size_t i=0;i<YMCCOVER_PIXELS;i++){
        const uint8_t *p=a->rgba+i*4,*q=b->rgba+i*4;
        unsigned d=0;
        for(unsigned j=0;j<3;j++)d+=(unsigned)abs((int)p[j]-(int)q[j]);
        sum+=d; if(d>90)large++;
    }
    return sum<=YMCCOVER_PIXELS*3*10&&large<=YMCCOVER_PIXELS/12;
}
static inline bool YMCCoverMotion(bool visible,bool foreground,bool reduced,bool lowPower,bool hot,double rate){
    return visible&&foreground&&!reduced&&!lowPower&&!hot&&isfinite(rate)&&rate>0&&rate<=4;
}
