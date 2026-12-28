#ifndef YMC_PLAYER_APPEARANCE_POLICY_H
#define YMC_PLAYER_APPEARANCE_POLICY_H
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// Explicit shared choices; unknown persisted strings are the artwork default.
typedef enum {
    YMCPlayerAppearanceArtwork=0,
    YMCPlayerAppearanceOLED=1
} YMCPlayerAppearance;
static inline YMCPlayerAppearance YMCAppearanceDecode(const char *token) {
    return token && strcmp(token,"oled")==0 ? YMCPlayerAppearanceOLED : YMCPlayerAppearanceArtwork;
}
static inline const char *YMCAppearanceEncode(YMCPlayerAppearance mode) {
    return mode==YMCPlayerAppearanceOLED ? "oled" : "artwork";
}

// No capability is assumed from the existence of an overlay, playback or
// a preference. A cooperating renderer must accept the current choice.
typedef bool (*YMCAppearanceRender)(void *context,YMCPlayerAppearance mode);
typedef void (*YMCAppearanceSave)(void *context,YMCPlayerAppearance mode);
typedef struct {
    bool offered, busy;
    uint64_t generation;
    YMCPlayerAppearance applied;
} YMCAppearanceBridge;

static inline bool YMCAppearanceAvailable(YMCAppearanceBridge *bridge,bool rendererAlive) {
    return bridge->offered && rendererAlive;
}
static inline void YMCAppearanceDetach(YMCAppearanceBridge *bridge) {
    ++bridge->generation;
    bridge->offered=false;
}
static inline bool YMCAppearanceRegister(YMCAppearanceBridge *bridge,YMCPlayerAppearance saved,
                                         YMCAppearanceRender render,void *context) {
    if(bridge->busy || bridge->offered || !render)return false;
    const uint64_t generation=++bridge->generation;
    const YMCPlayerAppearance desired=YMCAppearanceDecode(YMCAppearanceEncode(saved));
    bridge->busy=true;
    bool accepted=render(context,desired);
    bridge->busy=false;
    if(!accepted || bridge->generation!=generation)return false;
    bridge->applied=desired;
    bridge->offered=true;
    return true;
}
static inline bool YMCAppearanceSelect(YMCAppearanceBridge *bridge,YMCPlayerAppearance desired,
                                       YMCAppearanceRender render,YMCAppearanceSave save,void *context) {
    if(!bridge->offered || bridge->busy || !render || !save ||
       (desired!=YMCPlayerAppearanceArtwork && desired!=YMCPlayerAppearanceOLED))return false;
    if(bridge->applied==desired)return true;
    const uint64_t generation=bridge->generation;
    bridge->busy=true;
    bool accepted=render(context,desired);
    if(!accepted || bridge->generation!=generation){
        bridge->busy=false;
        // A renderer refusing a mode is not a working capability anymore.
        if(bridge->generation==generation)YMCAppearanceDetach(bridge);
        return false;
    }
    bridge->applied=desired;
    save(context,desired); // persistence follows real renderer acceptance
    bridge->busy=false;
    return true;
}
#endif
