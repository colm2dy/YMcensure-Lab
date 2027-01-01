#import "YMCNowPlayingLyrics.h"
#import "YMCNowLyricsCore.h"
#import "YMCLyricsGuard.h"
#import "YMCNowLyricsInputs.h"
#import "YMCLRCLIBProvider.h"
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static NSString *const Pref = @"ymc_lockscreen_lyrics";
typedef void (*SetInfoIMP)(MPNowPlayingInfoCenter *, SEL, NSDictionary *);
static SetInfoIMP OriginalSet;
static MPNowPlayingInfoCenter *Center;
static NSObject *Gate;
static NSDictionary *Raw, *Published, *Observed, *LastDisplay;
static NSTimeInterval Anchor;
static uint64_t Generation;
static BOOL Active, SawEmpty;
static NSUInteger SplitClocks, MissingClocks, StaleLoads, ReadyLoads, FailedLoads;
static NSUInteger HostUpdates, PassiveUpdates, ClockReady, Matches, LocalMatches, NativeMatches, SourceMatches, Writes, NativeCaptures, BuiltInAttempts, PartialUpdates, EmptyTransitions, OtherCenters;
static void Count(NSUInteger *n){if(*n<NSUIntegerMax)(*n)++;}
NSString *YMCNowLyricsDiagnostics(void){
    @synchronized(Gate){
        return [NSString stringWithFormat:@"Текст на экране блокировки · %@ · публикаций хоста %lu · пассивных обновлений %lu · валидных часов %lu · совпадений %lu · локальных %lu · штатных %lu · источника %lu · записей %lu · штатных LRC %lu · LRCLIB попыток %lu · частичных %lu · переходов через пустое %lu · других центров %lu · часы по частям %lu · без часов %lu · LRC готов %lu · без LRC %lu · отменено %lu",
            Active?@"вкл.":@"выкл.",(unsigned long)HostUpdates,(unsigned long)PassiveUpdates,(unsigned long)ClockReady,(unsigned long)Matches,
            (unsigned long)LocalMatches,(unsigned long)NativeMatches,(unsigned long)SourceMatches,(unsigned long)Writes,(unsigned long)NativeCaptures,(unsigned long)BuiltInAttempts,(unsigned long)PartialUpdates,(unsigned long)EmptyTransitions,(unsigned long)OtherCenters,
            (unsigned long)SplitClocks,(unsigned long)MissingClocks,(unsigned long)ReadyLoads,(unsigned long)FailedLoads,(unsigned long)StaleLoads];
    }
}
static NSMutableDictionary<NSString *,NSDictionary *> *NativeURLs;
static NSCache<NSString *,NSString *> *NativeTexts;
// Main-queue only, invalidated on media change or switch off.
static uint64_t LoadGeneration;
static BOOL Loading, Loaded, TickQueued;
static uint64_t TickToken;static NSTimeInterval TickDue;
static dispatch_queue_t SourceQueue;
static NSTimeInterval RetryAt;
static unsigned Misses;
// Guarded by Gate, including during an in-flight lookup. An unrelated
// preloaded LRC cannot cancel the current source request.
static NSString *LookupTrackID;
static uint64_t LookupGeneration;
static NSData *LRC;
static NSData *CueBytes;

