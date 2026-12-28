#ifndef YMC_CHROME_MATERIAL_H
#define YMC_CHROME_MATERIAL_H
#include <stdbool.h>
// Portable chrome preference/material policy. These values are also used by the
// UIKit implementation and the clearly-labelled approximate local previews.
enum { ymc_chrome_artwork=0, ymc_chrome_oled=1 };
static inline int ymc_chrome_normalize(int value){return value==ymc_chrome_oled?ymc_chrome_oled:ymc_chrome_artwork;}
typedef struct {
    float tintAlpha, backgroundWhite, backgroundAlpha, glyphWhite;
    bool nativeMaterialAllowed;
} YMCChromeMaterial;
static inline YMCChromeMaterial ymc_chrome_material(int rawStyle,bool selected,bool reduceTransparency){
    bool black=ymc_chrome_normalize(rawStyle)==ymc_chrome_oled;
    YMCChromeMaterial m={.tintAlpha=selected?.56f:black?.24f:.12f,
      .backgroundWhite=reduceTransparency?(selected?.88f:black?.20f:.26f):1.f,
      .backgroundAlpha=reduceTransparency?1.f:selected?.47f:black?.10f:.05f,
      .glyphWhite=selected?.10f:.87f,.nativeMaterialAllowed=!reduceTransparency};
    return m;
}
// Favorite intentionally stays a white outline/filled heart in both states.
// A small tint lift distinguishes selection without placing a dark glyph on a
// bright tile. Opaque accessibility fallback preserves white-glyph contrast.
static inline YMCChromeMaterial ymc_chrome_favorite_material(int rawStyle,bool selected,bool reduceTransparency){
    bool black=ymc_chrome_normalize(rawStyle)==ymc_chrome_oled;
    YMCChromeMaterial m=ymc_chrome_material(rawStyle,false,reduceTransparency);
    m.glyphWhite=.96f;
    if(selected){
        m.tintAlpha=black?.34f:.22f;
        if(reduceTransparency)m.backgroundWhite=black?.24f:.30f;
        else m.backgroundAlpha+=.05f;
    }
    return m;
}
#endif
