#include "../Sources/YMCChromeMaterial.h"
#include <assert.h>
#include <stdio.h>
#include <math.h>
static double linear(double c){ return c<=.04045?c/12.92:pow((c+.055)/1.055,2.4); }
static double contrast(double a,double b){a=linear(a);b=linear(b);return (fmax(a,b)+.05)/(fmin(a,b)+.05);}
int main(void){
    assert(ymc_chrome_normalize(0)==ymc_chrome_artwork&&ymc_chrome_normalize(1)==ymc_chrome_oled);
    assert(ymc_chrome_normalize(-1)==ymc_chrome_artwork&&ymc_chrome_normalize(999)==ymc_chrome_artwork);
    for(int style=0;style<2;style++)for(int selected=0;selected<2;selected++){
        YMCChromeMaterial glass=ymc_chrome_material(style,selected,false),solid=ymc_chrome_material(style,selected,true);
        assert(glass.nativeMaterialAllowed&&glass.backgroundAlpha>0&&glass.backgroundAlpha<1&&glass.tintAlpha>0&&glass.tintAlpha<1);
        assert(!solid.nativeMaterialAllowed&&solid.backgroundAlpha==1&&contrast(solid.backgroundWhite,solid.glyphWhite)>=4.5);
    }
    for(int style=0;style<2;style++)for(int sel=0;sel<2;sel++){
        YMCChromeMaterial f=ymc_chrome_favorite_material(style,sel,false),solid=ymc_chrome_favorite_material(style,sel,true);
        assert(f.glyphWhite>.9f&&solid.glyphWhite>.9f&&f.nativeMaterialAllowed&&!solid.nativeMaterialAllowed&&solid.backgroundAlpha==1&&contrast(solid.backgroundWhite,solid.glyphWhite)>=4.5);
        assert(f.tintAlpha>=ymc_chrome_favorite_material(style,false,false).tintAlpha);
        assert(ymc_chrome_favorite_material(style,true,false).tintAlpha>ymc_chrome_favorite_material(style,false,false).tintAlpha);
    }
    assert(ymc_chrome_material(1,false,false).tintAlpha>ymc_chrome_material(0,false,false).tintAlpha);
    assert(ymc_chrome_material(0,true,false).backgroundAlpha>ymc_chrome_material(0,false,false).backgroundAlpha);
    puts("PASS host chrome choice defaults, visible material tint, selected distinction, high-contrast opaque fallback and white favorite glyph");return 0;
}
