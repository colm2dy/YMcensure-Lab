#include "../YMCNativeCoverCore.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
int main(void){
    YMCCoverSample art={0},near={0},wrong={0},flat={0};
    for(size_t i=0;i<YMCCOVER_PIXELS;i++){
        uint8_t v=(i%16<8) ? 30 : 190;
        art.rgba[i*4]=v;art.rgba[i*4+1]=255-v;art.rgba[i*4+2]=v;art.rgba[i*4+3]=255;
        near.rgba[i*4]=v+2;near.rgba[i*4+1]=255-v-3;near.rgba[i*4+2]=v+5;near.rgba[i*4+3]=255;
        wrong.rgba[i*4]=255-v;wrong.rgba[i*4+1]=v;wrong.rgba[i*4+2]=255-v;wrong.rgba[i*4+3]=255;
        flat.rgba[i*4]=flat.rgba[i*4+1]=flat.rgba[i*4+2]=120;flat.rgba[i*4+3]=255;
    }
    assert(YMCCoverMatch(&art,&near)&&YMCCoverMatch(&art,&art));
    assert(!YMCCoverMatch(&art,&wrong)&&!YMCCoverMatch(&flat,&flat));
    near.rgba[3]=0;assert(!YMCCoverMatch(&art,&near));
    YMCCoverRect vp={0,0,440,956};
    assert(YMCCoverGeometry((YMCCoverRect){35,135,370,370},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){20,700,400,200},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){0,0,440,956},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){20,200,60,60},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){-30,180,400,400},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){20,600,390,390},vp));
    assert(!YMCCoverGeometry((YMCCoverRect){NAN,0,350,350},vp));
    for(unsigned flags=0;flags<32;flags++){
        bool v=flags&1,f=flags&2,r=flags&4,l=flags&8,h=flags&16;
        assert(YMCCoverMotion(v,f,r,l,h,1)==(flags==3));
        assert(!YMCCoverMotion(v,f,r,l,h,0)&&!YMCCoverMotion(v,f,r,l,h,NAN));
    }
    assert(YMCCoverActivityFor(false,true,false,false,false,1)==YMCCoverPlayerInactive);
    assert(YMCCoverActivityFor(true,true,true,false,false,1)==YMCCoverMotionReduced);
    assert(YMCCoverActivityFor(true,true,false,true,false,1)==YMCCoverLowPower);
    assert(YMCCoverActivityFor(true,true,false,false,true,1)==YMCCoverThermal);
    assert(YMCCoverActivityFor(true,true,false,false,false,NAN)==YMCCoverRateUnavailable);
    assert(YMCCoverActivityFor(true,true,false,false,false,4.1)==YMCCoverRateUnavailable);
    assert(YMCCoverActivityFor(true,true,false,false,false,-1)==YMCCoverRateUnavailable);
    assert(YMCCoverActivityFor(true,true,false,false,false,0)==YMCCoverPaused);
    assert(YMCCoverActivityFor(true,true,false,false,false,4)==YMCCoverActive);

    YMCCoverRetry retry={0};
    // Initial eligible root starts work even when monotonic clock is near zero.
    assert(YMCCoverSampleDue(&retry,false,false,0));
    assert(YMCCoverScanDue(&retry,false,0));
    YMCCoverSampleAttempt(&retry,0);
    assert(!YMCCoverSampleDue(&retry,false,false,2.999));
    assert(YMCCoverSampleDue(&retry,false,false,3));
    YMCCoverSampleAttempt(&retry,10);
    YMCCoverScanAttempt(&retry,10);
    YMCCoverScanResult(&retry,true);
    assert(!YMCCoverScanDue(&retry,false,10.4));
    assert(YMCCoverScanDue(&retry,true,10.4)); // geometry/appearance invalidation
    assert(YMCCoverSampleDue(&retry,true,true,10.4)); // changed layer image
    assert(!YMCCoverSampleDue(&retry,false,true,20)); // no needless periodic reads when matched

    // A reused artwork wrapper with a new image can eventually recover after
    // mismatches; resampling is bounded and doesn't permanently cache old art.
    YMCCoverScanResult(&retry,false);
    assert(!YMCCoverSampleDue(&retry,false,true,12.999));
    assert(YMCCoverSampleDue(&retry,false,true,13));
    for(unsigned i=0;i<100;i++)YMCCoverScanResult(&retry,false);
    assert(retry.misses==8);
    assert(!YMCCoverScanDue(&retry,false,12.39));
    assert(YMCCoverScanDue(&retry,false,12.41));

    // Paused/inactive/disabled/native-art or missing-art paths clear this
    // same state. Resume after 0.1s must not inherit the 2.4s old backoff.
    YMCCoverRetryReset(&retry);
    assert(retry.misses==0&&!retry.sampled&&!retry.scanned);
    assert(YMCCoverSampleDue(&retry,false,false,10.1));
    assert(YMCCoverScanDue(&retry,false,10.1));
    YMCCoverSampleAttempt(&retry,10.1);
    YMCCoverScanAttempt(&retry,10.1);
    YMCCoverScanResult(&retry,true);
    assert(!YMCCoverScanDue(&retry,false,10.2));
    assert(YMCCoverScanDue(&retry,false,10.71));
    puts("PASS native-cover guard + lifecycle: unique art/viewport/eligibility, immediate resume, invalidation, bounded stale-art resample/backoff");
}
