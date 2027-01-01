#include "../YMCLyricsGuard.h"
#include <assert.h>
#include <stdio.h>
#define GOOD(x) assert(YMCLyricsPayloadOK(x,sizeof(x)-1))
#define BAD(x) assert(!YMCLyricsPayloadOK(x,sizeof(x)-1))
int main(void){
 GOOD("[00:02.30] Synthetic cue\n[00:04] Другой тест\n[00:06]");
 GOOD("Тестовое предложение <3\nВторая строка");
 BAD("Message 431</h1><pre>reason: Request Header Fields Too Large</pre>");
 BAD("<!DOCTYPE HTML><html><body>Failure</body></html>");
 BAD("[00:01.00] <h1>Message 431</h1>"); BAD("HTTP ERROR 431");
 BAD("\t\n\r "); BAD("a\0b"); BAD("a\x01" "b");
 assert(!YMCLyricsPayloadOK(NULL,7)); assert(!YMCLyricsPayloadOK("x",YMC_LYRICS_MAX_BYTES+1));
 puts("PASS lyrics guard: screenshot 431, HTML, fake timed error, control bytes, legitimate synthetic plain/LRC");
}
