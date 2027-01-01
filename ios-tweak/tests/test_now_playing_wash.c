// SPDX-License-Identifier: MIT
#include "../YMCAuraCore.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    const double rates[] = {NAN, -1, 0, INFINITY, .5, 1, 2};
    unsigned n = 0;
    for (unsigned i=0;i<128;++i) {
        YMCAuraMotionState s={i&1, i&2, i&4, i&8, false, i&16, i&32, i&64};
        for (unsigned j=0;j<7;++j) {
            YMCAuraPlaybackMode expected=(i&15)!=15 ? YMCWashNone :
                (i==15 && j>=4 ? YMCWashMoving : YMCWashStill);
            assert(YMCAuraPlayback(s,rates[j])==expected);
            n++;
        }
    }
    const uint8_t red[]={242,13,52,255}, blue[]={45,87,224,255}, gray[]={90,90,90,255};
    const uint8_t *images[]={red,red,blue,gray,NULL,red};
    const double sequence[]={1,0,1,1,1,NAN};
    const YMCAuraPlaybackMode expected[]={YMCWashMoving,YMCWashStill,YMCWashMoving,YMCWashNone,YMCWashNone,YMCWashStill};
    for(unsigned i=0;i<6;++i){
        YMCAuraPalette p=YMCAuraSample(images[i],1);
        YMCAuraMotionState s={true,p.chromatic,true,true,false,false,false,false};
        assert(YMCAuraPlayback(s,sequence[i])==expected[i]);
        if(i<2) assert(p.accent.r>p.accent.b);
        if(i==2)assert(p.accent.b>p.accent.r);
    }
    printf("PASS %u playback policies and 6 synthetic artwork/rate transitions\n",n);
}