static BOOL SameValue(id a,id b) { return a==b || [a isEqual:b]; }
static NSString *String(id x) { return [x isKindOfClass:NSString.class] ? x : nil; }
static BOOL Number(id x,double *v) {
    if(![x isKindOfClass:NSNumber.class])return NO;
    *v=[x doubleValue];return isfinite(*v);
}
static BOOL SameItem(NSDictionary *a,NSDictionary *b) {
    if(!String(a[MPMediaItemPropertyTitle]).length||!String(b[MPMediaItemPropertyTitle]).length)return NO;
    for(NSString *k in @[MPMediaItemPropertyTitle,MPMediaItemPropertyAlbumTitle,
                          MPMediaItemPropertyPlaybackDuration,MPNowPlayingInfoPropertyExternalContentIdentifier,MPNowPlayingInfoPropertyPlaybackQueueIndex])
        if(!SameValue(a[k],b[k]))return NO;
    return YES;
}
static BOOL SameTrack(NSDictionary *a,NSDictionary *b) {
    return SameItem(a,b)&&SameValue(a[MPMediaItemPropertyArtist],b[MPMediaItemPropertyArtist]);
}
static BOOL SameClock(NSDictionary *a,NSDictionary *b){
    return SameValue(a[MPNowPlayingInfoPropertyElapsedPlaybackTime],b[MPNowPlayingInfoPropertyElapsedPlaybackTime])&&
           SameValue(a[MPNowPlayingInfoPropertyPlaybackRate],b[MPNowPlayingInfoPropertyPlaybackRate]);
}
static BOOL SameObservation(NSDictionary *a,NSDictionary *b){
    if(!a.count||!b.count)return !a.count&&!b.count;
    if(!SameClock(a,b))return NO;
    for(NSString *key in @[MPMediaItemPropertyTitle,MPMediaItemPropertyArtist,MPMediaItemPropertyAlbumTitle,
                           MPMediaItemPropertyPlaybackDuration,MPNowPlayingInfoPropertyExternalContentIdentifier,
                           MPNowPlayingInfoPropertyPlaybackQueueIndex])
        if(!SameValue(a[key],b[key]))return NO;
    return YES;
}
static BOOL Position(NSDictionary *info,NSTimeInterval anchor,double *p,double *rate) {
    double elapsed,duration,r;
    if(!Number(info[MPNowPlayingInfoPropertyElapsedPlaybackTime],&elapsed)||
       !Number(info[MPNowPlayingInfoPropertyPlaybackRate],&r)||
       !Number(info[MPMediaItemPropertyPlaybackDuration],&duration))return NO;
    if(!YMCNLPosition(elapsed,r,duration,anchor,CACurrentMediaTime(),p))return NO;
    if(rate)*rate=r;
    return YES;
}
// A partial update may omit the playback clock (e.g. artwork only). Carry
// clock/identity forward only with positive same-item evidence, never across
// a conflicting title, duration, album, artist or external identifier.
static BOOL SameIdentity(NSDictionary *previous,NSDictionary *next,BOOL ignoreArtist){
    if(!previous.count||!next.count)return NO;
    NSString *pt=String(previous[MPMediaItemPropertyTitle]),*nt=String(next[MPMediaItemPropertyTitle]);
    if(pt.length&&nt.length&&![pt isEqual:nt])return NO;
    NSString *pi=String(previous[MPNowPlayingInfoPropertyExternalContentIdentifier]);
    NSString *ni=String(next[MPNowPlayingInfoPropertyExternalContentIdentifier]);
    NSString *pa=String(previous[MPMediaItemPropertyArtist]),*na=String(next[MPMediaItemPropertyArtist]);
    if(previous[MPNowPlayingInfoPropertyExternalContentIdentifier]&&next[MPNowPlayingInfoPropertyExternalContentIdentifier]&&
       !SameValue(previous[MPNowPlayingInfoPropertyExternalContentIdentifier],next[MPNowPlayingInfoPropertyExternalContentIdentifier]))return NO;
    if(!ignoreArtist&&pa.length&&na.length&&![pa isEqual:na])return NO;
    for(NSString *key in @[MPMediaItemPropertyAlbumTitle,MPNowPlayingInfoPropertyPlaybackQueueIndex]){
        if(previous[key]&&next[key]&&!SameValue(previous[key],next[key]))return NO;
    }
    BOOL sameIdentifier=pi.length&&[pi isEqual:ni];
    id a=previous[MPMediaItemPropertyPlaybackDuration],b=next[MPMediaItemPropertyPlaybackDuration];
    if(a&&b&&!SameValue(a,b)){
        double left,right;
        // Only a stable ID can justify minor duration rounding. Keep the
        // same generation for a running request, never relax source matching.
        if(!sameIdentifier||!Number(a,&left)||!Number(b,&right)||left<1||right<1||
           fabs(left-right)>.25)return NO;
    }
    BOOL sameTitleArtist=pt.length&&[pt isEqual:nt]&&pa.length&&[pa isEqual:na];
    return sameIdentifier||sameTitleArtist;
}
static YMCNLClock ClockFields(NSDictionary *info,NSTimeInterval anchor){
    id elapsed=info[MPNowPlayingInfoPropertyElapsedPlaybackTime],rate=info[MPNowPlayingInfoPropertyPlaybackRate];
    YMCNLClock c={.anchor=anchor,.hasElapsed=elapsed!=nil,.hasRate=rate!=nil};
    if(!Number(elapsed,&c.elapsed))c.elapsed=NAN;
    if(!Number(rate,&c.rate))c.rate=NAN;
    return c;
}
static NSDictionary *Coalesce(NSDictionary *previous,NSDictionary *next,NSTimeInterval oldAnchor,NSTimeInterval now,NSTimeInterval *anchor){
    *anchor=now;
    if(!SameIdentity(previous,next,NO))return [next copy];
    NSMutableDictionary *m=[next mutableCopy];BOOL partial=NO;
    for(NSString *key in @[MPMediaItemPropertyTitle,MPMediaItemPropertyArtist,MPMediaItemPropertyAlbumTitle,
                           MPNowPlayingInfoPropertyExternalContentIdentifier,MPNowPlayingInfoPropertyPlaybackQueueIndex]){
        if((!m[key]||([m[key] isKindOfClass:NSString.class]&&![m[key] length]))&&previous[key]){
            m[key]=previous[key];partial=YES;
        }
    }
    if(previous[MPMediaItemPropertyPlaybackDuration]){
        if(!m[MPMediaItemPropertyPlaybackDuration])partial=YES;
        m[MPMediaItemPropertyPlaybackDuration]=previous[MPMediaItemPropertyPlaybackDuration];
    }
    double duration=0;Number(m[MPMediaItemPropertyPlaybackDuration],&duration);
    YMCNLClock old=ClockFields(previous,oldAnchor),incoming=ClockFields(next,now);
    YMCNLClock merged=YMCNLJoinClock(old,incoming,true,duration);
    if(!incoming.hasElapsed&&merged.hasElapsed){m[MPNowPlayingInfoPropertyElapsedPlaybackTime]=@(merged.elapsed);partial=YES;}
    if(!incoming.hasRate&&merged.hasRate){m[MPNowPlayingInfoPropertyPlaybackRate]=@(merged.rate);partial=YES;}
    if(incoming.hasElapsed!=incoming.hasRate&&merged.hasElapsed&&merged.hasRate)Count(&SplitClocks);
    *anchor=merged.anchor;
    if(partial)Count(&PartialUpdates);
    return [m copy];
}
static void Tick(void);
static void QueueTick(NSTimeInterval delay) {
    // All callers other than the setter already are on the main queue.
    NSTimeInterval due=CACurrentMediaTime()+delay;
    if(TickQueued&&due>=TickDue-.01)return;
    TickQueued=YES;TickDue=due;uint64_t token=++TickToken;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if(token!=TickToken)return;
        TickQueued=NO;Tick();
    });
}
// Both setter and passive changes must advance the same state machine.
// Observed is the real host dictionary; Raw carries only verified fragments.
static NSDictionary *AcceptHostLocked(NSDictionary *incoming,BOOL passive){
    NSDictionary *display=Published?:LastDisplay;
    BOOL copied=Active&&display&&SameIdentity(display,incoming,YES)&&
        SameValue(incoming[MPMediaItemPropertyArtist],display[MPMediaItemPropertyArtist]);
    NSDictionary *clean=incoming;
    if(copied){
        NSMutableDictionary *m=[incoming mutableCopy];
        if(Raw[MPMediaItemPropertyArtist])m[MPMediaItemPropertyArtist]=Raw[MPMediaItemPropertyArtist];
        else [m removeObjectForKey:MPMediaItemPropertyArtist];
        clean=m;
    }
    NSTimeInterval now=CACurrentMediaTime(),newAnchor=now;
    NSDictionary *snapshot=Coalesce(Raw,clean,Anchor,now,&newAnchor);
    double rate;
    if(passive&&!Observed&&!Raw&&!SawEmpty&&Number(snapshot[MPNowPlayingInfoPropertyPlaybackRate],&rate)&&rate>0){
        // Pre-existing running snapshot of unknown age: prepare its text but
        // wait for the next real clock publication before displaying it.
        NSMutableDictionary *m=[snapshot mutableCopy];
        [m removeObjectForKey:MPNowPlayingInfoPropertyElapsedPlaybackTime];snapshot=m;
    }
    if(!SameTrack(Raw,snapshot)){Generation++;LastDisplay=nil;LookupTrackID=nil;}
    if(!snapshot.count&&!SawEmpty)Count(&EmptyTransitions);
    Raw=snapshot.count?snapshot:nil;Anchor=newAnchor;SawEmpty=!Raw;
    Observed=[(passive?incoming:clean) copy];
    Published=passive&&copied?Observed:nil;
    double pos;
    if(Position(Raw,Anchor,&pos,NULL))Count(&ClockReady);
    else if(Raw)Count(&MissingClocks);
    return clean;
}
static void SetHook(MPNowPlayingInfoCenter *self,SEL cmd,NSDictionary *incoming) {
    if(self!=Center){@synchronized(Gate){Count(&OtherCenters);}OriginalSet(self,cmd,incoming);return;}
    @synchronized(Gate){
        Count(&HostUpdates);
        NSDictionary *clean=AcceptHostLocked(incoming,NO);
        OriginalSet(self,cmd,clean);
        if(!Active)return;
    }
    dispatch_async(dispatch_get_main_queue(),^{QueueTick(0);});
}
BOOL YMCNowLyricsAvailable(void){return OriginalSet!=NULL&&Center!=nil;}
BOOL YMCNowLyricsEnabled(void){@synchronized(Gate){return Active;}}
NSDictionary *YMCNowLyricsOriginalInfo(void){
    if(!YMCNowLyricsAvailable())return MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    @synchronized(Gate){
        NSDictionary *actual=Center.nowPlayingInfo;
        NSDictionary *expected=Published?:Observed;
        if(!Active||!Raw||(!SameTrack(actual,expected)&&!SameObservation(actual,expected)))return actual;
        // Keep the actual host's unrelated keys. Recover the unmodified artist
        // and any verified metadata omitted from the latest sparse publication.
        NSMutableDictionary *m=[actual mutableCopy];
        for(NSString *key in @[MPMediaItemPropertyTitle,MPMediaItemPropertyArtist,MPMediaItemPropertyAlbumTitle,
                               MPMediaItemPropertyPlaybackDuration,MPNowPlayingInfoPropertyExternalContentIdentifier])
            if(Raw[key])m[key]=Raw[key];
        return [m copy];
    }
}
// Only replace artist, and refresh the elapsed timestamp so changing display
// metadata cannot reset the host's playhead indicator.
static void PublishLocked(NSString *line) {
    NSDictionary *actual=Center.nowPlayingInfo;
    NSDictionary *expected=Published?:Observed?:Raw;
    if(!SameTrack(actual,expected)||(!Published&&!SameIdentity(Raw,actual,NO)))return;
    if(!String(actual[MPMediaItemPropertyArtist]).length)return;
    NSString *artist=String(Raw[MPMediaItemPropertyArtist]);
    if(!artist.length)return;
    NSString *desired=line.length?line:artist;
    if(SameValue(actual[MPMediaItemPropertyArtist],desired))return;
    if(!line.length&&!Published)return;
    double pos;
    BOOL sameRate=SameValue(actual[MPNowPlayingInfoPropertyPlaybackRate],expected[MPNowPlayingInfoPropertyPlaybackRate]);
    double actualPosition=0, estimatedPosition=0;
    BOOL closeClock=Number(actual[MPNowPlayingInfoPropertyElapsedPlaybackTime],&actualPosition)&&
        Position(Raw,Anchor,&estimatedPosition,NULL)&&fabs(actualPosition-estimatedPosition)<=0.25;
    BOOL sameClock=sameRate&&(SameValue(actual[MPNowPlayingInfoPropertyElapsedPlaybackTime],
        expected[MPNowPlayingInfoPropertyElapsedPlaybackTime])||closeClock);
    if(line.length&&!sameClock)return; // never overwrite an independently updated playback clock
    BOOL valid=sameClock&&Position(Raw,Anchor,&pos,NULL);
    if(line.length&&!valid)return;
    NSMutableDictionary *m=[actual mutableCopy];
    m[MPMediaItemPropertyArtist]=desired;
    if(valid&&actual[MPNowPlayingInfoPropertyElapsedPlaybackTime])m[MPNowPlayingInfoPropertyElapsedPlaybackTime]=@(pos);
    OriginalSet(Center,@selector(setNowPlayingInfo:),m);
    if(line.length)Count(&Writes);
    Published=line.length?[m copy]:nil;
    if(line.length)LastDisplay=Published;else {LastDisplay=nil;Observed=[m copy];}
}
void YMCSetNowLyricsEnabled(BOOL enabled){
    if(!YMCNowLyricsAvailable())return;
    @synchronized(Gate){
        if(Active==enabled)return;
        if(!enabled)PublishLocked(nil);
        Active=enabled;Generation++;Published=nil;LastDisplay=nil;LookupTrackID=nil;
        [NativeURLs removeAllObjects];[NativeTexts removeAllObjects];
        [NSUserDefaults.standardUserDefaults setBool:enabled forKey:Pref];
    }
    dispatch_async(dispatch_get_main_queue(),^{QueueTick(0);});
}
void YMCNowLyricsInvalidate(void){
    // Called after local/source settings change; let any in-flight result expire.
    if(!YMCNowLyricsAvailable())return;
    dispatch_async(dispatch_get_main_queue(),^{
        @synchronized(Gate){
            if(!Active)return;
            PublishLocked(nil);Generation++;
        }
        QueueTick(0);
    });
}
static void InstallCenter(MPNowPlayingInfoCenter *center){
    if(OriginalSet||!center)return;
    Center=center;Gate=[NSObject new];
    NativeURLs=[NSMutableDictionary new];NativeTexts=[NSCache new];NativeTexts.countLimit=16;
    SourceQueue=dispatch_queue_create("ymc.lockscreen.lyrics",DISPATCH_QUEUE_SERIAL);
    Class cls=object_getClass(center);
    SEL sel=@selector(setNowPlayingInfo:);
    Method m=class_getInstanceMethod(cls,sel);
    if(!m||method_getNumberOfArguments(m)!=3)return;
    OriginalSet=(SetInfoIMP)method_getImplementation(m);
    if(!OriginalSet)return;
    if(!class_addMethod(cls,sel,(IMP)SetHook,method_getTypeEncoding(m)))
        method_setImplementation(m,(IMP)SetHook);
    Active=[NSUserDefaults.standardUserDefaults boolForKey:Pref];
    // A persisted opt-in must start the observer even if an automatic media
    // session never invokes this Objective-C setter after app relaunch.
    if(Active)dispatch_async(dispatch_get_main_queue(),^{QueueTick(0);});
    // Do not infer the age of a preexisting snapshot. Wait for a host publication.
}
void YMCNowLyricsInstall(void){InstallCenter(MPNowPlayingInfoCenter.defaultCenter);}
#ifdef YMC_NOW_LYRICS_TESTING
void YMCNowLyricsInstallFixture(id center){InstallCenter(center);}
#endif

