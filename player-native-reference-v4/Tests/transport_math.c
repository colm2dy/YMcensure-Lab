#include "../Sources/YMCTransportMath.h"
#include <assert.h>
#include <string.h>
int main(void) {
    assert(ymc_seek(0,200)==0 && ymc_seek(1,200)==200 && ymc_seek(.5,200)==100);
    assert(ymc_position(-1,200)==0 && ymc_position(300,200)==200 && ymc_position(NAN,200)==0);
    assert(ymc_seek(NAN,200)==0 && ymc_seek(.5,INFINITY)==0 && ymc_seek(.5,-2)==0);
    char b[32]; ymc_clock(b,sizeof b,3661.999); assert(!strcmp(b,"1:01:01"));
    ymc_clock(b,sizeof b,65); assert(!strcmp(b,"1:05")); ymc_clock(b,sizeof b,INFINITY); assert(!strcmp(b,"--:--"));
    puts("PASS: transport bounds, seek endpoints, finite time and formatting");
}
