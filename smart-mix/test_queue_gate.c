#include "YMCQueueGate.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    YMCQueueGate g={0};
    assert(!YMCQueueBegin(&g,true)); // default off
    YMCQueueConfigure(&g,true,false);
    assert(!YMCQueueBegin(&g,true)); // native overlap path is NOT proven
    YMCQueueConfigure(&g,true,true); // synthetic future capability, not a host claim
    assert(!YMCQueueBegin(&g,false));
    uint64_t a=YMCQueueBegin(&g,true);assert(a&&!YMCQueueBegin(&g,true));
    assert(!YMCQueueComplete(&g,a,false,true)&&g.phase==YMCQueueIdle);
    uint64_t b=YMCQueueBegin(&g,true);assert(b&&b!=a);
    assert(!YMCQueueComplete(&g,a,true,true)&&g.phase==YMCQueueAnalyzing);
    assert(!YMCQueueComplete(&g,b,true,false)&&g.phase==YMCQueueIdle);
    for(int reason=YMCQueueChanged;reason<=YMCQueueSourceRemoved;reason++){
        uint64_t token=YMCQueueBegin(&g,true);assert(token);
        YMCQueueInvalidate(&g,(YMCQueueInvalidation)reason);
        assert(!YMCQueueComplete(&g,token,true,true));
        token=YMCQueueBegin(&g,true);assert(YMCQueueComplete(&g,token,true,true));
        YMCQueueInvalidate(&g,(YMCQueueInvalidation)reason);
        assert(!YMCQueueConsume(&g,token,true));
    }
    uint64_t c=YMCQueueBegin(&g,true);assert(YMCQueueComplete(&g,c,true,true));
    assert(!YMCQueueConsume(&g,c,false)); // queue changed right before handoff
    c=YMCQueueBegin(&g,true);assert(YMCQueueComplete(&g,c,true,true));
    assert(YMCQueueConsume(&g,c,true)&&!YMCQueueConsume(&g,c,true));
    c=YMCQueueBegin(&g,true);YMCQueueConfigure(&g,false,true);
    assert(!YMCQueueComplete(&g,c,true,true)&&!YMCQueueBegin(&g,true));
    puts("PASS: fail-closed native capability, authorization, generation, cancellation and single handoff");
}
