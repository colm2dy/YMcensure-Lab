#include "YMCSmartMixPlan.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>
static void pulse(float *v,size_t n,size_t period,size_t phase) {
    memset(v,0,n*sizeof(float));
    for(size_t i=phase;i<n;i+=period){v[i]=1; if(i+1<n)v[i+1]=.4f;}
}
int main(void){
    float a[1600],b[1600],quiet[1600]={0};pulse(a,1600,50,12);pulse(b,1600,52,16);
    YMCBeatGrid ga=YMCBeatGridEstimate(a,1600,100),gb=YMCBeatGridEstimate(b,1600,100);
    assert(fabs(ga.period-.50)<.011&&ga.confidence>.8);
    assert(fabs(gb.period-.52)<.011&&gb.confidence>.8);
    assert(fabs(ga.phase-.12)<.02&&fabs(gb.phase-.16)<.02);
    YMCMixPlan p=YMCMixPlanForGrids(16,16,ga,gb);
    assert(p.beatAligned&&fabs(p.incomingRate-1.04)<.03&&fabs(p.seconds-2)<.05);
    assert(p.outgoingStart>=0&&p.outgoingStart+p.seconds<=16&&p.incomingStart+p.seconds*p.incomingRate<=16);
    // A short rhythmic island at either end formerly had near-perfect
    // correlation/phase while the opposite transition edge was silent.
    float island[2000]={0};
    for(size_t i=12;i<400;i+=50){island[i]=1;island[i+1]=.4f;}
    YMCBeatGrid sparse=YMCBeatGridEstimate(island,2000,100);
    assert(sparse.confidence==0);
    assert(!YMCMixPlanForGrids(20,16,sparse,gb).beatAligned);
    memset(island,0,sizeof(island));
    for(size_t i=1612;i<2000;i+=50){island[i]=1;island[i+1]=.4f;}
    sparse=YMCBeatGridEstimate(island,2000,100);
    assert(sparse.confidence==0);
    assert(!YMCMixPlanForGrids(16,20,ga,sparse).beatAligned);
    // Good coverage at each edge alone is insufficient if the middle is absent.
    memset(island,0,sizeof(island));
    for(size_t i=12;i<2000;i+=50)if(i<200||i>=1800){island[i]=1;island[i+1]=.4f;}
    assert(YMCBeatGridEstimate(island,2000,100).confidence==0);
    // One missing pulse per edge or an occasional absent onset should not
    // force a fallback when the surrounding grid is consistently supported.
    pulse(island,2000,50,12);
    for(size_t i=12;i<2000;i+=450){island[i]=0;island[i+1]=0;}
    assert(YMCBeatGridEstimate(island,2000,100).confidence>.6);
    // A periodic train followed by a substantially shifted phase lacks a
    // coherent grid at both edges even if a long early segment is regular.
    pulse(island,2000,50,12);
    memset(island+1700,0,300*sizeof(float));
    for(size_t i=1737;i<2000;i+=50){island[i]=1;island[i+1]=.4f;}
    assert(YMCBeatGridEstimate(island,2000,100).confidence==0);
    // With a partial search window at the head, omitting the first two
    // onsets previously retained confidence > .98 despite only 2/4 hits.
    pulse(island,2000,50,0);
    island[0]=island[1]=island[50]=island[51]=0;
    assert(YMCBeatGridEstimate(island,2000,100).confidence==0);
    island[50]=1;island[51]=.4f;
    assert(YMCBeatGridEstimate(island,2000,100).confidence>.6);
    // For the outgoing overlap, the terminal center is the end of the
    // interval, not an onset inside it. Missing start and start+period
    // must fall back even if the terminal onset itself is present.
    pulse(island,2000,50,12);
    island[1762]=island[1763]=island[1812]=island[1813]=0;
    YMCBeatGrid unsupported=YMCBeatGridEstimate(island,2000,100);
    assert(unsupported.confidence==0);
    assert(!YMCMixPlanForGrids(20,20,unsupported,gb).beatAligned);
    island[1762]=1;island[1763]=.4f;  // one omission inside overlap
    island[1962]=island[1963]=0;      // the terminal onset is outside it
    assert(YMCBeatGridEstimate(island,2000,100).confidence>.6);
    // At 171.4 BPM the nearly tied double period can win preference but
    // has no coherent phase. A strongly supported exact half-period grid
    // must be recovered, without relaxing coverage or accepting weak evidence.
    pulse(island,2000,35,0);
    YMCBeatGrid rapid=YMCBeatGridEstimate(island,2000,100);
    assert(fabs(rapid.period-.35)<1e-9&&rapid.confidence>.8);
    assert(YMCMixPlanForGrids(20,20,rapid,rapid).beatAligned);
    island[0]=island[1]=island[35]=island[36]=0;
    assert(YMCBeatGridEstimate(island,2000,100).confidence==0);
    // A distinct slow pulse with much weaker intermediate transients keeps
    // its original period rather than being promoted to double tempo.
    pulse(island,2000,70,0);
    for(size_t i=35;i<2000;i+=70){island[i]=.10f;if(i+1<2000)island[i+1]=.04f;}
    YMCBeatGrid accented=YMCBeatGridEstimate(island,2000,100);
    assert(fabs(accented.period-.70)<1e-9&&accented.confidence>.6);
    assert(YMCBeatGridEstimate(quiet,1600,100).confidence==0);
    assert(YMCBeatGridEstimate(a,100,100).confidence==0);
    quiet[1]=NAN;assert(YMCBeatGridEstimate(quiet,1600,100).confidence==0);
    assert(!YMCMixPlanForGrids(16,16,ga,(YMCBeatGrid){.8,0,.9}).beatAligned);
    assert(!YMCMixPlanForGrids(1,1,ga,gb).beatAligned);
    assert(!YMCMixPlanForGrids(NAN,16,ga,gb).beatAligned);
    // Beat #187 is exactly frame 2886786 at 44.1 kHz. Going one sample
    // short must select the prior beat; an exact endpoint must not lose it.
    const YMCBeatGrid edge={.35,.01,1};
    const double edgeFrame=2886786, hz=44100;
    for(int offset=-1;offset<=1;offset++){
        const double end=(edgeFrame+offset)/hz;
        const YMCMixPlan q=YMCMixPlanForGrids(end,10,edge,edge);
        const double expected=offset<0?65.11:65.46;
        assert(q.beatAligned&&fabs(q.outgoingStart+q.seconds-expected)<1e-9);
    }
    // Even a mathematically exact endpoint may round up when its overlap
    // is subtracted and then re-added. Preserve the strict playback bound.
    const YMCBeatGrid exact={.35,0,1};
    const double exactEnd=47600.0/8000.0;
    const YMCMixPlan exactPlan=YMCMixPlanForGrids(exactEnd,5,exact,exact);
    assert(exactPlan.beatAligned&&exactPlan.outgoingStart>=0);
    assert(exactPlan.outgoingStart+exactPlan.seconds<=exactEnd);
    assert(llround((exactPlan.outgoingStart+exactPlan.seconds)*8000)==47600);
    for(int i=0;i<=1000;i++){YMCMixGains g=YMCMixGainsAt(i/1000.0);assert(g.outgoing>=0&&g.incoming>=0&&g.outgoing+g.incoming<=1.00000001);}
    assert(YMCMixGainsAt(0).outgoing==1&&fabs(YMCMixGainsAt(1).incoming-1)<1e-9);
    printf("PASS: synthetic 120/115.4 BPM onset grids, phase, transition bounds, sparse/drifting grid rejection, tolerated missing pulses, safe fallback and bounded gain\n");
}
