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
    puts("PASS native-cover guard: bounded art match, unrelated/flat/transparent rejection, viewport guard, motion/pause/power/accessibility");
}