static void BeginLoad(NSDictionary *snapshot,uint64_t generation){
    if(Loading||Loaded||CACurrentMediaTime()<RetryAt)return;
    Loading=YES;
    dispatch_async(SourceQueue,^{
        @synchronized(Gate){if(!Active||Generation!=generation)return;}
        NSString *title=String(snapshot[MPMediaItemPropertyTitle]);
        NSString *artist=String(snapshot[MPMediaItemPropertyArtist]);
        double duration=0;
        NSString *tid=Number(snapshot[MPMediaItemPropertyPlaybackDuration],&duration)&&duration>0&&duration<=86400?
            YMCSeenIdForMetadata(title,artist,(NSInteger)llround(duration*1000)):nil;
        // Local/host text first. The explicitly activated built-in preset
        // matches public metadata without needing a Yandex track ID.
        NSString *text=nil;
        @synchronized(Gate){
            if(!Active||Generation!=generation)return;
            LookupTrackID=[tid copy];LookupGeneration=generation;
            if(tid.length)Count(&Matches);
        }
        if(tid.length){
            text=YMCUserLyrics(tid)[@"synced"];
            if(text.length){@synchronized(Gate){if(Active&&Generation==generation)Count(&LocalMatches);}}
            if(!text.length){@synchronized(Gate){text=[NativeTexts objectForKey:tid];if(text.length&&Active&&Generation==generation)Count(&NativeMatches);}}
            BOOL needsSource=!text.length;
            if(needsSource&&!YMCLRCLIBEnabled())text=YMCSourceLyricsCached(tid)[@"synced"];
            BOOL stillActive=NO;
            @synchronized(Gate){stillActive=Active&&Generation==generation;}
            if(!text.length&&stillActive&&YMCLyricsSource().length&&!YMCLRCLIBEnabled())
                text=YMCSourceLyricsIfCurrent(tid,^BOOL{@synchronized(Gate){return Active&&Generation==generation;}})[@"synced"];
            if(needsSource&&text.length){@synchronized(Gate){if(Active&&Generation==generation)Count(&SourceMatches);}}
        }
        BOOL current=NO;@synchronized(Gate){current=Active&&Generation==generation;}
        if(!text.length&&current&&YMCLRCLIBEnabled()&&duration>=1&&duration<=86400){
            @synchronized(Gate){if(Active&&Generation==generation)Count(&BuiltInAttempts);}
            NSString *album=String(snapshot[MPMediaItemPropertyAlbumTitle]);
            NSInteger ms=(NSInteger)llround(duration*1000);
            // The active duration is authoritative. A catalogue ID may match
            // within two seconds without being a safe substitute for this clock.
            text=YMCLRCLIBLookupIfCurrent(title,artist,album,ms,^BOOL{
                @synchronized(Gate){return Active&&Generation==generation;}
            })[@"synced"];
            if(text.length){@synchronized(Gate){if(Active&&Generation==generation)Count(&SourceMatches);}}
        }
        NSData *bytes=String(text).length?[text dataUsingEncoding:NSUTF8StringEncoding]:nil;
        NSMutableData *cues=nil;
        if(YMCLyricsPayloadOK(bytes.bytes,bytes.length)){
            cues=[NSMutableData dataWithLength:YMC_NL_MAX_LINES*sizeof(YMCNLLine)];
            size_t n=YMCNLParse(bytes.bytes,bytes.length,cues.mutableBytes,YMC_NL_MAX_LINES);
            cues.length=n*sizeof(YMCNLLine);
        }
        dispatch_async(dispatch_get_main_queue(),^{
            @synchronized(Gate){
                if(!Active||Generation!=generation||LoadGeneration!=generation){Count(&StaleLoads);return;}
                if(cues.length)Count(&ReadyLoads);else Count(&FailedLoads);
            }
            Loading=NO;Loaded=cues.length>0;
            // A metadata match or outgoing request is not a successful load.
            // Missing/late local IDs and transient provider failures retry with
            // bounded backoff instead of permanently disabling the current track.
            static const double delays[]={3,8,20,45,90};
            if(Loaded){Misses=0;RetryAt=0;}
            else {RetryAt=CACurrentMediaTime()+delays[MIN(Misses,4u)];if(Misses<4)Misses++;}
            LRC=Loaded?bytes:nil;CueBytes=[cues copy];
            QueueTick(0);
        });
    });
}

