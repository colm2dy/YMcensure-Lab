#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import "../YMCNowPlayingLyrics.h"
#include <assert.h>
#include <stdio.h>
#include <stdatomic.h>

void YMCNowLyricsInstallFixture(id center);
@interface FixtureCenter : NSObject
@property(nonatomic,copy) NSDictionary *nowPlayingInfo;
@property(nonatomic) NSUInteger writes;
- (void)publishPassively:(NSDictionary *)value;
@end
@implementation FixtureCenter
- (void)setNowPlayingInfo:(NSDictionary *)value { _nowPlayingInfo=[value copy]; _writes++; }
- (void)publishPassively:(NSDictionary *)value { _nowPlayingInfo=[value copy]; }
@end
NSString *YMCSeenIdForMetadata(NSString *t,NSString *a,NSInteger d){
    if(d==30000 && [a isEqual:@"Тестовый автор"] && [t isEqual:@"Тест A"])return @"1";
    if(d==30000 && [a isEqual:@"Тестовый автор"] && [t isEqual:@"Тест B"])return @"2";
    if(d==30000 && [a isEqual:@"Тестовый автор"] && [t isEqual:@"Тест F"])return @"3";
    return nil;
}
NSDictionary *YMCUserLyrics(NSString *tid){
    if([tid isEqual:@"1"])return @{@"synced":@"[00:02] Синтетическая строка A\n[00:04] Синтетическая строка B\n[00:06]"};
    return nil;
}
NSDictionary *YMCSourceLyricsCached(NSString *tid){(void)tid;return nil;}
NSDictionary *YMCSourceLyrics(NSString *tid){(void)tid;assert(0);return nil;}
NSDictionary *YMCSourceLyricsIfCurrent(NSString *tid,BOOL (^current)(void)){(void)tid;(void)current;assert(0);return nil;}
NSDictionary *YMCSeenInfo(NSString *tid){
    return [tid isEqual:@"3"]?@{@"t":@"Тест F",@"a":@"Тестовый автор",@"d":@32000}:nil;
}
NSString *YMCLyricsSource(void){return @"";}
static BOOL BuiltIn=NO;
static _Atomic unsigned DelayedAttempts, EarlyAttempts, CurrentAttempts;
BOOL YMCLRCLIBEnabled(void){return BuiltIn;}
NSDictionary *YMCLRCLIBLookup(NSString *t,NSString *a,NSString *album,NSInteger d){
    (void)album;assert(BuiltIn);
    if([t isEqual:@"Тест F"]){
        // The clock says 30 s. A 29.5 s source matches it, not the 32 s catalogue row.
        assert(d==30000);
        if(atomic_fetch_add(&CurrentAttempts,1)==0){
            // Simulate a host prefetch for another item during the source call.
            NSURL *other=[NSURL URLWithString:@"https://api.music.yandex.net/tracks/777/lyrics?format=LRC"];
            NSData *json=[NSJSONSerialization dataWithJSONObject:@{@"result":@{@"downloadUrl":
                @"data:text/plain;charset=utf-8,%5B00%3A02%5D%20Other"}} options:0 error:NULL];
            YMCNowLyricsObserveAPI(other,200,json);
        }
        return @{@"synced":@"[00:04] Время плеера"};
    }
    if([t isEqual:@"Тест E"]&&[a isEqual:@"Тестовый автор"]&&d==30000){atomic_fetch_add(&EarlyAttempts,1);return @{@"synced":@"[00:04] Ранний поиск"};}
    if([t isEqual:@"Тест D"]&&[a isEqual:@"Тестовый автор"]&&d==30000){
        if(atomic_fetch_add(&DelayedAttempts,1)==0)return nil;
        return @{@"synced":@"[00:04] Синтетическая строка повторной попытки"};
    }
    if([t isEqual:@"Тест C"]&&[a isEqual:@"Тестовый автор"]&&d==30000)
        return @{@"synced":@"[00:04] Синтетическая строка из автоисточника"};
    return nil;
}

NSDictionary *YMCLRCLIBLookupIfCurrent(NSString *t,NSString *a,NSString *album,NSInteger d,BOOL (^check)(void)){return !check||check()?YMCLRCLIBLookup(t,a,album,d):nil;}

