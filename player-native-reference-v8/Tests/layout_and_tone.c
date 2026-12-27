#include "../Sources/YMCLayoutMetrics.h"
#include "../Sources/YMCBackdropTone.h"
#include <assert.h>
#include <stdio.h>
static double linear(double c){return c<=.04045?c/12.92:pow((c+.055)/1.055,2.4);}
int main(void){
    YMCPlayerMetrics normal=ymc_layout(402,778,false);
    assert(!normal.wide && normal.contentWidth>=402*.83 && normal.contentWidth<=402*.85);
    assert(normal.contentWidth+normal.coverExtra>=356&&normal.contentWidth+normal.coverExtra<=360);
    assert(normal.coverExtra>18&&normal.stageGap-normal.coverExtra>=24);
    assert(fabs((normal.contentWidth+normal.coverExtra)+(normal.stageGap-normal.coverExtra)-(normal.contentWidth+normal.stageGap))<1e-8);
    assert(normal.topHeight>=44 && normal.transportHeight>=44 && normal.actionHeight>=44);
    assert(YMC_TRACK_REST<YMC_TRACK_DRAG && YMC_COVER_RADIUS<14);
    assert(YMC_TRANSPORT_TARGET_SIZE==52&&YMC_PLAY_TARGET_SIZE==58&&YMC_TRANSPORT_GLYPH==43&&YMC_PLAY_GLYPH==43&&YMC_PAUSE_GLYPH==48&&YMC_PAUSE_GLYPH<YMC_PLAY_TARGET_SIZE);
    // Normal portrait geometry from the shared constraints: header is not a
    // flexible spacer; 72pt top row leaves a substantial host-owned content slot.
    double upperHeight=normal.contentWidth+normal.stageGap+47;
    double slotHeight=upperHeight-YMC_LYRICS_TOP_OFFSET-YMC_LYRICS_THUMB_SIZE-YMC_LYRICS_CONTENT_GAP;
    assert(YMC_LYRICS_THUMB_SIZE==72&&YMC_LYRICS_TOP_OFFSET==-13&&YMC_LYRICS_CONTENT_GAP==9);
    assert(slotHeight>300&&slotHeight<400&&YMC_LYRICS_MIN_USABLE_HEIGHT>=96);
    YMCPlayerMetrics small=ymc_layout(320,540,false);assert(small.contentWidth<=280 && small.topHeight>=44 && small.coverExtra==0);
    YMCPlayerMetrics ax=ymc_layout(402,778,true);assert(!ax.wide && ax.actionHeight>=44&&ax.coverExtra==0);
    for(int w=375;w<=470;w++){YMCPlayerMetrics phone=ymc_layout(w,760,false);assert((w-phone.contentWidth-phone.coverExtra)/2>=20-1e-8&&phone.stageGap-phone.coverExtra>=24);}
    assert(ymc_layout(844,350,false).wide && ymc_layout(844,350,false).coverExtra==0 && !ymc_layout(844,350,true).wide);
    uint8_t sample[4];double min=2,max=0;
    for(int r=0;r<=255;r+=5)for(int g=0;g<=255;g+=5)for(int b=0;b<=255;b+=5){
        ymc_grade(r/255.f,g/255.f,b/255.f,sample);
        double lum=.2126*linear(sample[0]/255.)+.7152*linear(sample[1]/255.)+.0722*linear(sample[2]/255.);
        assert(sample[3]==255&&lum<=.145);min=fmin(min,lum);max=fmax(max,lum);
    }
    enum {n=YMC_BG_DIM,bytes=n*n*4};uint8_t flat[bytes],tmp[bytes],out[bytes];
    for(int i=0;i<bytes;i+=4){flat[i]=80;flat[i+1]=130;flat[i+2]=180;flat[i+3]=255;}
    ymc_blur_pass(flat,tmp,n,YMC_BG_BLUR,false);ymc_blur_pass(tmp,out,n,YMC_BG_BLUR,true);
    for(int i=0;i<bytes;i++)assert(out[i]==flat[i]);
    printf("PASS responsive layout metrics, matte backdrop grade luminance %.4f…%.4f, blur edge handling\n",min,max);
}
