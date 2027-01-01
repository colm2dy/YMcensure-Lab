#include "../YMCPlayerMenuRow.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    YMCMenuRect old[3]={{0,0,66,44},{141,0,66,44},{282,0,66,44}};
    assert(YMCMenuRowFits(348,8,old,false));
    assert(!YMCMenuRowFits(348,75,old,false));
    double reduced=YMCMenuRowSpacing(348,75,old,false);
    assert(fabs(reduced-28)<.01);
    assert(YMCMenuRowFits(348,reduced,old,false));
    assert(YMCMenuRowSpacing(260,8,old,false)<0);
    assert(YMCMenuRowSpacing(175,0,old,true)<0);
    assert(YMCMenuRowSpacing(348,75,old,true)>0);
    for(int width=176;width<=480;width++)for(int spacing=0;spacing<=90;spacing++){
        double result=YMCMenuRowSpacing(width,spacing,old,true);
        if(result>=0){assert(result<=spacing+.001);assert(YMCMenuRowFits(width,result,old,true));}
    }
    YMCMenuRect r[4]={{0,0,66,44},{94,0,66,44},{188,0,66,44},{282,0,66,44}};
    assert(YMCMenuRowSymmetric(r));
    YMCMenuRect rtl[4]={r[3],r[2],r[1],r[0]};assert(YMCMenuRowSymmetric(rtl));
    r[1].x+=8;assert(!YMCMenuRowSymmetric(r));r[1].x-=8;
    r[1].w=40;assert(!YMCMenuRowSymmetric(r));r[1].w=66;
    r[2].x=r[1].x+40;assert(!YMCMenuRowSymmetric(r));r[2].x=188;
    r[2].y=5;assert(!YMCMenuRowSymmetric(r));r[2].y=0;
    r[3].x=NAN;assert(!YMCMenuRowSymmetric(r));
    assert(YMCMenuRowSpacing(NAN,0,old,true)<0);
    old[0].w=30;assert(YMCMenuRowSpacing(348,8,old,true)<0);
    puts("PASS fixed player menu: 27,755 width/spacing combinations and symmetry/RTL/rejection cases");
    return 0;
}
