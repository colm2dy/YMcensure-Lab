#import <Foundation/Foundation.h>
#import "../YMCLRCLIBFormat.h"
#import "../YMCLRCLIBProvider.h"
#include <assert.h>
#include <stdio.h>
static BOOL Enabled=NO;
BOOL YMCLRCLIBEnabled(void){return Enabled;}
static NSDictionary *Row(NSNumber *identifier,NSString *name,NSString *artist,NSString *album,NSNumber *duration,BOOL sync){
    return @{@"id":identifier,@"trackName":name,@"artistName":artist,@"albumName":album,@"duration":duration,
        @"instrumental":@NO,@"hasSyncedLyrics":@(sync)};
}
static NSData *JSON(id obj){return [NSJSONSerialization dataWithJSONObject:obj options:0 error:NULL];}
int main(void){@autoreleasepool{
    assert([YMCLyricsPresetForValues(nil,nil) isEqual:@"unset"]);
    assert([YMCLyricsPresetForValues(nil,@"") isEqual:@"unset"]);
    assert([YMCLyricsPresetForValues(nil,@"https://example.invalid/{id}") isEqual:@"custom"]);
    assert([YMCLyricsPresetForValues(@"off",@"https://example.invalid/{id}") isEqual:@"off"]);
    assert([YMCLyricsPresetForValues(@"auto",@"https://example.invalid/{id}") isEqual:@"auto"]);
    NSDictionary *exact=Row(@731,@"Тест X +", @"Автор & Гость",@"Альбом",@181.2,YES);
    NSDictionary *wrong=Row(@900,@"Тест X + (live)", @"Автор & Гость",@"Альбом",@180,YES);
    NSDictionary *wrongTime=Row(@902,@"Тест X +",@"Автор & Гость",@"Альбом",@182.01,YES);
    NSDictionary *wrongAlbum=Row(@903,@"Тест X +",@"Автор & Гость",@"Другой",@180,YES);
    NSDictionary *duplicate=Row(@904,@"Тест X +",@"Автор & Гость",@"Альбом",@180,YES);
    assert([YMCLRCLIBUniqueRecord(@[exact,wrong,wrongTime,wrongAlbum],@"тест x + ✓",@"Автор & Гость",@"Альбом",180000) isEqual:@"731"]);
    assert(!YMCLRCLIBUniqueRecord(@[exact,duplicate],@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    assert(!YMCLRCLIBUniqueRecord(@[wrongTime],@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    assert(!YMCLRCLIBUniqueRecord(@[exact,wrongAlbum],@"Тест X +",@"Автор & Гость",nil,180000));
    assert(!YMCLRCLIBUniqueRecord(@[Row(@1,@"Тест X +",@"Автор & Гость",@"Альбом",@180,NO)],@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    assert(!YMCLRCLIBID(@YES)&&!YMCLRCLIBID(@1.5)&&!YMCLRCLIBID(@"731"));
    NSMutableDictionary *detail=[exact mutableCopy];detail[@"syncedLyrics"]=@"[00:02.30] Синтетическая строка";
    detail[@"plainLyrics"]=@"Синтетика";
    assert(YMCLRCLIBEntry(detail,@"731",@"Тест X +",@"Автор & Гость",@"Альбом",180000)[@"synced"]);
    assert(!YMCLRCLIBEntry(detail,@"732",@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    assert(!LyricsString(@"Message 431</h1><pre>reason: Request Header Fields Too Large</pre>"));
    assert(!LyricsEntry(@{@"plain":@"<html>Gateway error</html>"}));
    detail[@"syncedLyrics"]=@"[00:02.30] Message 431</h1><pre>reason: Request Header Fields Too Large</pre>";
    assert(!YMCLRCLIBEntry(detail,@"731",@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    detail[@"syncedLyrics"]=@"Без времени";assert(!YMCLRCLIBEntry(detail,@"731",@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    detail[@"syncedLyrics"]=@"[00:02.30] Синтетическая строка";
    NSURL *url=YMCLRCLIBSearchURL(@"Тест X + ✓",@"Автор & Гость",@"Альбом",180000);
    assert([url.host isEqual:@"lrclib.net"]&&[url.path isEqual:@"/api/v2/search"]&&[url.absoluteString containsString:@"%2B"]&&[url.absoluteString containsString:@"%26"]);
    assert(!YMCLRCLIBSearchURL(@"",@"A",nil,180000));
    __block NSUInteger calls=0;
    __block BOOL transientFailure=NO;
    YMCLRCLIBTestUseTransport(^NSData *(NSURL *u){
        calls++;
        if(transientFailure){transientFailure=NO;return nil;}
        if([u.path isEqual:@"/api/v2/search"])return JSON(@[exact,wrong,wrongTime,wrongAlbum]);
        assert([u.path isEqual:@"/api/get/731"]);return JSON(detail);
    });
    dispatch_semaphore_t done=dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        assert(!YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==0);
        Enabled=YES;assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==2);
        assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==2);
        assert(YMCLRCLIBCached(@"Тест X +",@"Автор & Гость",@"Альбом",180000));
        // A metadata-only miss must not fetch a lyric record, and is cached.
        assert(!YMCLRCLIBLookup(@"Другая запись",@"Автор & Гость",nil,180000)&&calls==3);
        assert(!YMCLRCLIBLookup(@"Другая запись",@"Автор & Гость",nil,180000)&&calls==3);
        // A failed HTTP/transport lookup must not permanently poison a track.
        YMCLRCLIBClear();transientFailure=YES;
        assert(!YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==4);
        assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==6);
        // Cancellation after a metadata request skips the obsolete detail.
        YMCLRCLIBClear();NSUInteger before=calls;
        assert(!YMCLRCLIBLookupIfCurrent(@"Тест X +",@"Автор & Гость",@"Альбом",180000,^BOOL{return calls==before;}));
        assert(calls==before+1);
        assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==before+3);
        Enabled=NO;YMCLRCLIBClear();assert(!YMCLRCLIBCached(@"Тест X +",@"Автор & Гость",@"Альбом",180000)&&calls==before+3);
        dispatch_semaphore_signal(done);
    });
    assert(dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,5*NSEC_PER_SEC))==0);
    Enabled=YES;YMCLRCLIBClear();
    dispatch_semaphore_t firstEntered=dispatch_semaphore_create(0),releaseSearch=dispatch_semaphore_create(0);
    dispatch_group_t both=dispatch_group_create();
    __block NSUInteger duplicateCalls=0;
    YMCLRCLIBTestUseTransport(^NSData *(NSURL *u){
        duplicateCalls++;
        if([u.path isEqual:@"/api/v2/search"]){
            dispatch_semaphore_signal(firstEntered);
            assert(dispatch_semaphore_wait(releaseSearch,dispatch_time(DISPATCH_TIME_NOW,6*NSEC_PER_SEC))==0);
            return JSON(@[exact]);
        }
        assert([u.path isEqual:@"/api/get/731"]);return JSON(detail);
    });
    dispatch_group_async(both,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    });
    assert(dispatch_semaphore_wait(firstEntered,dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC))==0);
    dispatch_group_async(both,dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        assert(YMCLRCLIBLookup(@"Тест X +",@"Автор & Гость",@"Альбом",180000));
    });
    [NSThread sleepForTimeInterval:2.4];
    dispatch_semaphore_signal(releaseSearch);
    assert(dispatch_group_wait(both,dispatch_time(DISPATCH_TIME_NOW,4*NSEC_PER_SEC))==0&&duplicateCalls==2);
    Enabled=NO;YMCLRCLIBClear();
    puts("PASS LRCLIB native mocked fixture: consent, legacy migration, exact metadata/seconds/album, ambiguous rejection, encoded query, one selected ID, cache, off, transient network recovery, obsolete lookup cancellation, simultaneous identical requests share successful result");
    return 0;
}}
