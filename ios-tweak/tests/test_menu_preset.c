#include "YMCMenuPreset.h"
#include <assert.h>
#include <stdio.h>
int main(void){
    YMCMenuPreset p=YMCMenuPresetDefault();assert(YMCMenuPresetValid(p)&&p.transparency==.5&&p.dock==0&&!p.hasPosition);
    int count=0;
    for(int t=0;t<=100;t++)for(int d=-1;d<=1;d++)for(int x=0;x<=10;x++)for(int y=0;y<=10;y++){
        p=(YMCMenuPreset){t/100.,d,true,x/10.,y/10.};assert(YMCMenuPresetValid(p));count++;
    }
    p=YMCMenuPresetDefault();p.transparency=NAN;assert(!YMCMenuPresetValid(p));p.transparency=INFINITY;assert(!YMCMenuPresetValid(p));p.transparency=-.01;assert(!YMCMenuPresetValid(p));p.transparency=1.01;assert(!YMCMenuPresetValid(p));p.transparency=.5;p.dock=2;assert(!YMCMenuPresetValid(p));
    p=YMCMenuPresetDefault();p.hasPosition=true;p.x=-.01;assert(!YMCMenuPresetValid(p));p.x=.3;p.y=1.1;assert(!YMCMenuPresetValid(p));p.y=NAN;assert(!YMCMenuPresetValid(p));p.y=.1;assert(YMCMenuPresetValid(p));
    printf("PASS %d valid combinations and invalid boundary values\n",count);
}
