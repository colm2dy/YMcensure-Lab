#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../Sources/YMCLayoutMetrics.h"
#include "../Sources/YMCBackdropTone.h"
#include "../Sources/YMCChromeMaterial.h"
int main(int argc,char **argv){
    if(argc==2 && !strcmp(argv[1],"field")){
        enum{n=YMC_BG_DIM,bytes=n*n*4};uint8_t src[bytes],tmp[bytes],b[bytes];
        if(fread(src,1,bytes,stdin)!=bytes)return 1;
        ymc_blur_pass(src,tmp,n,YMC_BG_BLUR,false);ymc_blur_pass(tmp,b,n,YMC_BG_BLUR,true);
        for(int i=0;i<bytes;i+=4)ymc_grade(b[i]/255.f,b[i+1]/255.f,b[i+2]/255.f,&src[i]);
        return fwrite(src,1,bytes,stdout)==bytes?0:1;
    }
    if(argc==2 && (!strcmp(argv[1],"materials")||!strcmp(argv[1],"favoriteMaterials"))){
        bool favorite=!strcmp(argv[1],"favoriteMaterials");
        printf("[");
        for(int style=0;style<2;style++)for(int sel=0;sel<2;sel++){
            YMCChromeMaterial m=favorite?ymc_chrome_favorite_material(style,sel,false):ymc_chrome_material(style,sel,false);
            printf("%s{\"style\":%d,\"selected\":%d,\"tint\":%.5g,\"background\":%.5g,\"glyph\":%.5g}",style||sel?",":"",style,sel,m.tintAlpha,m.backgroundAlpha,m.glyphWhite);
        }
        printf("]\n");return 0;
    }
    if(argc!=3)return 1;
    YMCPlayerMetrics m=ymc_layout(atof(argv[1]),atof(argv[2]),false);
    printf("{\"contentWidth\":%.5f,\"metaInset\":%.5f,\"topHeight\":%.5f,\"stageGap\":%.5f,\"coverExtra\":%.5f,\"timingGap\":%.5f,\"transportGap\":%.5f,\"transportHeight\":%.5f,\"actionGap\":%.5f,\"actionHeight\":%.5f,\"bottomPad\":%.5f,\"coverRadius\":%.5f,\"titleSize\":%.5f,\"artistSize\":%.5f,\"timeSize\":%.5f,\"lyricSize\":%.5f,\"rail\":%.5f,\"gripWidth\":%.5f,\"gripHeight\":%.5f,\"transportGlyph\":%.5f,\"playGlyph\":%.5f,\"pauseGlyph\":%.5f,\"actionGlyph\":%.5f,\"glass\":%.5f,\"favoriteGlass\":%.5f,\"transportTarget\":%.5f,\"playTarget\":%.5f,\"field\":%d,\"wash\":%.5f,\"shade\":%.5f}\n",m.contentWidth,m.metaInset,m.topHeight,m.stageGap,m.coverExtra,m.timingGap,m.transportGap,m.transportHeight,m.actionGap,m.actionHeight,m.bottomPad,YMC_COVER_RADIUS,YMC_TITLE_SIZE,YMC_ARTIST_SIZE,YMC_TIME_SIZE,YMC_LYRIC_SIZE,YMC_TRACK_REST,YMC_GRIP_WIDTH,YMC_GRIP_HEIGHT,YMC_TRANSPORT_GLYPH,YMC_PLAY_GLYPH,YMC_PAUSE_GLYPH,YMC_ACTION_GLYPH,YMC_GLASS_SIZE,YMC_FAVORITE_GLASS_SIZE,YMC_TRANSPORT_TARGET_SIZE,YMC_PLAY_TARGET_SIZE,YMC_BG_DIM,YMC_BACKGROUND_WASH,YMC_BACKGROUND_SHADE);
    return 0;
}
