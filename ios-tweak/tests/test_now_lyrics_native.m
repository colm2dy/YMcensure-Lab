#import <Foundation/Foundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import "../YMCNowPlayingLyrics.h"
#include <assert.h>
#include <stdio.h>

void YMCNowLyricsInstallFixture(id center);
@interface FixtureCenter : NSObject
@property(nonatomic,copy) NSDictionary *nowPlayingInfo;
@property(nonatomic) NSUInteger writes;
@end
@implementation FixtureCenter
- (void)setNowPlayingInfo:(NSDictionary *)value { _nowPlayingInfo=[value copy]; _writes++; }
@end
NSString *YMCSeenIdForMetadata(NSString *t,NSString *a,NSInteger d){
    if(d==30000 && [a isEqual:@"Тестовый автор"] && [t isEqual:@"Тест A"])return @"1";
    if(d==30000 && [a isEqual:@"Тестовый автор"] && [t isEqual:@"Тест B"])return @"2";
    return nil;
}
NSDictionary *YMCUserLyrics(NSString *tid){
    if([tid isEqual:@"1"])return @{@"synced":@"[00:02] Синтетическая строка A\n[00:04] Синтетическая строка B\n[00:06]"};
    return nil;
}
NSDictionary *YMCSourceLyricsCached(NSString *tid){(void)tid;return nil;}
NSDictionary *YMCSourceLyrics(NSString *tid){(void)tid;assert(0);return nil;}
NSString *YMCLyricsSource(void){return @"";}
static BOOL BuiltIn=NO;
BOOL YMCLRCLIBEnabled(void){return BuiltIn;}
NSDictionary *YMCLRCLIBLookup(NSString *t,NSString *a,NSString *album,NSInteger d){
    (void)album;assert(BuiltIn);
    if([t isEqual:@"Тест C"]&&[a isEqual:@"Тестовый автор"]&&d==30000)
        return @{@"synced":@"[00:04] Синтетическая строка из автоисточника"};
    return nil;
}

static NSDictionary *Track(NSString *title,double t,double rate){
    return @{MPMediaItemPropertyTitle:title,MPMediaItemPropertyArtist:@"Тестовый автор",
        MPMediaItemPropertyPlaybackDuration:@30,MPNowPlayingInfoPropertyElapsedPlaybackTime:@(t),
        MPNowPlayingInfoPropertyPlaybackRate:@(rate),MPNowPlayingInfoPropertyExternalContentIdentifier:title,
        MPNowPlayingInfoPropertyPlaybackQueueIndex:@3};
}
static void WaitFor(FixtureCenter *c,NSString *artist){
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:3];
    do{
        if([c.nowPlayingInfo[MPMediaItemPropertyArtist] isEqual:artist])return;
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]];
    }while(deadline.timeIntervalSinceNow>0);
    assert([c.nowPlayingInfo[MPMediaItemPropertyArtist] isEqual:artist]);
}
int main(void){@autoreleasepool{
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"ymc_lockscreen_lyrics"];
    FixtureCenter *c=[FixtureCenter new];YMCNowLyricsInstallFixture(c);
    assert(YMCNowLyricsAvailable()&&!YMCNowLyricsEnabled());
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
    YMCSetNowLyricsEnabled(NO);BuiltIn=NO;WaitFor(c,@"Тестовый автор");
    assert(!YMCNowLyricsEnabled());
    c.nowPlayingInfo=Track(@"Тест A",2.5,0);WaitFor(c,@"Тестовый автор");
    puts("PASS native Objective-C fixture: opt-in, seek, blank interval, track transition, passive LRC mapping, metadata-only fallback without host ID, playback clock, disabled restore, queue preservation");
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"ymc_lockscreen_lyrics"];
    return 0;
}}
