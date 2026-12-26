#include "../YMCSheetFlick.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    assert(YMCSheetFlickAtRest(0,0)); assert(YMCSheetFlickAtRest(-19,20));
    assert(YMCSheetFlickAtRest(-21,20)); assert(!YMCSheetFlickAtRest(-18.99,20));
    assert(!YMCSheetFlickAtRest(-21.01,20)); assert(!YMCSheetFlickAtRest(NAN,0));
    assert(YMCSheetFlickRelease(0,56,0,800));
    assert(!YMCSheetFlickRelease(0,55.99,0,1500)); assert(!YMCSheetFlickRelease(0,120,0,799.99));
    assert(!YMCSheetFlickRelease(100,120,0,1000)); assert(!YMCSheetFlickRelease(0,120,-1000,1000));
    assert(!YMCSheetFlickRelease(0,-100,0,1000)); assert(!YMCSheetFlickRelease(0,100,0,-1000));
    assert(!YMCSheetFlickRelease(0,100,NAN,900)); assert(!YMCSheetFlickRelease(INFINITY,100,0,900));
    double peak=0; assert(YMCSheetFlickAdvance(0,5,&peak)); assert(YMCSheetFlickAdvance(1,55,&peak));
    assert(YMCSheetFlickAdvance(2,43,&peak)); assert(!YMCSheetFlickAdvance(1,42.99,&peak));
    peak=0; assert(!YMCSheetFlickAdvance(-32,8,&peak)); assert(!YMCSheetFlickAdvance(0,-9,&peak));
    assert(!YMCSheetFlickAdvance(NAN,1,&peak)); assert(YMCSheetFlickAdvance(0,16,&peak));
    puts("sheet flick policy: PASS"); return 0;
}
