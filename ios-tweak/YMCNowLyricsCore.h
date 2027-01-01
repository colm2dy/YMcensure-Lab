#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

// Pure bounded timing model. Text bytes are only referenced from supplied LRC.
#define YMC_NL_MAX_BYTES (256u * 1024u)
#define YMC_NL_MAX_LINES 4096u
typedef struct { int64_t ms; size_t start, length; unsigned order; } YMCNLLine;
static inline bool YMCNLDigit(char c) { return c >= '0' && c <= '9'; }
static inline bool YMCNLSpace(char c) { return c == ' ' || c == '\t' || c == '\r'; }
static inline bool YMCNLTag(const char *s, size_t n, size_t *used, int64_t *ms) {
    if (n < 6 || s[0] != '[') return false;
    size_t i = 1; unsigned minute = 0, m = 0;
    while (i < n && YMCNLDigit(s[i]) && m < 3) { minute = minute * 10 + (unsigned)(s[i++] - '0'); m++; }
    if (!m || i >= n || s[i++] != ':' || i+2 >= n || !YMCNLDigit(s[i]) || !YMCNLDigit(s[i+1])) return false;
    unsigned second = (unsigned)(s[i]-'0')*10 + (unsigned)(s[i+1]-'0'); i+=2;
    if (second >= 60) return false;
    unsigned fraction = 0, f = 0;
    if (i < n && (s[i] == '.' || s[i] == ':')) {
        i++;
        while (i < n && YMCNLDigit(s[i]) && f < 3) { fraction = fraction*10 + (unsigned)(s[i++]-'0'); f++; }
        if (!f) return false;
        while (f++ < 3) fraction *= 10;
    }
    if (i >= n || s[i] != ']') return false;
    *used=i+1; *ms=(int64_t)minute*60000+(int64_t)second*1000+fraction; return true;
}
static inline int YMCNLCompare(const void *a, const void *b) {
    const YMCNLLine *x=a, *y=b;
    if (x->ms != y->ms) return x->ms < y->ms ? -1 : 1;
    return x->order < y->order ? -1 : x->order > y->order;
}
static inline bool YMCNLOffset(const char *s, size_t n, int64_t *ms) {
    if (n<10 || memcmp(s,"[offset:",8)!=0) return false;
    size_t i=8; int sign=1; int64_t v=0; unsigned digits=0;
    if(i<n&&(s[i]=='+'||s[i]=='-')) { if(s[i]=='-') sign=-1; i++; }
    while(i<n&&YMCNLDigit(s[i])&&digits<7) { v=v*10+(s[i++]-'0'); digits++; }
    if(!digits||i+1!=n||s[i]!=']'||v>600000) return false;
    *ms=v*sign; return true;
}
static inline size_t YMCNLParse(const char *s,size_t n,YMCNLLine *out,size_t cap) {
    if (!s||!out||!n||n>YMC_NL_MAX_BYTES||!cap||cap>YMC_NL_MAX_LINES||memchr(s,0,n)) return 0;
    size_t k=0,pos=0; int64_t offset=0; bool hasOffset=false;
    if(n>=3&&(unsigned char)s[0]==0xef&&(unsigned char)s[1]==0xbb&&(unsigned char)s[2]==0xbf) pos=3;
    while(pos<n){
        size_t e=pos; while(e<n&&s[e]!='\n'&&s[e]!='\r') e++;
        size_t left=pos,right=e;
        while(left<right&&YMCNLSpace(s[left]))left++;
        while(right>left&&YMCNLSpace(s[right-1]))right--;
        int64_t off;
        if(YMCNLOffset(s+left,right-left,&off)) { if(hasOffset&&off!=offset)return 0; offset=off;hasOffset=true; }
        else {
            size_t start=left, first=k, used; int64_t ms;
            while(YMCNLTag(s+start,right-start,&used,&ms)){
                if(k>=cap)return 0;
                out[k]=(YMCNLLine){.ms=ms,.order=(unsigned)k};k++;start+=used;
            }
            if(k>first){
                while(start<right&&YMCNLSpace(s[start]))start++;
                // Empty timestamped lines mark instrumental gaps. Reject an
                // invalid additional bracket tag instead of displaying it.
                if(start<right&&s[start]=='['&&start+1<right&&YMCNLDigit(s[start+1]))return 0;
                for(size_t j=first;j<k;j++){out[j].start=start;out[j].length=right-start;}
            }
        }
        pos=e;while(pos<n&&(s[pos]=='\r'||s[pos]=='\n'))pos++;
    }
    for(size_t i=0;i<k;i++){out[i].ms+=offset;if(out[i].ms<0)out[i].ms=0;}
    qsort(out,k,sizeof(*out),YMCNLCompare);
    return k;
}
// Last timestamp at or before playback time, including explicitly blank cues.
static inline ptrdiff_t YMCNLIndex(const YMCNLLine *lines,size_t n,int64_t ms){
    if(!lines||!n||ms<0)return -1;
    size_t lo=0,hi=n;
    while(lo<hi){size_t m=lo+(hi-lo)/2;if(lines[m].ms<=ms)lo=m+1;else hi=m;}
    return lo?(ptrdiff_t)(lo-1):-1;
}
// Host snapshots establish the clock. Unknown, unsupported or out-of-range values
// never create a fake playback position. A paused track does not advance.
static inline bool YMCNLPosition(double elapsed,double rate,double duration,double anchor,double now,double *out) {
    if (!out||!isfinite(elapsed)||!isfinite(rate)||!isfinite(duration)||!isfinite(anchor)||!isfinite(now)||
        duration<=0||duration>86400||elapsed<0||elapsed>duration+1||rate<0||rate>4||now<anchor) return false;
    double p=elapsed+(now-anchor)*rate;
    if(!isfinite(p))return false;
    *out=fmin(duration,fmax(0,p));return true;
}

// A missing field is different from an explicit zero or an invalid sample.
// Pair fragments only after the caller proved that the media item is the same.
typedef struct {
    double elapsed, rate, anchor;
    bool hasElapsed, hasRate;
} YMCNLClock;
static inline YMCNLClock YMCNLJoinClock(YMCNLClock old,YMCNLClock next,bool sameItem,double duration){
    if(!sameItem)return next;
    if(!next.hasRate&&old.hasRate){next.rate=old.rate;next.hasRate=true;}
    if(!old.hasElapsed)return next;
    if(next.hasElapsed){
        // Repeated artwork/metadata writes must not freeze a running clock.
        if(next.elapsed==old.elapsed&&next.hasRate&&old.hasRate&&next.rate==old.rate)
            next.anchor=old.anchor;
        return next;
    }
    if(old.hasRate&&next.hasRate&&old.rate!=next.rate){
        // A pause or resume without a seek starts at the last proven position.
        next.hasElapsed=YMCNLPosition(old.elapsed,old.rate,duration,old.anchor,next.anchor,&next.elapsed);
        return next;
    }
    next.elapsed=old.elapsed;next.hasElapsed=true;
    if(old.hasRate)next.anchor=old.anchor;
    return next;
}
