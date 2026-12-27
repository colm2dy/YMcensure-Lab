#include "../Sources/YMCRoundedGlyphs.h"
#include <assert.h>
#include <stdio.h>
#include <math.h>
static void xy(float x,float y){assert(isfinite(x)&&isfinite(y)&&x>=0&&x<=24&&y>=0&&y<=24);}
int main(void){
    assert(YMCGlyphCount==13);
    assert(!ymc_glyphs[YMCGlyphPrevious].mirrored&&ymc_glyphs[YMCGlyphNext].mirrored&&ymc_glyphs[YMCGlyphPrevious].shapes==ymc_glyphs[YMCGlyphNext].shapes);
    assert(ymc_glyphs[YMCGlyphPause].count==2&&ymc_glyphs[YMCGlyphPlay].count==1);
    assert(ymc_glyphs[YMCGlyphRepeatOne].count==ymc_glyphs[YMCGlyphRepeat].count+1);
    // Same heart contour in outline and filled states, not two mismatched silhouettes.
    const YMCGlyphShape outline=ymc_glyphs[YMCGlyphFavorite].shapes[0],filled=ymc_glyphs[YMCGlyphFavoriteOn].shapes[0];
    assert(outline.commands==filled.commands&&outline.count==filled.count&&outline.stroke>0&&filled.stroke==0);
    size_t commands=0,curves=0;
    for(size_t i=0;i<YMCGlyphCount;i++){
        const YMCGlyphSpec *g=&ymc_glyphs[i];assert(g->shapes&&g->count>0);
        for(size_t j=0;j<g->count;j++){
            const YMCGlyphShape *s=&g->shapes[j];assert(s->commands&&s->count>1&&(s->stroke==0||(s->stroke>=1.5f&&s->stroke<=3)));
            bool drawing=false,curved=false;
            for(size_t k=0;k<s->count;k++){
                YMCPathCommand p=s->commands[k];commands++;
                switch(p.verb){
                    case YMCPathMove:xy(p.x1,p.y1);drawing=true;break;
                    case YMCPathLine:assert(drawing);xy(p.x1,p.y1);break;
                    case YMCPathCubic:assert(drawing);xy(p.x1,p.y1);xy(p.x2,p.y2);xy(p.x3,p.y3);curved=true;curves++;break;
                    case YMCPathClose:assert(drawing);drawing=false;break;
                    default:assert(0);
                }
            }
            if(s->stroke==0){assert(curved&&!drawing);}
        }
    }
    printf("PASS thirteen rounded vector templates; %zu commands / %zu cubic fillets, bounded paths and states\n",commands,curves);
    return 0;
}
