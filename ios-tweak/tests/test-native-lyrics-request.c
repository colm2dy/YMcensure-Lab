#include "../YMCLyricsRequestGate.h"
#include <assert.h>
#include <pthread.h>
#include <stdio.h>
typedef struct { YMCLyricsRequestGate *g; unsigned won; } Race;
static void *deliver(void *p){ Race *r=p;if(YMCLRStartDelivery(r->g))r->won=1;return 0; }
int main(void){
 YMCLyricsRequestGate g={0};assert(YMCLRActive(&g));YMCLRCancel(&g);
 assert(!YMCLRActive(&g)&&!YMCLRStartDelivery(&g)&&!YMCLRDelivering(&g));
 g=(YMCLyricsRequestGate){0};assert(YMCLRStartDelivery(&g)&&YMCLRDelivering(&g));
 assert(!YMCLRStartDelivery(&g)&&!YMCLRActive(&g));YMCLRCancel(&g);YMCLRFinish(&g);
 assert(!YMCLRDelivering(&g)&&!YMCLRStartDelivery(&g));
 g=(YMCLyricsRequestGate){0};assert(YMCLRStartDelivery(&g));YMCLRFinish(&g);
 assert(!YMCLRActive(&g)&&!YMCLRDelivering(&g)&&!YMCLRStartDelivery(&g));
 for(unsigned i=0;i<500;i++){
  g=(YMCLyricsRequestGate){0};Race a={&g,0},b={&g,0};pthread_t x,y;
  assert(!pthread_create(&x,0,deliver,&a));assert(!pthread_create(&y,0,deliver,&b));
  assert(!pthread_join(x,0)&&!pthread_join(y,0));assert(a.won+b.won==1);
  YMCLRCancel(&g);assert(!YMCLRDelivering(&g));
 }
 puts("PASS native lyrics request gate: cancellation before/during delivery, exact-once terminal, 500 concurrent delivery races");
}
