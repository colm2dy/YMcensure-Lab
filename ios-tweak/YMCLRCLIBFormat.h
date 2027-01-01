#pragma once
#import <Foundation/Foundation.h>
#import "YMCLyricsFormat.h"
#import <CoreFoundation/CoreFoundation.h>

// LRCLIB v2 search returns only metadata. Fetch text for one exact record,
// never fetch entire result sets or use a Yandex ID as an LRCLIB ID.
static inline BOOL YMCLRCLIBDuration(id raw,double *out) {
    if(![raw isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)raw)==CFBooleanGetTypeID())return NO;
    double d=[raw doubleValue];if(!isfinite(d)||d<1||d>86400)return NO;
    if(out)*out=d;return YES;
}
static inline NSString *YMCLRCLIBID(id raw){
    double d;if(![raw isKindOfClass:NSNumber.class]||CFGetTypeID((__bridge CFTypeRef)raw)==CFBooleanGetTypeID())return nil;
    d=[raw doubleValue];if(!isfinite(d)||d<1||d>9007199254740991.0||floor(d)!=d)return nil;
    return [NSString stringWithFormat:@"%llu",(unsigned long long)d];
}
static inline NSString *YMCLRCLIBCleanTitle(id t){
    if(![t isKindOfClass:NSString.class])return nil;
    NSString *s=t;if([s hasSuffix:@" ✓"])s=[s substringToIndex:s.length-2];
    return LyricsMetadataNorm(s);
}
static inline BOOL YMCLRCLIBMetadata(NSDictionary *row,NSString *title,NSString *artist,NSString *album,NSInteger ms){
    if(![row isKindOfClass:NSDictionary.class]||ms<1000||ms>86400000)return NO;
    NSString *t=YMCLRCLIBCleanTitle(title),*a=LyricsMetadataNorm(artist);
    if(!t||!a||![t isEqual:LyricsMetadataNorm(row[@"trackName"])]||![a isEqual:LyricsMetadataNorm(row[@"artistName"])])return NO;
    NSString *expectedAlbum=LyricsMetadataNorm(album);
    if(expectedAlbum&&![expectedAlbum isEqual:LyricsMetadataNorm(row[@"albumName"])])return NO;
    double seconds;if(!YMCLRCLIBDuration(row[@"duration"],&seconds)||fabs(seconds*1000-ms)>2000.0)return NO;
    if([row[@"instrumental"] isEqual:@YES])return NO;
    return YES;
}
static inline NSString *YMCLRCLIBUniqueRecord(id rows,NSString *title,NSString *artist,NSString *album,NSInteger ms){
    if(![rows isKindOfClass:NSArray.class]||[rows count]>100)return nil;
    NSString *found=nil;
    for(id raw in (NSArray *)rows){
        if(![raw isKindOfClass:NSDictionary.class])continue;
        NSDictionary *r=raw;
        if(!YMCLRCLIBMetadata(r,title,artist,album,ms)||![r[@"hasSyncedLyrics"] isEqual:@YES])continue;
        NSString *identifier=YMCLRCLIBID(r[@"id"]);if(!identifier)continue;
        if(found&&![found isEqual:identifier])return nil; // ambiguous releases fail closed
        found=identifier;
    }
    return found;
}
static inline NSDictionary *YMCLRCLIBEntry(id raw,NSString *selectedID,NSString *title,NSString *artist,NSString *album,NSInteger ms){
    if(![raw isKindOfClass:NSDictionary.class])return nil;
    NSDictionary *r=raw;
    if(!selectedID.length||![selectedID isEqual:YMCLRCLIBID(r[@"id"])]||
       !YMCLRCLIBMetadata(r,title,artist,album,ms))return nil;
    NSString *sync=TimedLyricsString(r[@"syncedLyrics"]);
    if(!sync.length)return nil;
    return @{@"synced":sync,@"plain":LyricsString(r[@"plainLyrics"])?:@""};
}
static inline NSURL *YMCLRCLIBSearchURL(NSString *title,NSString *artist,NSString *album,NSInteger ms){
    if(!YMCLRCLIBCleanTitle(title)||!LyricsMetadataNorm(artist)||ms<1000||ms>86400000)return nil;
    if([title hasSuffix:@" ✓"])title=[title substringToIndex:title.length-2];
    NSURLComponents *c=[NSURLComponents componentsWithString:@"https://lrclib.net/api/v2/search"];
    NSMutableString *q=[NSMutableString stringWithFormat:@"track_name=%@&artist_name=%@",LyricsEscapeParameter(title),LyricsEscapeParameter(artist)];
    if(LyricsMetadataNorm(album))[q appendFormat:@"&album_name=%@",LyricsEscapeParameter(album)];
    c.percentEncodedQuery=q;return c.URL;
}
static inline NSURL *YMCLRCLIBRecordURL(NSString *identifier){
    if(!ValidLyricsID(identifier)||identifier.length>16)return nil;
    return [NSURL URLWithString:[@"https://lrclib.net/api/get/" stringByAppendingString:identifier]];
}
static inline NSString *YMCLyricsPresetForValues(id saved,id previous){
    if([saved isKindOfClass:NSString.class]&&[@[@"auto",@"off",@"custom"] containsObject:saved])return saved;
    // The old empty/absent value cannot distinguish a refusal from no setup.
    return ([previous isKindOfClass:NSString.class]&&[previous length]>0)?@"custom":@"unset";
}
