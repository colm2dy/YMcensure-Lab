#pragma once
#import <Foundation/Foundation.h>
#import <math.h>
#import <stdlib.h>
#import "YMCLyricsGuard.h"

static inline BOOL ValidLyricsID(NSString *tid) {
    return [tid isKindOfClass:NSString.class] && tid.length && tid.length <= 24 &&
        [tid rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location == NSNotFound;
}

static inline NSString *LyricsString(id value) {
    if (![value isKindOfClass:[NSString class]] || [value length] > 128 * 1024) return nil;
    NSString *clean = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSData *bytes=[clean dataUsingEncoding:NSUTF8StringEncoding];
    return YMCLyricsPayloadOK(bytes.bytes,bytes.length) ? clean : nil;
}

static inline BOOL IsTimedLyrics(NSString *text) {
    return text.length && [text rangeOfString:@"(?m)^\\s*\\[\\d{1,3}:\\d{2}(?:[.:]\\d{1,3})?\\]" options:NSRegularExpressionSearch].location != NSNotFound;
}

static inline NSString *TimedLyricsString(id value) {
    NSString *text = LyricsString(value);
    return IsTimedLyrics(text) ? text : nil;
}

// A native lyric API response is useful only if it points to a usable
// HTTPS download or our already validated inline text. Do not fetch it here.
static inline BOOL LyricsDownloadURLValid(id raw) {
    if(![raw isKindOfClass:NSString.class]||![raw length])return NO;
    NSString *s=raw,*prefix=@"data:text/plain;charset=utf-8,";
    if([s hasPrefix:prefix]){
        if(s.length>YMC_LYRICS_MAX_BYTES*3u+prefix.length)return NO;
        return LyricsString([[s substringFromIndex:prefix.length] stringByRemovingPercentEncoding])!=nil;
    }
    if(s.length>4096)return NO;
    NSURL *url=[NSURL URLWithString:s];
    return [url.scheme.lowercaseString isEqual:@"https"]&&url.host.length&&
        !url.user.length&&!url.password.length&&!url.fragment.length&&(!url.port||url.port.integerValue==443);
}

// Normalized interchange format; never invents text or timing.
static inline NSDictionary *LyricsEntry(id value) {
    if (![value isKindOfClass:[NSDictionary class]]) return nil;
    NSString *plain = LyricsString(value[@"plain"]) ?: LyricsString(value[@"plainLyrics"]);
    NSString *synced = TimedLyricsString(value[@"synced"]) ?: TimedLyricsString(value[@"syncedLyrics"]) ?: TimedLyricsString(value[@"lrc"]);
    return (plain || synced) ? @{@"plain": plain ?: @"", @"synced": synced ?: @""} : nil;
}

static inline NSString *LyricsMetadataNorm(id value) {
    if (![value isKindOfClass:NSString.class] || [value length]>1024) return nil;
    NSString *s=[[(NSString *)value precomposedStringWithCanonicalMapping] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    // Preserve punctuation and edition markers (live/remix/etc.), normalize whitespace/case only.
    s=[s stringByReplacingOccurrencesOfString:@"\\s+" withString:@" " options:NSRegularExpressionSearch range:NSMakeRange(0,s.length)];
    s=[s lowercaseStringWithLocale:[[NSLocale alloc]initWithLocaleIdentifier:@"en_US_POSIX"]];
    if(!s.length || [s containsString:@"\x1f"])return nil;
    return s;
}
static inline NSString *LyricsMetadataKey(id title,id artist) {
    NSString *t=LyricsMetadataNorm(title),*a=LyricsMetadataNorm(artist);
    return t&&a?[NSString stringWithFormat:@"%@\x1f%@",t,a]:nil;
}
static inline NSInteger LyricsDuration(id duration) {
    if(![duration isKindOfClass:NSNumber.class])return 0;
    double d=[duration doubleValue];
    return isfinite(d)&&d>=1000&&d<=24*60*60*1000&&floor(d)==d?(NSInteger)d:0;
}
// Host lists contain partial representations of the exact same track ID.
// Never erase a previously observed artist/duration solely because a list row
// omits it; retain fields only when title and any supplied metadata agree.
static inline NSDictionary *LyricsMergeSeenMetadata(NSDictionary *previous,NSString *title,NSString *artist,NSInteger durationMs) {
    NSString *t=LyricsMetadataNorm(title),*a=LyricsMetadataNorm(artist);
    NSInteger d=LyricsDuration(@(durationMs)),oldD=0;
    previous=[previous isKindOfClass:NSDictionary.class]?previous:nil;
    NSString *oldT=LyricsMetadataNorm(previous[@"t"]),*oldA=LyricsMetadataNorm(previous[@"a"]);
    oldD=LyricsDuration(previous[@"d"]);
    BOOL same=t&&oldT&&[t isEqual:oldT]&&(!a||!oldA||[a isEqual:oldA])&&
        (!d||!oldD||d==oldD);
    return @{@"t":title?:@"",@"a":a?artist:(same&&oldA?previous[@"a"]:@""),@"d":@(d?d:(same?oldD:0))};
}

static inline BOOL LyricsMetadataMatches(id title,id artist,NSInteger duration,NSDictionary *row){
    NSString *k=LyricsMetadataKey(title,artist),*r=LyricsMetadataKey(row[@"title"],row[@"artist"]);
    NSInteger d=LyricsDuration(row[@"durationMs"]);
    return k&&r&&[k isEqualToString:r]&&duration>0&&d>0&&llabs((long long)d-duration)<=2000;
}

// Import is all-or-nothing. LyricsEntry deliberately tolerates an invalid
// optional field when the other field is usable (including legacy database loads).
// A versioned local database must not silently discard malformed supplied
// fields or aliases before replacing the previous import.
static inline BOOL LyricsDatabaseFieldValid(id raw,BOOL timed) {
    if(!raw)return YES; // absent optional field
    if(![raw isKindOfClass:NSString.class]||[raw length]>128*1024)return NO;
    if(!timed)return YES;
    NSString *clean=LyricsString(raw);
    return !clean||IsTimedLyrics(clean); // empty/whitespace optional field
}
static inline BOOL LyricsDatabaseFieldsValid(NSDictionary *row) {
    return LyricsDatabaseFieldValid(row[@"plain"],NO)&&
           LyricsDatabaseFieldValid(row[@"plainLyrics"],NO)&&
           LyricsDatabaseFieldValid(row[@"synced"],YES)&&
           LyricsDatabaseFieldValid(row[@"syncedLyrics"],YES)&&
           LyricsDatabaseFieldValid(row[@"lrc"],YES);
}

// A database is a versioned JSON object with tracks. Preserve the original
// lookup and duplicate-ID rules, and optionally validate every supplied text
// field before accepting a new import. Do not apply the new strict policy to
// previously saved databases on upgrade.
static inline NSDictionary *LyricsDatabaseIndexWithStrictFields(id value,BOOL strictFields) {
    if(![value isKindOfClass:NSDictionary.class]||![value[@"version"] isEqual:@1]||
       ![value[@"tracks"] isKindOfClass:NSArray.class]||[value[@"tracks"] count]>10000)return nil;
    NSMutableDictionary *byID=[NSMutableDictionary dictionary],*byMeta=[NSMutableDictionary dictionary];
    for(id raw in value[@"tracks"]){
        if(![raw isKindOfClass:NSDictionary.class])return nil;
        NSDictionary *row=raw;
        if(strictFields&&!LyricsDatabaseFieldsValid(row))return nil;
        NSDictionary *entry=LyricsEntry(row);
        if(!entry)return nil;
        NSString *tid=row[@"id"];
        BOOL hasID=ValidLyricsID(tid);
        if(tid&&!hasID)return nil;
        NSString *key=LyricsMetadataKey(row[@"title"],row[@"artist"]);
        NSInteger duration=LyricsDuration(row[@"durationMs"]);
        if(!hasID&&(!key||!duration))return nil;
        if(hasID){
            if(byID[tid])return nil;
            byID[tid]=entry;
            // Exact IDs only; do not make an explicitly identified version eligible
            // for a different version's metadata match.
        }else{
            NSMutableArray *candidates=byMeta[key];if(!candidates){candidates=[NSMutableArray array];byMeta[key]=candidates;}
            [candidates addObject:@{@"durationMs":@(duration),@"entry":entry}];
        }
    }
    NSMutableDictionary *immutableMeta=[NSMutableDictionary dictionary];
    for(NSString *key in byMeta)immutableMeta[key]=[byMeta[key] copy];
    return @{@"byID":byID.copy,@"byMeta":immutableMeta.copy,@"count":@([value[@"tracks"] count])};
}

// Existing on-disk databases may contain a valid text alongside a field that
// older releases ignored. Keep those entries readable after upgrading.
static inline NSDictionary *LyricsDatabaseIndex(id value) {
    return LyricsDatabaseIndexWithStrictFields(value,NO);
}
// New user-selected imports use the strict all-fields validation before the
// existing atomic write. The matching rules and resulting index stay the same.
static inline NSDictionary *LyricsDatabaseIndexForImport(id value) {
    return LyricsDatabaseIndexWithStrictFields(value,YES);
}

static inline NSDictionary *LyricsDatabaseLookup(NSDictionary *idx,NSString *tid,NSString *title,NSString *artist,NSInteger duration) {
    if(ValidLyricsID(tid)){NSDictionary *exact=idx[@"byID"][tid];if(exact)return exact;}
    NSString *key=LyricsMetadataKey(title,artist);if(!key||duration<=0)return nil;
    NSDictionary *match=nil;
    for(NSDictionary *candidate in idx[@"byMeta"][key]){
        NSInteger d=[candidate[@"durationMs"] integerValue];
        if(llabs((long long)d-duration)>2000)continue;
        if(match)return nil; // two editions are plausible: do not guess.
        match=candidate[@"entry"];
    }
    return match;
}

static inline BOOL LyricsSourceUsesMetadata(NSString *source){
    return [source containsString:@"{title}"]||[source containsString:@"{artist}"]||[source containsString:@"{duration_ms}"];
}
static inline NSString *LyricsEscapeParameter(NSString *s){
    NSCharacterSet *safe=[NSCharacterSet characterSetWithCharactersInString:@"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"];
    return [s stringByAddingPercentEncodingWithAllowedCharacters:safe];
}

// Exact ID or all three metadata fields; placeholders cannot occur in the authority.
// No user info, fragments, plaintext HTTP, unknown parameters or embedded credentials.
static inline NSURL *LyricsSourceURLWithMetadata(NSString *source,NSString *tid,NSString *title,NSString *artist,NSInteger duration){
    if(!ValidLyricsID(tid)||![source isKindOfClass:NSString.class]||!source.length||source.length>2048)return nil;
    if(![source.lowercaseString hasPrefix:@"https://"])return nil;
    NSString *rest=[source substringFromIndex:8];
    NSRange end=[rest rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/?#"]];
    NSString *authority=end.location==NSNotFound?rest:[rest substringToIndex:end.location];
    if(!authority.length||[authority containsString:@"{"]||[authority containsString:@"}"]||[authority containsString:@"@"])return nil;
    BOOL meta=LyricsSourceUsesMetadata(source);
    NSArray *tags=@[@"{id}",@"{title}",@"{artist}",@"{duration_ms}"];
    for(NSString *tag in tags)if([source componentsSeparatedByString:tag].count>2)return nil;
    if(![source containsString:@"{id}"]&&!meta)return nil;
    if(meta&&(![source containsString:@"{title}"]||![source containsString:@"{artist}"]||![source containsString:@"{duration_ms}"]||
       !LyricsMetadataKey(title,artist)||duration<=0))return nil;
    NSString *resolved=[source stringByReplacingOccurrencesOfString:@"{id}" withString:tid];
    if(meta){
        resolved=[resolved stringByReplacingOccurrencesOfString:@"{title}" withString:LyricsEscapeParameter(title)];
        resolved=[resolved stringByReplacingOccurrencesOfString:@"{artist}" withString:LyricsEscapeParameter(artist)];
        resolved=[resolved stringByReplacingOccurrencesOfString:@"{duration_ms}" withString:[NSString stringWithFormat:@"%ld",(long)duration]];
    }
    if([resolved containsString:@"{"]||[resolved containsString:@"}"])return nil;
    NSURLComponents *c=[NSURLComponents componentsWithString:resolved];
    if(![c.scheme.lowercaseString isEqualToString:@"https"]||!c.host.length||c.user||c.password||c.fragment)return nil;
    return c.URL;
}
static inline NSURL *LyricsSourceURL(NSString *source,NSString *tid){return LyricsSourceURLWithMetadata(source,tid,nil,nil,0);}
