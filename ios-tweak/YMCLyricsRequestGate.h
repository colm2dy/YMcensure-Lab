#pragma once
#include <stdint.h>
#include <stdbool.h>

// One request owns its own state; an obsolete NSURLProtocol cannot publish
// lyrics after stopLoading or start a second terminal delivery.
typedef struct { uint32_t state; } YMCLyricsRequestGate;
enum { YMC_LR_ACTIVE=0,YMC_LR_DELIVERING=1,YMC_LR_CANCELLED=2,YMC_LR_FINISHED=3 };
static inline bool YMCLRActive(const YMCLyricsRequestGate *g){
 return __atomic_load_n(&g->state,__ATOMIC_ACQUIRE)==YMC_LR_ACTIVE;
}
static inline bool YMCLRStartDelivery(YMCLyricsRequestGate *g){
 uint32_t expected=YMC_LR_ACTIVE;
 return __atomic_compare_exchange_n(&g->state,&expected,YMC_LR_DELIVERING,false,__ATOMIC_ACQ_REL,__ATOMIC_ACQUIRE);
}
static inline bool YMCLRDelivering(const YMCLyricsRequestGate *g){
 return __atomic_load_n(&g->state,__ATOMIC_ACQUIRE)==YMC_LR_DELIVERING;
}
static inline void YMCLRCancel(YMCLyricsRequestGate *g){
 __atomic_store_n(&g->state,YMC_LR_CANCELLED,__ATOMIC_RELEASE);
}
static inline void YMCLRFinish(YMCLyricsRequestGate *g){
 uint32_t expected=YMC_LR_DELIVERING;
 (void)__atomic_compare_exchange_n(&g->state,&expected,YMC_LR_FINISHED,false,__ATOMIC_ACQ_REL,__ATOMIC_ACQUIRE);
}
