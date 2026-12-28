#ifndef YMC_LAYOUT_METRICS_H
#define YMC_LAYOUT_METRICS_H
#include <math.h>
#include <stdbool.h>
// Shared by UIKit and the portable layout preflight, all dimensions in points.
#define YMC_COVER_RADIUS 8.0
#define YMC_LYRICS_THUMB_SIZE 72.0
#define YMC_LYRICS_TOP_OFFSET -13.0
#define YMC_LYRICS_CONTENT_GAP 9.0
#define YMC_LYRICS_MIN_USABLE_HEIGHT 96.0
#define YMC_GRIP_WIDTH 58.0
#define YMC_GRIP_HEIGHT 5.0
#define YMC_TITLE_SIZE 20.0
#define YMC_ARTIST_SIZE 18.0
#define YMC_TIME_SIZE 12.0
#define YMC_LYRIC_SIZE 34.0
#define YMC_TRACK_REST 7.0
#define YMC_TRACK_DRAG 10.0
#define YMC_TRANSPORT_GLYPH 43.0
#define YMC_PLAY_GLYPH 43.0
#define YMC_PAUSE_GLYPH 48.0
#define YMC_ACTION_GLYPH 23.0
#define YMC_GLASS_SIZE 44.0
#define YMC_FAVORITE_GLASS_SIZE 44.0
#define YMC_TRANSPORT_TARGET_SIZE 52.0
#define YMC_PLAY_TARGET_SIZE 58.0
#define YMC_BACKGROUND_WASH 0.025
#define YMC_BACKGROUND_SHADE 0.32
#define YMC_BG_BLUR 11
#define YMC_BG_DIM 64

typedef struct {
    double contentWidth, metaInset, topHeight, stageGap, coverExtra, timingGap, transportGap, transportHeight,
           actionGap, actionHeight, bottomPad;
    bool wide;
} YMCPlayerMetrics;
static inline YMCPlayerMetrics ymc_layout(double width, double safeHeight, bool accessibility) {
    width=fmax(1,width); safeHeight=fmax(1,safeHeight);
    bool wide=width>=640 && width>safeHeight*1.35 && !accessibility;
    bool compact=safeHeight<710 && !accessibility;
    double side=fmax(20,fmin(42,width*.08));
    // Wide windows place art alongside controls; cap normal portrait width instead of stretching endlessly.
    double content=fmin(width-2*side, wide?880:(accessibility?520:470));
    if(compact&&!wide) content=fmin(content, fmax(264,safeHeight-300));
    YMCPlayerMetrics m={.contentWidth=fmax(1,content), .metaInset=0, .topHeight=44,
       .stageGap=compact?22:46, .timingGap=compact?7:13, .transportGap=compact?8:19,
       .transportHeight=compact?60:76, .actionGap=compact?12:24, .actionHeight=compact?46:50,
       .bottomPad=compact?8:16, .wide=wide};
    if(accessibility){m.stageGap=28;m.timingGap=12;m.transportGap=14;m.actionGap=14;}
    // Large artwork has its own wider visual width, while all chrome keeps the
    // established content width. Consume the same added height from stageGap
    // so the title/timeline/transport stay precisely at their prior positions.
    if(!wide&&!compact&&!accessibility)m.coverExtra=fmin(22,fmin(fmax(0,fmin(width*.90,width-40)-m.contentWidth),fmax(0,m.stageGap-24)));
    return m;
}
#endif