// Some iOS hosts publish through automatic Now Playing sessions instead
// of repeatedly calling the setter. Observe a changed clock/track, never
// guess the age of a preexisting positive-rate snapshot.
static void ObserveHostLocked(void){
    NSDictionary *actual=Center.nowPlayingInfo;
    if(!actual.count&&!Raw){SawEmpty=YES;return;}
    if(SameObservation(actual,Published?:Observed))return;
    // Even a new item with no elapsed time must retire the previous line now.
    // Conversely, an ID-only clock publication is not a clear.
    AcceptHostLocked(actual,YES);Count(&PassiveUpdates);
}
static NSString *LineAt(double position,double duration){
    if(position>=duration||!CueBytes.length||!LRC.length)return nil;
    const YMCNLLine *c=CueBytes.bytes;
    ptrdiff_t i=YMCNLIndex(c,CueBytes.length/sizeof(*c),(int64_t)floor(position*1000));
    if(i<0||!c[i].length||c[i].length>2048||c[i].start>LRC.length||c[i].length>LRC.length-c[i].start)return nil;
    NSString *s=[[NSString alloc]initWithBytes:(const char *)LRC.bytes+c[i].start length:c[i].length encoding:NSUTF8StringEncoding];
    s=[s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length&&s.length<=280&&[s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound?s:nil;
}
NSString *YMCNowLyricsPlayerLine(void){
    if(!NSThread.isMainThread||!YMCNowLyricsAvailable())return nil;
    @synchronized(Gate){
        double position;
        if(!Active||!Loaded||LoadGeneration!=Generation||!Position(Raw,Anchor,&position,NULL))return nil;
        NSDictionary *actual=Center.nowPlayingInfo,*expected=Published?:Observed;
        if(!SameObservation(actual,expected)){
            // A session getter can advance elapsed time between observer ticks.
            // Never reuse a line for another item, a changed rate or a seek.
            double elapsed;
            if(!SameTrack(actual,expected)||
               !SameValue(actual[MPNowPlayingInfoPropertyPlaybackRate],expected[MPNowPlayingInfoPropertyPlaybackRate])||
               !Number(actual[MPNowPlayingInfoPropertyElapsedPlaybackTime],&elapsed)||fabs(elapsed-position)>.25)return nil;
        }
        return LineAt(position,[Raw[MPMediaItemPropertyPlaybackDuration] doubleValue]);
    }
}
static void Tick(void){
    NSDictionary *snapshot;uint64_t generation;NSTimeInterval anchor;
    @synchronized(Gate){
        if(!Active){LRC=nil;CueBytes=nil;Loaded=Loading=NO;LoadGeneration=0;Misses=0;return;}
        ObserveHostLocked();
        snapshot=Raw;generation=Generation;anchor=Anchor;
    }
    if(LoadGeneration!=generation){
        LoadGeneration=generation;LRC=nil;CueBytes=nil;Loaded=Loading=NO;RetryAt=0;Misses=0;
    }
    if(!snapshot){QueueTick(2);return;}
    double position,rate,duration;
    // Fetch on stable metadata immediately, even while the player is still
    // publishing its timing fields; display still waits for a verified clock.
    if(String(snapshot[MPMediaItemPropertyTitle]).length&&String(snapshot[MPMediaItemPropertyArtist]).length&&
       Number(snapshot[MPMediaItemPropertyPlaybackDuration],&duration)&&duration>=1&&duration<=86400)BeginLoad(snapshot,generation);
    BOOL timed=String(snapshot[MPMediaItemPropertyArtist]).length&&Position(snapshot,anchor,&position,&rate);
    NSString *line=timed?LineAt(position,[snapshot[MPMediaItemPropertyPlaybackDuration] doubleValue]):nil;
    @synchronized(Gate){
        if(!Active||Generation!=generation||Raw!=snapshot){QueueTick(0);return;}
        // Restore the original artist if a passive update copied our line
        // but explicitly invalidated the clock. Never rewrite its timing.
        if(timed||Published)PublishLocked(line);
    }
    if(!timed){QueueTick(1);return;}
    // The setter wakes us immediately. Poll more slowly for passive sessions
    // while paused or waiting for a source.
    if(rate>0&&position<[snapshot[MPMediaItemPropertyPlaybackDuration] doubleValue])
        QueueTick(CueBytes.length?0.25:1.0);
    else QueueTick(2); // detect a pause/resume published by automatic sessions
}

static NSString *NativeLrcTrack(NSURL *url){
    if(![url.scheme.lowercaseString isEqual:@"https"]||url.user.length||url.password.length||
       (url.port&&url.port.integerValue!=443))return nil;
    NSString *h=url.host.lowercaseString;
    if(![@[@"api.music.yandex.net",@"api.music.yandex.ru",@"api.music.yandex.com"] containsObject:h?:@""])return nil;
    NSArray *p=url.pathComponents;
    if(p.count!=4||![p[1] isEqual:@"tracks"]||![p[3] isEqual:@"lyrics"])return nil;
    NSString *tid=p[2];
    if(!tid.length||tid.length>24||[tid rangeOfCharacterFromSet:
        [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location!=NSNotFound)return nil;
    NSUInteger formats=0;
    for(NSURLQueryItem *item in [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO].queryItems)
        if([item.name.lowercaseString isEqual:@"format"]){if(![item.value.uppercaseString isEqual:@"LRC"])return nil;formats++;}
    return formats==1?tid:nil;
}
static BOOL NativeTextURL(NSURL *url){
    NSString *h=url.host.lowercaseString;
    if(![url.scheme.lowercaseString isEqual:@"https"]||url.user.length||url.password.length||url.fragment.length||
       !h.length||url.absoluteString.length>4096||(url.port&&url.port.integerValue!=443))return NO;
    return [h isEqual:@"yandex.net"]||[h hasSuffix:@".yandex.net"]||
           [h isEqual:@"yandex.ru"]||[h hasSuffix:@".yandex.ru"]||
           [h isEqual:@"yandex.com"]||[h hasSuffix:@".yandex.com"];
}
static void CacheNativeText(NSString *tid,NSData *bytes){
    if(!tid.length||!YMCLyricsPayloadOK(bytes.bytes,bytes.length))return;
    NSString *text=[[NSString alloc]initWithData:bytes encoding:NSUTF8StringEncoding];
    if(!text.length)return;
    NSMutableData *buf=[NSMutableData dataWithLength:YMC_NL_MAX_LINES*sizeof(YMCNLLine)];
    if(!YMCNLParse(bytes.bytes,bytes.length,buf.mutableBytes,YMC_NL_MAX_LINES))return;
    BOOL changed=NO;
    @synchronized(Gate){
        if(!Active)return;
        if(![text isEqual:[NativeTexts objectForKey:tid]]){
            [NativeTexts setObject:text forKey:tid];Count(&NativeCaptures);changed=YES;
        }
    }
    if(changed)dispatch_async(dispatch_get_main_queue(),^{
        @synchronized(Gate){
            if(!Active||LookupGeneration!=Generation||![LookupTrackID isEqual:tid])return;
            PublishLocked(nil);Generation++;
        }
        QueueTick(0);
    });
}
void YMCNowLyricsObserveAPI(NSURL *url,NSInteger status,NSData *data){
    if(!YMCNowLyricsEnabled()||status!=200||!data.length||data.length>YMC_NL_MAX_BYTES)return;
    NSString *tid=NativeLrcTrack(url);if(!tid)return;
    id raw=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    NSDictionary *root=[raw isKindOfClass:NSDictionary.class]?(NSDictionary *)raw:nil;
    id result=root[@"result"];
    NSDictionary *entry=[result isKindOfClass:NSDictionary.class]?(NSDictionary *)result:nil;
    NSString *dl=String(entry[@"downloadUrl"]);
    if(!dl.length)return;
    NSString *prefix=@"data:text/plain;charset=utf-8,";
    if([dl hasPrefix:prefix]){
        NSString *text=[[dl substringFromIndex:prefix.length] stringByRemovingPercentEncoding];
        CacheNativeText(tid,[text dataUsingEncoding:NSUTF8StringEncoding]);return;
    }
    NSURL *download=[NSURL URLWithString:dl];
    if(!NativeTextURL(download))return;
    @synchronized(Gate){
        if(!Active)return;
        // Exact signed URL lives only briefly in memory; no logs or persistence.
        if(NativeURLs.count>=16)[NativeURLs removeAllObjects];
        NativeURLs[download.absoluteString]=@{@"tid":tid,@"until":@(CACurrentMediaTime()+120)};
    }
}
BOOL YMCNowLyricsKnownDownload(NSURL *url){
    if(!NativeTextURL(url))return NO;
    @synchronized(Gate){
        NSDictionary *entry=NativeURLs[url.absoluteString];
        return Active&&entry&&[entry[@"until"] doubleValue]>CACurrentMediaTime();
    }
}
void YMCNowLyricsObserveDownload(NSURL *url,NSURL *finalURL,NSInteger status,NSData *data){
    if(status!=200||![url.absoluteString isEqual:finalURL.absoluteString])return;
    NSString *tid=nil;
    @synchronized(Gate){
        NSDictionary *entry=NativeURLs[url.absoluteString];
        if(Active&&entry&&[entry[@"until"] doubleValue]>CACurrentMediaTime())tid=entry[@"tid"];
        [NativeURLs removeObjectForKey:url.absoluteString];
    }
    if(tid)CacheNativeText(tid,data);
}
