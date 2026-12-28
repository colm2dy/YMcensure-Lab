// Simulator-only fixture. Includes the actual settings implementation so private
// views can be exercised without adding a production API or installing hooks.
#import <TargetConditionals.h>
#if !TARGET_OS_SIMULATOR
#error Panel preview must never be built into a device IPA
#endif
#import "../ios-tweak/YMCUI.m"

// No live service, authentication, audio, history or database implementation is
// linked. Unexpected calls into an action/backend stub fail the test.
static void Forbidden(NSString *name) {
    NSLog(@"Unexpected backend operation: %@", name);
    abort();
}
#define FORBID() Forbidden([NSString stringWithUTF8String:__func__])
NSString *const YMCExtrasChanged = @"YMCPanelFixtureExtrasChanged";
void YMCLogExt(NSString *text) { NSLog(@"[panel fixture] %@",text); }
NSInteger YMCProvisionDaysLeft(void) { return 12; }
static NSString *FixtureHostVersion=@"DEMO";
static BOOL FixtureHostVerified;
NSString *YMCAppVersion(void) { return FixtureHostVersion; }
BOOL YMCAppVersionVerified(void) { return FixtureHostVerified; }
static BOOL MockAnalyticsEnabled=YES;
static NSInteger MockBlockedCount;
BOOL YMCBlockAnalytics(void) { return MockAnalyticsEnabled; }
NSInteger YMCBlockedCount(void) { return MockBlockedCount; }
NSInteger YMCImportedLyricsCount(void) { return 0; }
NSString *YMCNowPlayingShareText(void) { FORBID(); return nil; }
static BOOL FixtureLyricsSearchEnabled;
static NSUInteger FixtureLyricsSourceReads,FixtureLyricsHistoryIntents;
void YMCShowHistory(UIViewController *p) {
    if(FixtureLyricsSearchEnabled){FixtureLyricsHistoryIntents++;return;}
    FORBID();
}
void YMCSetBlockAnalytics(BOOL on) { FORBID(); }
void YMCExportLikes(BOOL json,UIViewController *p,void(^done)(NSString *)) { FORBID(); }
NSDictionary *YMCDiagnostics(void) { FORBID(); return nil; }
NSString *YMCAnyReplacementURL(void) { FORBID(); return nil; }
NSInteger YMCHeadStatus(NSString *url) { FORBID(); return 0; }
NSString *YMCCensorReportText(void) { FORBID(); return nil; }
static BOOL FixtureOwnSubsEnabled;
static NSMutableDictionary *FixtureOwnSubs;
static NSUInteger FixtureOwnSubsReads,FixtureOwnSubsWrites,FixtureOwnSubsClears;
// Reserved .invalid names are inert text; no service, storage or audio.
static NSString *const FixtureOwnSubA=@"https://example.invalid/test-a";
static NSString *const FixtureOwnSubB=@"https://example.invalid/test-b";
static NSString *const FixtureOwnSubC=@"https://example.invalid/test-c";
NSString *YMCSeenIdForNowPlaying(void) {
    if(FixtureOwnSubsEnabled)return @"42:7";
    if(FixtureLyricsSearchEnabled)return @"42";
    FORBID();return nil;
}
NSString *YMCReplacementURL(NSString *tid) { FORBID(); return nil; }
NSString *YMCLyricsSource(void) {
    if(FixtureLyricsSearchEnabled){FixtureLyricsSourceReads++;return nil;}
    FORBID();return nil;
}
BOOL YMCSetLyricsSource(NSString *s) { FORBID(); return NO; }
NSDictionary *YMCUserLyrics(NSString *tid) { FORBID(); return nil; }
NSDictionary *YMCSourceLyrics(NSString *tid) { FORBID(); return nil; }
static BOOL FixtureManualLyricsEnabled;
static NSUInteger FixtureManualLyricsWrites;
static NSString *FixtureManualLyricsID,*FixtureManualLyricsPayload;
BOOL YMCSetUserLyrics(NSString *tid,NSString *t) {
    if(!FixtureManualLyricsEnabled){FORBID();return NO;}
    // No backend or clipboard. Only the exact synthetic save/delete calls
    // expected in the explicitly enabled fixture may pass this stub.
    NSCAssert([tid isEqual:@"42"]&&(!t||[t isEqual:@"DEMO_KEEP"]),@"Unexpected synthetic manual-text write");
    FixtureManualLyricsWrites++;
    FixtureManualLyricsID=[tid copy];FixtureManualLyricsPayload=[t copy];
    return YES;
}
NSInteger YMCImportLyricsDatabaseData(NSData *data) { FORBID(); return -1; }
NSString *YMCListURL(void) { FORBID(); return nil; }
void YMCSetListURL(NSString *s) { FORBID(); }
NSString *YMCExtraListURL(void) { FORBID(); return nil; }
void YMCSetExtraListURL(NSString *s) { FORBID(); }
NSString *YMCUserSubURL(NSString *tid) {
    if(!FixtureOwnSubsEnabled){FORBID();return nil;}
    NSCAssert([tid isEqual:@"42"],@"Own-reference lookup did not use the canonical fixture ID");
    FixtureOwnSubsReads++;
    return FixtureOwnSubs[tid];
}
BOOL YMCUserSubSet(NSString *tid,NSString *url) {
    if(!FixtureOwnSubsEnabled){FORBID();return NO;}
    NSCAssert([tid isEqual:@"42"]&&([url isEqual:FixtureOwnSubA]||[url isEqual:FixtureOwnSubB]),
              @"Unexpected synthetic own-reference write");
    FixtureOwnSubsWrites++;
    FixtureOwnSubs[tid]=[url copy];
    return YES;
}
void YMCUserSubsClear(void) {
    if(!FixtureOwnSubsEnabled){FORBID();return;}
    FixtureOwnSubsClears++;
    [FixtureOwnSubs removeAllObjects];
}
NSInteger YMCUserSubsCount(void) {
    if(!FixtureOwnSubsEnabled){FORBID();return 0;}
    return (NSInteger)FixtureOwnSubs.count;
}

