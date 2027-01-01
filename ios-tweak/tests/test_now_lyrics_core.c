#include "../YMCNowLyricsCore.h"
#include <assert.h>
#include <stdio.h>
static void eq(const char *s,YMCNLLine l,const char *expected){assert(l.length==strlen(expected)&&!memcmp(s+l.start,expected,l.length));}
int main(void){
    YMCNLLine lines[32];double p;
    const char *s="\xef\xbb\xbf[ar:demo]\r\n[offset:+250]\n[00:04.25][00:09.2] Синтетика A\r[00:02.5] B\n[00:10.000]\n[00:12] C";
    size_t n=YMCNLParse(s,strlen(s),lines,32);assert(n==5);
    assert(lines[0].ms==2750&&lines[1].ms==4500&&lines[2].ms==9450&&lines[3].ms==10250&&lines[4].ms==12250);
    eq(s,lines[0],"B");eq(s,lines[1],"Синтетика A");eq(s,lines[2],"Синтетика A");eq(s,lines[3],"");eq(s,lines[4],"C");
    assert(YMCNLIndex(lines,n,2749)==-1&&YMCNLIndex(lines,n,2750)==0&&YMCNLIndex(lines,n,10250)==3);
    for(int t=0;t<14000;t++){ptrdiff_t expected=-1;for(size_t i=0;i<n;i++)if(lines[i].ms<=t)expected=(ptrdiff_t)i;assert(YMCNLIndex(lines,n,t)==expected);}
    const char *neg="[offset:-2000]\n[00:00.5] A\n[00:02] B";n=YMCNLParse(neg,strlen(neg),lines,32);assert(n==2&&lines[0].ms==0&&lines[1].ms==0&&YMCNLIndex(lines,n,0)==1);
    const char *bad[]={"plain only","[00:60] x","[00:01.1234] x","[00:01][00:90] x","[offset:5]\n[offset:6]\n[00:01] x"};
    for(size_t i=0;i<sizeof(bad)/sizeof(*bad);i++)assert(!YMCNLParse(bad[i],strlen(bad[i]),lines,32));
    assert(!YMCNLParse(s,strlen(s),lines,2));
    assert(YMCNLPosition(12,1,100,10,14,&p)&&p==16);
    assert(YMCNLPosition(12,0,100,10,90,&p)&&p==12);
    assert(YMCNLPosition(90,2,100,10,20,&p)&&p==100);
    assert(YMCNLPosition(3,1,100,25,26,&p)&&p==4); // rewind anchor
    assert(!YMCNLPosition(NAN,1,100,10,11,&p)&&!YMCNLPosition(3,-1,100,10,11,&p)&&!YMCNLPosition(3,1,0,10,11,&p)&&!YMCNLPosition(3,1,100,12,11,&p));
    // Real integration of fragmented publications, the clock and cue lookup.
    const char *demo="[00:02] first\n[00:04] second\n[00:06]";
    n=YMCNLParse(demo,strlen(demo),lines,32);assert(n==3);
    YMCNLClock t={.elapsed=2.5,.hasElapsed=true,.anchor=1};
    t=YMCNLJoinClock(t,(YMCNLClock){.rate=1,.hasRate=true,.anchor=3},true,30);
    assert(t.hasElapsed&&t.hasRate&&t.anchor==3);
    assert(YMCNLPosition(t.elapsed,t.rate,30,t.anchor,3,&p)&&p==2.5);
    eq(demo,lines[YMCNLIndex(lines,n,(int64_t)(p*1000))],"first");
    YMCNLClock repeat=t;repeat.anchor=4.9;
    t=YMCNLJoinClock(t,repeat,true,30);
    assert(t.anchor==3&&YMCNLPosition(t.elapsed,t.rate,30,t.anchor,5,&p)&&p==4.5);
    eq(demo,lines[YMCNLIndex(lines,n,(int64_t)(p*1000))],"second");
    t=YMCNLJoinClock(t,(YMCNLClock){.rate=0,.hasRate=true,.anchor=5},true,30);
    assert(YMCNLPosition(t.elapsed,t.rate,30,t.anchor,25,&p)&&p==4.5);
    t=YMCNLJoinClock(t,(YMCNLClock){.elapsed=6,.hasElapsed=true,.anchor=26},true,30);
    assert(t.hasRate&&t.rate==0&&YMCNLIndex(lines,n,(int64_t)(t.elapsed*1000))==2&&!lines[2].length);
    t=YMCNLJoinClock(t,(YMCNLClock){.rate=1,.hasRate=true,.anchor=27},false,30);
    assert(!t.hasElapsed&&t.hasRate); // first update of B must never borrow A
    t=YMCNLJoinClock(t,(YMCNLClock){.elapsed=2,.hasElapsed=true,.anchor=28},true,30);
    assert(t.hasRate&&t.hasElapsed&&t.rate==1&&t.anchor==28);
    t=YMCNLJoinClock(t,(YMCNLClock){.elapsed=NAN,.hasElapsed=true,.anchor=29},true,30);
    assert(!YMCNLPosition(t.elapsed,t.rate,30,t.anchor,30,&p));
    // Deterministic malformed input corpus: any accepted slice must stay in bounds.
    uint32_t seed=0x5bad5eed;char buf[256];const char alphabet[]="[0123456789:.]\r\nabcdef +-=xyz";
    for(unsigned round=0;round<5000;round++){
        seed=seed*1664525u+1013904223u;size_t len=seed%sizeof(buf);
        for(size_t j=0;j<len;j++){seed=seed*1664525u+1013904223u;buf[j]=alphabet[seed%(sizeof(alphabet)-1)];}
        size_t count=YMCNLParse(buf,len,lines,32);assert(count<=32);
        for(size_t j=0;j<count;j++){assert(lines[j].start<=len&&lines[j].length<=len-lines[j].start&&lines[j].ms>=0);if(j)assert(lines[j-1].ms<=lines[j].ms);}
    }
    puts("PASS: LRC timestamps/offsets, UTF-8, blank cues, 14000 seek positions, 5000 malformed cases, pause/rewind/rate/unknown clock, split publications, duplicate clock and new track isolation");
}
