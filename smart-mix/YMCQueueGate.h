#ifndef YMC_QUEUE_GATE_H
#define YMC_QUEUE_GATE_H
#include <stdbool.h>
#include <stdint.h>

typedef enum { YMCQueueIdle=0,YMCQueueAnalyzing,YMCQueueReady } YMCQueuePhase;
typedef enum { YMCQueueChanged,YMCQueueSeek,YMCQueuePause,YMCQueueInterrupted,
    YMCQueueRouteChanged,YMCQueueDisabled,YMCQueueSourceRemoved } YMCQueueInvalidation;
typedef struct { uint64_t generation; YMCQueuePhase phase; bool enabled,overlapVerified; } YMCQueueGate;

// Main-thread serialized state only. The worker must revalidate token and
// current item identities before any handoff. No player or I/O operations.
static inline void YMCQueueInvalidate(YMCQueueGate *g,YMCQueueInvalidation reason) {
    (void)reason;
    if(!g)return;
    if(++g->generation==0)++g->generation;
    g->phase=YMCQueueIdle;
}
static inline void YMCQueueConfigure(YMCQueueGate *g,bool enabled,bool verified) {
    if(!g)return;
    if(g->enabled!=enabled||g->overlapVerified!=verified)YMCQueueInvalidate(g,YMCQueueDisabled);
    g->enabled=enabled;g->overlapVerified=verified;
}
static inline uint64_t YMCQueueBegin(YMCQueueGate *g,bool authorizedPair) {
    if(!g||!g->enabled||!g->overlapVerified||!authorizedPair||g->phase!=YMCQueueIdle)return 0;
    YMCQueueInvalidate(g,YMCQueueChanged);
    g->phase=YMCQueueAnalyzing;return g->generation;
}
static inline bool YMCQueueComplete(YMCQueueGate *g,uint64_t token,bool pairCurrent,bool qualityOK) {
    if(!g||!token||g->generation!=token||g->phase!=YMCQueueAnalyzing)return false;
    if(!g->enabled||!g->overlapVerified||!pairCurrent||!qualityOK){YMCQueueInvalidate(g,YMCQueueChanged);return false;}
    g->phase=YMCQueueReady;return true;
}
static inline bool YMCQueueConsume(YMCQueueGate *g,uint64_t token,bool pairCurrent) {
    if(!g||!token||g->generation!=token||g->phase!=YMCQueueReady)return false;
    bool ok=g->enabled&&g->overlapVerified&&pairCurrent;
    YMCQueueInvalidate(g,YMCQueueChanged);
    return ok;
}
#endif
