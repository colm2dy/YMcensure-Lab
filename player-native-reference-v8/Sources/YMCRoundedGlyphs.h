#ifndef YMC_ROUNDED_GLYPHS_H
#define YMC_ROUNDED_GLYPHS_H
#include <stddef.h>
#include <stdbool.h>
// Original monochrome vector paths on a 24×24 grid. Shared by UIKit and the local
// design preflight. Stroke paths always use round caps and round joins; filled
// transport shapes use cubic fillets instead of sharp triangle corners.
typedef enum { YMCPathMove, YMCPathLine, YMCPathCubic, YMCPathClose } YMCPathVerb;
typedef struct { YMCPathVerb verb; float x1,y1,x2,y2,x3,y3; } YMCPathCommand;
typedef struct { const YMCPathCommand *commands; size_t count; float stroke; } YMCGlyphShape;
typedef struct { const YMCGlyphShape *shapes; size_t count; bool mirrored; } YMCGlyphSpec;
typedef enum {
    YMCGlyphPrevious, YMCGlyphNext, YMCGlyphPlay, YMCGlyphPause,
    YMCGlyphRepeat, YMCGlyphRepeatOne, YMCGlyphLyrics, YMCGlyphShuffle, YMCGlyphQueue,
    YMCGlyphFavorite, YMCGlyphFavoriteOn, YMCGlyphMore, YMCGlyphOutput, YMCGlyphCount
} YMCGlyph;
#define YM(x,y) {YMCPathMove,x,y,0,0,0,0}
#define YL(x,y) {YMCPathLine,x,y,0,0,0,0}
#define YC(x,y,x2,y2,x3,y3) {YMCPathCubic,x,y,x2,y2,x3,y3}
#define YZ {YMCPathClose,0,0,0,0,0,0}
#define YS(a,w) {a,sizeof(a)/sizeof((a)[0]),w}
#define YG(a,m) {a,sizeof(a)/sizeof((a)[0]),m}
static const YMCPathCommand ymc_prev_left[]={
    YM(1.65f,10.55f),YC(.28f,11.38f,.28f,12.62f,1.65f,13.45f),
    YL(8.45f,18.05f),YC(9.78f,18.94f,11.10f,18.23f,11.10f,16.56f),
    YL(11.10f,7.44f),YC(11.10f,5.77f,9.78f,5.06f,8.45f,5.95f),YZ
};
static const YMCPathCommand ymc_prev_right[]={
    YM(12.95f,10.55f),YC(11.58f,11.38f,11.58f,12.62f,12.95f,13.45f),
    YL(20.25f,18.05f),YC(21.58f,18.94f,22.90f,18.23f,22.90f,16.56f),
    YL(22.90f,7.44f),YC(22.90f,5.77f,21.58f,5.06f,20.25f,5.95f),YZ
};
static const YMCGlyphShape ymc_prev_shapes[]={YS(ymc_prev_left,0),YS(ymc_prev_right,0)};
static const YMCPathCommand ymc_play_path[]={
    YM(5.1f,4.0f),YC(5.1f,2.1f,6.65f,1.12f,8.30f,2.05f),YL(20.0f,9.2f),
    YC(22.32f,10.50f,22.32f,13.50f,20.0f,14.8f),YL(8.30f,21.95f),
    YC(6.65f,22.88f,5.1f,21.90f,5.1f,20.0f),YZ
};
static const YMCGlyphShape ymc_play_shapes[]={YS(ymc_play_path,0)};
// 1.8-unit corner radius in the 24-unit design space.
static const YMCPathCommand ymc_pause_left[]={
    YM(5.55f,1.2f),YL(8.45f,1.2f),YC(9.45f,1.2f,10.25f,2.0f,10.25f,3.0f),YL(10.25f,21.0f),
    YC(10.25f,22.0f,9.45f,22.8f,8.45f,22.8f),YL(5.55f,22.8f),YC(4.55f,22.8f,3.75f,22.0f,3.75f,21.0f),
    YL(3.75f,3.0f),YC(3.75f,2.0f,4.55f,1.2f,5.55f,1.2f),YZ
};
static const YMCPathCommand ymc_pause_right[]={
    YM(15.55f,1.2f),YL(18.45f,1.2f),YC(19.45f,1.2f,20.25f,2.0f,20.25f,3.0f),YL(20.25f,21.0f),
    YC(20.25f,22.0f,19.45f,22.8f,18.45f,22.8f),YL(15.55f,22.8f),YC(14.55f,22.8f,13.75f,22.0f,13.75f,21.0f),
    YL(13.75f,3.0f),YC(13.75f,2.0f,14.55f,1.2f,15.55f,1.2f),YZ
};
static const YMCGlyphShape ymc_pause_shapes[]={YS(ymc_pause_left,0),YS(ymc_pause_right,0)};
static const YMCPathCommand ymc_repeat_top[]={YM(3.05f,10.3f),YL(3.05f,8.9f),YC(3.05f,5.85f,5.0f,4.6f,8.05f,4.6f),YL(19.85f,4.6f),YM(16.1f,1.4f),YL(20.0f,4.6f),YL(16.1f,7.8f)};
static const YMCPathCommand ymc_repeat_bottom[]={YM(20.95f,13.7f),YL(20.95f,15.1f),YC(20.95f,18.15f,19.0f,19.4f,15.95f,19.4f),YL(4.15f,19.4f),YM(7.9f,16.2f),YL(4.0f,19.4f),YL(7.9f,22.6f)};
static const YMCPathCommand ymc_repeat_digit[]={YM(10.2f,10.3f),YL(12.3f,8.9f),YL(12.3f,15.15f),YM(10.5f,15.15f),YL(14.1f,15.15f)};
static const YMCGlyphShape ymc_repeat_shapes[]={YS(ymc_repeat_top,1.9f),YS(ymc_repeat_bottom,1.9f)};
static const YMCGlyphShape ymc_repeat_one_shapes[]={YS(ymc_repeat_top,1.9f),YS(ymc_repeat_bottom,1.9f),YS(ymc_repeat_digit,1.65f)};
static const YMCPathCommand ymc_lyrics_outline[]={
    YM(8.0f,2.6f),YL(16.0f,2.6f),YC(19.1f,2.6f,21.45f,4.9f,21.45f,8.0f),YL(21.45f,13.4f),
    YC(21.45f,16.5f,19.1f,18.8f,16.0f,18.8f),YL(13.3f,18.8f),YL(8.8f,22.0f),
    YC(8.35f,22.3f,7.95f,22.04f,7.95f,21.55f),YL(7.95f,18.8f),
    YC(4.85f,18.8f,2.55f,16.5f,2.55f,13.4f),YL(2.55f,8.0f),YC(2.55f,4.9f,4.85f,2.6f,8.0f,2.6f),YZ
};
static const YMCPathCommand ymc_lyrics_quotes[]={
    YM(9.4f,7.4f),YC(8.1f,8.3f,7.45f,9.9f,7.45f,11.25f),YC(7.45f,12.40f,8.35f,13.15f,9.25f,13.15f),
    YM(15.35f,7.4f),YC(14.05f,8.3f,13.40f,9.9f,13.40f,11.25f),YC(13.40f,12.40f,14.3f,13.15f,15.2f,13.15f)
};
static const YMCGlyphShape ymc_lyrics_shapes[]={YS(ymc_lyrics_outline,1.9f),YS(ymc_lyrics_quotes,2.55f)};
static const YMCPathCommand ymc_shuffle_down[]={
    YM(2.4f,5.3f),YL(5.4f,5.3f),YC(10.05f,5.3f,13.65f,18.75f,18.2f,18.75f),YL(21.7f,18.75f),
    YM(17.9f,15.2f),YL(21.7f,18.75f),YL(17.9f,22.0f)
};
static const YMCPathCommand ymc_shuffle_up[]={
    YM(2.4f,18.75f),YL(5.4f,18.75f),YC(10.05f,18.75f,13.65f,5.3f,18.2f,5.3f),YL(21.7f,5.3f),
    YM(17.9f,2.0f),YL(21.7f,5.3f),YL(17.9f,8.8f)
};
static const YMCGlyphShape ymc_shuffle_shapes[]={YS(ymc_shuffle_down,2.0f),YS(ymc_shuffle_up,2.0f)};
static const YMCPathCommand ymc_queue_lines[]={YM(7.7f,5.0f),YL(21.5f,5.0f),YM(7.7f,12.0f),YL(21.5f,12.0f),YM(7.7f,19.0f),YL(21.5f,19.0f)};
static const YMCPathCommand ymc_queue_dots[]={YM(2.7f,5.0f),YL(2.75f,5.0f),YM(2.7f,12.0f),YL(2.75f,12.0f),YM(2.7f,19.0f),YL(2.75f,19.0f)};
static const YMCGlyphShape ymc_queue_shapes[]={YS(ymc_queue_lines,2.1f),YS(ymc_queue_dots,3.0f)};
// Host-authorized optional actions: rounded heart, three dots, generic audio output.
// Original softly rounded heart, shared outline/filled states for Favorite.
// This changes only the symbol, not the action or its selected semantics.
static const YMCPathCommand ymc_heart[]={
    YM(12.0f,20.65f),YC(11.57f,20.65f,11.22f,20.46f,10.82f,20.12f),
    YC(8.43f,18.16f,2.18f,13.70f,2.08f,8.94f),YC(1.98f,5.27f,4.52f,2.90f,7.53f,3.00f),
    YC(9.23f,3.06f,10.89f,4.14f,12.0f,6.12f),YC(13.11f,4.14f,14.77f,3.06f,16.47f,3.00f),
    YC(19.48f,2.90f,22.02f,5.27f,21.92f,8.94f),YC(21.82f,13.70f,15.57f,18.16f,13.18f,20.12f),
    YC(12.78f,20.46f,12.43f,20.65f,12.0f,20.65f),YZ
};
static const YMCPathCommand ymc_more[]={YM(4.1f,12),YL(4.15f,12),YM(12,12),YL(12.05f,12),YM(19.9f,12),YL(19.95f,12)};
static const YMCPathCommand ymc_output_outer[]={YM(3.3f,17.1f),YC(-0.0f,12.0f,1.4f,5.2f,6.1f,2.9f),YC(9.0f,1.4f,15.0f,1.4f,17.9f,2.9f),YC(22.6f,5.2f,24.0f,12.0f,20.7f,17.1f)};
static const YMCPathCommand ymc_output_inner[]={YM(7.0f,14.85f),YC(5.1f,12.7f,5.8f,8.6f,8.3f,7.2f),YC(10.15f,6.1f,13.85f,6.1f,15.7f,7.2f),YC(18.2f,8.6f,18.9f,12.7f,17.0f,14.85f)};
static const YMCPathCommand ymc_output_center[]={YM(10.8f,15.0f),YC(11.5f,14.05f,12.5f,14.05f,13.2f,15.0f),YL(17.2f,20.2f),YC(17.75f,21.0f,17.25f,21.65f,16.3f,21.65f),YL(7.7f,21.65f),YC(6.75f,21.65f,6.25f,21.0f,6.8f,20.2f),YZ};
static const YMCGlyphShape ymc_favorite_shapes[]={YS(ymc_heart,1.8f)};
static const YMCGlyphShape ymc_favorite_on_shapes[]={YS(ymc_heart,0)};
static const YMCGlyphShape ymc_more_shapes[]={YS(ymc_more,3.0f)};
static const YMCGlyphShape ymc_output_shapes[]={YS(ymc_output_outer,1.8f),YS(ymc_output_inner,1.8f),YS(ymc_output_center,0)};
static const YMCGlyphSpec ymc_glyphs[YMCGlyphCount]={
    YG(ymc_prev_shapes,false),YG(ymc_prev_shapes,true),YG(ymc_play_shapes,false),YG(ymc_pause_shapes,false),
    YG(ymc_repeat_shapes,false),YG(ymc_repeat_one_shapes,false),YG(ymc_lyrics_shapes,false),YG(ymc_shuffle_shapes,false),YG(ymc_queue_shapes,false),
    YG(ymc_favorite_shapes,false),YG(ymc_favorite_on_shapes,false),YG(ymc_more_shapes,false),YG(ymc_output_shapes,false)
};
#undef YM
#undef YL
#undef YC
#undef YZ
#undef YS
#undef YG
#endif
