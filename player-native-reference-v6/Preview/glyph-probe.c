#include <stdio.h>
#include "../Sources/YMCRoundedGlyphs.h"
int main(void){
    const char *names[]={"back","forward","play","pause","repeat","repeatOne","lyrics","shuffle","queue","favorite","favoriteOn","more","output"};
    printf("{");
    for(int i=0;i<YMCGlyphCount;i++){
        const YMCGlyphSpec *g=&ymc_glyphs[i];printf("%s\"%s\":{\"mirrored\":%s,\"shapes\":[",i?",":"",names[i],g->mirrored?"true":"false");
        for(size_t j=0;j<g->count;j++){
            const YMCGlyphShape *s=&g->shapes[j];printf("%s{\"stroke\":%.5g,\"commands\":[",j?",":"",s->stroke);
            for(size_t k=0;k<s->count;k++){
                YMCPathCommand p=s->commands[k];printf("%s[%d,%.5g,%.5g,%.5g,%.5g,%.5g,%.5g]",k?",":"",p.verb,p.x1,p.y1,p.x2,p.y2,p.x3,p.y3);
            }printf("]}");
        }printf("]}");
    }printf("}\n");return 0;
}