static NSDictionary *Track(NSString *title,double t,double rate){
    return @{MPMediaItemPropertyTitle:title,MPMediaItemPropertyArtist:@"Тестовый автор",
        MPMediaItemPropertyPlaybackDuration:@30,MPNowPlayingInfoPropertyElapsedPlaybackTime:@(t),
        MPNowPlayingInfoPropertyPlaybackRate:@(rate),MPNowPlayingInfoPropertyExternalContentIdentifier:title,
        MPNowPlayingInfoPropertyPlaybackQueueIndex:@3};
}
static void WaitForWithin(FixtureCenter *c,NSString *artist,double seconds){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:seconds];
    do{
        if([c.nowPlayingInfo[MPMediaItemPropertyArtist] isEqual:artist])return;
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
    }while(deadline.timeIntervalSinceNow>0);
    assert([c.nowPlayingInfo[MPMediaItemPropertyArtist] isEqual:artist]);
}
static void WaitFor(FixtureCenter *c,NSString *artist){WaitForWithin(c,artist,4);}
static void Spin(double seconds){[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];}
int main(void){@autoreleasepool{
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"ymc_lockscreen_lyrics"];
    FixtureCenter *c=[FixtureCenter new];YMCNowLyricsInstallFixture(c);
    assert(YMCNowLyricsAvailable()&&YMCNowLyricsEnabled());
    // Relaunch with a saved opt-in and no setter call: observer walks from
    // empty Now Playing to a live, passively published track.
    Spin(.1);[c publishPassively:Track(@"Тест A",2.5,1)];
    WaitForWithin(c,@"Синтетическая строка A",4);
    YMCSetNowLyricsEnabled(NO);WaitFor(c,@"Тестовый автор");
    assert(!YMCNowLyricsEnabled());
    c.nowPlayingInfo=Track(@"Тест A",2.5,0);
    WaitFor(c,@"Тестовый автор");YMCSetNowLyricsEnabled(YES);
    // Enable during an already playing track: the pre-enable host snapshot
    // should be used, rather than requiring users to skip once manually.
    WaitFor(c,@"Синтетическая строка A");
    assert([YMCNowLyricsOriginalInfo()[MPMediaItemPropertyArtist] isEqual:@"Тестовый автор"]);
    assert([c.nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackQueueIndex] isEqual:@3]);
    // The host may copy our published metadata when reporting a seek.
    NSMutableDictionary *copied=[c.nowPlayingInfo mutableCopy];copied[MPNowPlayingInfoPropertyElapsedPlaybackTime]=@4.5;
    c.nowPlayingInfo=copied;WaitFor(c,@"Синтетическая строка B");
    // Host UI/artwork updates can omit all timing and duration, while copying
    // our previously published artist. Keep the known same-track clock only.
    NSMutableDictionary *partial=[c.nowPlayingInfo mutableCopy];
    [partial removeObjectForKey:MPMediaItemPropertyPlaybackDuration];
    [partial removeObjectForKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];
    [partial removeObjectForKey:MPNowPlayingInfoPropertyPlaybackRate];
    c.nowPlayingInfo=partial;WaitFor(c,@"Синтетическая строка B");
    assert([YMCNowLyricsOriginalInfo()[MPMediaItemPropertyArtist] isEqual:@"Тестовый автор"]);
    NSMutableDictionary *invalid=[c.nowPlayingInfo mutableCopy];
    invalid[MPNowPlayingInfoPropertyPlaybackRate]=@(-1);
    [c publishPassively:invalid];WaitFor(c,@"Тестовый автор");
    assert([c.nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] isEqual:@(-1)]&&YMCNowLyricsPlayerLine()==nil);
    c.nowPlayingInfo=Track(@"Тест A",4.5,0);WaitFor(c,@"Синтетическая строка B");
    // Real new item without timing must not borrow the previous track clock.
    NSMutableDictionary *newPartial=[Track(@"Тест B",0,0) mutableCopy];
    [newPartial removeObjectForKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];
    [newPartial removeObjectForKey:MPNowPlayingInfoPropertyPlaybackRate];
    assert([YMCNowLyricsPlayerLine() isEqual:@"Синтетическая строка B"]);
    [c publishPassively:newPartial];
    assert(YMCNowLyricsPlayerLine()==nil); // even before the next tick
    Spin(2.2);
    assert([c.nowPlayingInfo[MPMediaItemPropertyArtist] isEqual:@"Тестовый автор"]);
    assert(YMCNowLyricsPlayerLine()==nil);
    c.nowPlayingInfo=Track(@"Тест A",2.5,0);WaitFor(c,@"Синтетическая строка A");
    c.nowPlayingInfo=newPartial;Spin(.4);WaitFor(c,@"Тестовый автор");
    c.nowPlayingInfo=Track(@"Тест A",6.5,0);WaitFor(c,@"Тестовый автор");
    c.nowPlayingInfo=Track(@"Тест A",2.5,0);WaitFor(c,@"Синтетическая строка A");
    c.nowPlayingInfo=Track(@"Тест B",4.5,0);WaitFor(c,@"Тестовый автор");
    // Exact host-origin mapping: no arbitrary URL or redirected text.
    NSURL *api=[NSURL URLWithString:@"https://api.music.yandex.net/tracks/2/lyrics?format=LRC"];
    NSURL *dl=[NSURL URLWithString:@"https://lyrics.music.yandex.net/demo.lrc?test=1"];
    NSData *response=[NSJSONSerialization dataWithJSONObject:@{@"result":@{@"downloadUrl":dl.absoluteString}} options:0 error:nil];
    assert(!YMCNowLyricsKnownDownload(dl));YMCNowLyricsObserveAPI(api,200,response);assert(YMCNowLyricsKnownDownload(dl));
    NSData *native=[@"[00:04] Синтетическая штатная строка" dataUsingEncoding:NSUTF8StringEncoding];
    YMCNowLyricsObserveDownload(dl,[NSURL URLWithString:@"https://example.invalid/elsewhere"],200,native);
    WaitFor(c,@"Тестовый автор");
    YMCNowLyricsObserveDownload(dl,dl,200,native);WaitFor(c,@"Синтетическая штатная строка");
    assert(!YMCNowLyricsKnownDownload(dl));
    c.nowPlayingInfo=Track(@"Тест A",4.5,0);WaitFor(c,@"Синтетическая строка B");
    c.nowPlayingInfo=Track(@"Тест A",3.7,1);WaitFor(c,@"Синтетическая строка B");
    BuiltIn=YES;c.nowPlayingInfo=Track(@"Тест C",4.5,0);
    // No Yandex ID exists for C, metadata-only provider must still work.
    WaitFor(c,@"Синтетическая строка из автоисточника");
    // A new item's metadata arrives before its playback time: resolve lyrics
    // without waiting, but don't modify the artist until timing is published.
    atomic_store(&EarlyAttempts,0);NSMutableDictionary *early=[Track(@"Тест E",0,0) mutableCopy];
    [early removeObjectForKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];
    [early removeObjectForKey:MPNowPlayingInfoPropertyPlaybackRate];
    c.nowPlayingInfo=early;Spin(.7);assert(atomic_load(&EarlyAttempts)>0);WaitFor(c,@"Тестовый автор");
    // Rate and elapsed arrive separately. Only the stable ID is repeated.
    c.nowPlayingInfo=@{MPNowPlayingInfoPropertyExternalContentIdentifier:@"Тест E",
                        MPNowPlayingInfoPropertyPlaybackRate:@0};
    Spin(.15);assert(YMCNowLyricsPlayerLine()==nil);
    assert([YMCNowLyricsOriginalInfo()[MPMediaItemPropertyTitle] isEqual:@"Тест E"]);
    NSMutableDictionary *elapsedOnly=[early mutableCopy];
    elapsedOnly[MPNowPlayingInfoPropertyElapsedPlaybackTime]=@4.5;
    c.nowPlayingInfo=elapsedOnly;WaitFor(c,@"Ранний поиск");
    assert([YMCNowLyricsPlayerLine() isEqual:@"Ранний поиск"]);
    assert(atomic_load(&EarlyAttempts)==1);
    c.nowPlayingInfo=Track(@"Тест F",4.5,0);WaitFor(c,@"Время плеера");
    Spin(.25);assert(atomic_load(&CurrentAttempts)==1);
    assert([YMCNowLyricsPlayerLine() isEqual:@"Время плеера"]);
    // A transient miss on the new track is not terminal. Switching back to a
    // previous track must also reload it independently of the miss.
    atomic_store(&DelayedAttempts,0);c.nowPlayingInfo=Track(@"Тест D",4.5,0);
    WaitForWithin(c,@"Синтетическая строка повторной попытки",8);
    assert(atomic_load(&DelayedAttempts)>=2);
    c.nowPlayingInfo=Track(@"Тест C",4.5,0);WaitFor(c,@"Синтетическая строка из автоисточника");
    // Automatic sessions may clear the dictionary then publish the next track
    // without calling the setter or changing the elapsed snapshot again.
    [c publishPassively:nil];Spin(2.4);
    [c publishPassively:Track(@"Тест A",2.5,1)];
    WaitForWithin(c,@"Синтетическая строка A",4);
    [c publishPassively:nil];Spin(0.7);
    [c publishPassively:Track(@"Тест C",4.5,1)];WaitForWithin(c,@"Синтетическая строка из автоисточника",5);
    YMCSetNowLyricsEnabled(NO);BuiltIn=NO;WaitFor(c,@"Тестовый автор");
    assert(!YMCNowLyricsEnabled()&&YMCNowLyricsPlayerLine()==nil);
    c.nowPlayingInfo=Track(@"Тест A",2.5,0);WaitFor(c,@"Тестовый автор");
    puts("PASS native Objective-C fixture: opt-in, seek, blank interval, track transition, passive LRC mapping, metadata-only fallback without host ID, playback clock, disabled restore, queue preservation, retry after transient miss, passive clear then positive playback, return to cached track, persisted relaunch, partial same-track clock and different-track isolation, lookup before timing, split clock, passive switch without clock, active duration over catalogue, unrelated prefetch isolation");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"ymc_lockscreen_lyrics"];
    return 0;
}}
