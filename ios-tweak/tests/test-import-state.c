#include "../YMCImportPresentation.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    YMCImportPresentation s={0};
    assert(!YMCImportBusy(s));
    uint64_t first=YMCImportBegin(&s); assert(first&&YMCImportBusy(s));
    assert(!YMCImportBegin(&s));assert(!YMCImportFinish(&s,first,true));
    assert(YMCImportCancel(&s,first)&&s.phase==YMCImportIdle);
    assert(!YMCImportPicked(&s,first));
    uint64_t second=YMCImportBegin(&s);assert(second&&second!=first);
    assert(!YMCImportCancel(&s,first)&&!YMCImportPicked(&s,first));
    assert(YMCImportPicked(&s,second)&&s.phase==YMCImportReading);
    assert(!YMCImportPicked(&s,second)&&!YMCImportCancel(&s,second)&&!YMCImportBegin(&s));
    assert(!YMCImportFinish(&s,first,true));
    assert(YMCImportFinish(&s,second,false)&&s.phase==YMCImportFailed&&!YMCImportBusy(s));
    assert(!YMCImportFinish(&s,second,true));
    uint64_t third=YMCImportBegin(&s);assert(third!=second);
    assert(YMCImportPicked(&s,third)&&YMCImportFinish(&s,third,true));
    assert(s.phase==YMCImportSucceeded&&!YMCImportBusy(s));
    puts("PASS: import selection, cancel, busy guard, stale callbacks, success/error and retry");
    return 0;
}
