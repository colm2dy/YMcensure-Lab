#ifndef YMC_IMPORT_PRESENTATION_H
#define YMC_IMPORT_PRESENTATION_H
#include <stdbool.h>
#include <stdint.h>

typedef enum {
    YMCImportIdle=0, YMCImportChoosing, YMCImportReading,
    YMCImportSucceeded, YMCImportFailed
} YMCImportPhase;
typedef struct { YMCImportPhase phase; uint64_t generation; } YMCImportPresentation;
static inline bool YMCImportBusy(YMCImportPresentation s) {
    return s.phase==YMCImportChoosing||s.phase==YMCImportReading;
}
static inline uint64_t YMCImportBegin(YMCImportPresentation *s) {
    if(!s||YMCImportBusy(*s))return 0;
    if(++s->generation==0)++s->generation;
    s->phase=YMCImportChoosing;return s->generation;
}
static inline bool YMCImportPicked(YMCImportPresentation *s,uint64_t token) {
    if(!s||!token||s->generation!=token||s->phase!=YMCImportChoosing)return false;
    s->phase=YMCImportReading;return true;
}
static inline bool YMCImportCancel(YMCImportPresentation *s,uint64_t token) {
    if(!s||!token||s->generation!=token||s->phase!=YMCImportChoosing)return false;
    s->phase=YMCImportIdle;return true;
}
static inline bool YMCImportFinish(YMCImportPresentation *s,uint64_t token,bool success) {
    if(!s||!token||s->generation!=token||s->phase!=YMCImportReading)return false;
    s->phase=success?YMCImportSucceeded:YMCImportFailed;return true;
}
#endif
