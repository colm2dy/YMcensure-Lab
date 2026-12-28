#ifndef YMC_FIXTURE_LYRICS_STYLE_H
#define YMC_FIXTURE_LYRICS_STYLE_H
#include <stddef.h>
#include <stdbool.h>
// Original synthetic host content only. This file is NOT under Sources/ and is
// deliberately not part of the production chrome/host integration interface.
#define FIXTURE_LYRICS_TOP 20.0
#define FIXTURE_LYRICS_SIDE 12.0
#define FIXTURE_LYRICS_BOTTOM 20.0
#define FIXTURE_LYRICS_LINE_GAP 2.0
static const char *const fixture_lyrics_sample1[]={
    "Гаснет вечер над водой.",
    "Ночь хранит тишину.",
    "По дороге ввысь.",
    "Слышно дыхание ветра.",
    "Мы идём за горизонтом.",
    "Там начинается день."
};
static const char *const fixture_lyrics_sample2[]={
    "Другой день.","Новый свет над водой.","Дорога продолжается."
};
#define FIXTURE_LYRICS_COUNT(a) (sizeof(a)/sizeof((a)[0]))
typedef struct { double pointSize, opacity, paragraphGap; } FixtureLyricStyle;
static inline FixtureLyricStyle fixture_lyric_style(size_t line,size_t active,bool higherContrast){
    if(line==active) return (FixtureLyricStyle){34.0,1.0,22.0};
    const size_t distance=line>active?line-active:active-line;
    double size=distance==1?26.0:distance==2?25.0:24.0;
    double opacity=distance==1?.36:distance==2?.16:distance==3?.09:.06;
    if(line<active) opacity=distance==1?.21:.07;
    // The full content remains exposed to VoiceOver; a host opting into
    // increased contrast gets a stronger visual treatment of all lines.
    if(higherContrast&&opacity<.76)opacity=.76;
    return (FixtureLyricStyle){size,opacity,20.0};
}
#endif
