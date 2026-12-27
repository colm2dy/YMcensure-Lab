#ifndef YMC_LAYOUT_METRICS_H
#define YMC_LAYOUT_METRICS_H
#include <math.h>
#include <stdbool.h>
// Shared by UIKit and the portable layout preflight, all dimensions in points.
#define YMC_COVER_RADIUS 11.0
#define YMC_GRIP_WIDTH 58.0
#define YMC_GRIP_HEIGHT 5.0
#define YMC_TITLE_SIZE 21.0
#define YMC_ARTIST_SIZE 18.0
#define YMC_TIME_SIZE 12.0
#define YMC_LYRIC_SIZE 30.0
#define YMC_TRACK_REST 6.0
#define YMC_TRACK_DRAG 10.0
#define YMC_TRANSPORT_GLYPH 32.0
#define YMC_PLAY_GLYPH 43.0
#define YMC_ACTION_GLYPH 23.0
#define YMC_GLASS_SIZE 36.0
#define YMC_BACKGROUND_WASH 0.025
#define YMC_BACKGROUND_SHADE 0.12
#define YMC_BG_BLUR 11
#define YMC_BG_DIM 64

typedef struct {
    double contentWidth, metaInset, topHeight, stageGap, timingGap, transportGap, transportHeight,
           actionGap, actionHeight, bottomPad;
    bool wide;
} YMCPlayerMetrics;
static inline YMCPlayerMetrics ymc_layout(double width, double safeHeight, bool accessibility) {
    width=fmax(1,width); safeHeight=fmax(1,safeHeight);
    bool wide=width>=590 && width>safeHeight*1.35 && !accessibility;
    bool compact=safeHeight<710 && !accessibility;
    double side=fmax(20,fmin(26,width*.06));
    // Wide windows place art alongside controls; cap normal portrait width instead of stretching endlessly.
    double content=fmin(width-2*side, wide?880:(accessibility?520:470));
    if(compact&&!wide) content=fmin(content, fmax(252,safeHeight-300));
    YMCPlayerMetrics m={.contentWidth=fmax(1,content), .metaInset=8, .topHeight=44,
       .stageGap=compact?22:38, .timingGap=compact?7:13, .transportGap=compact?8:24,
       .transportHeight=compact?60:76, .actionGap=compact?12:24, .actionHeight=compact?46:50,
       .bottomPad=compact?8:32, .wide=wide};
    if(accessibility){m.stageGap=28;m.timingGap=12;m.transportGap=14;m.actionGap=14;}
    return m;
}
#endif
