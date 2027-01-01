#import "YMCNowPlayingLyrics.h"
#import "YMCNowLyricsCore.h"
#import "YMCLyricsGuard.h"
#import "YMCNowLyricsInputs.h"
#import "YMCLRCLIBProvider.h"
#import "YMCLRCLIBFormat.h"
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
static NSUInteger HostUpdates, PassiveUpdates, ClockReady, Matches, LocalMatches, NativeMatches, SourceMatches, Writes, NativeCaptures, BuiltInAttempts, PartialUpdates, EmptyTransitions, OtherCenters;
static void Count(NSUInteger *n){if(*n<NSUIntegerMax)(*n)++;}
NSString *YMCNowLyricsDiagnostics(void){
    @synchronized(Gate){
        return [NSString stringWithFormat:@"Текст на экране блокировки · %@ · публикаций хоста %lu · пассивных обновлений %lu · валидных часов %lu · совпадений %lu · локальных %lu · штатных %lu · источника %lu · записей %lu · штатных LRC %lu · LRCLIB попыток %lu · частичных %lu · переходов через пустое %lu · других центров %lu",
            Active?@"вкл.":@"выкл.",(unsigned long)HostUpdates,(unsigned long)PassiveUpdates,(unsigned long)ClockReady,(unsigned long)Matches,
            (unsigned long)LocalMatches,(unsigned long)NativeMatches,(unsigned long)SourceMatches,(unsigned long)Writes,(unsigned long)NativeCaptures,(unsigned long)BuiltInAttempts,(unsigned long)PartialUpdates,(unsigned long)EmptyTransitions,(unsigned long)OtherCenters];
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
static NSString *LoadedTrackID;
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
                          MPMediaItemPropertyPlaybackDuration,MPNowPlayingInfoPropertyExternalContentIdentifier])
        if(!SameValue(a[k],b[k]))return NO;
    return YES;
}
static BOOL SameTrack(NSDictionary *a,NSDictionary *b) {
    return SameItem(a,b)&&SameValue(a[MPMediaItemPropertyArtist],b[MPMediaItemPropertyArtist]);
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
    id pi=previous[MPNowPlayingInfoPropertyExternalContentIdentifier],ni=next[MPNowPlayingInfoPropertyExternalContentIdentifier];
    NSString *pa=String(previous[MPMediaItemPropertyArtist]),*na=String(next[MPMediaItemPropertyArtist]);
    if(pi&&ni&&!SameValue(pi,ni))return NO;
    if(!ignoreArtist&&pa.length&&na.length&&![pa isEqual:na])return NO;
    for(NSString *key in @[MPMediaItemPropertyAlbumTitle,MPMediaItemPropertyPlaybackDuration]){
        if(previous[key]&&next[key]&&!SameValue(previous[key],next[key]))return NO;
    }
    BOOL sameIdentifier=pi&&ni&&SameValue(pi,ni);
    BOOL sameTitleArtist=pt.length&&nt.length&&[pt isEqual:nt]&&pa.length&&na.length&&[pa isEqual:na];
    // With no identifier, requiring title AND artist prevents guessing on a
    // partial update; for known display-copy recognition artist is the old line.
    return sameIdentifier||sameTitleArtist;
}
static NSDictionary *Coalesce(NSDictionary *previous,NSDictionary *next,NSTimeInterval oldAnchor,NSTimeInterval now,NSTimeInterval *anchor){
    *anchor=now;
    if(!SameIdentity(previous,next,NO))return [next copy];
    NSMutableDictionary *m=[next mutableCopy];BOOL partial=NO;
    for(NSString *key in @[MPMediaItemPropertyTitle,MPMediaItemPropertyArtist,MPMediaItemPropertyAlbumTitle,
                           MPMediaItemPropertyPlaybackDuration,MPNowPlayingInfoPropertyExternalContentIdentifier]){
        if(!m[key]&&previous[key]){m[key]=previous[key];partial=YES;}
    }
    id elapsed=next[MPNowPlayingInfoPropertyElapsedPlaybackTime],rate=next[MPNowPlayingInfoPropertyPlaybackRate];
    if(!elapsed||!rate){
        double p,oldRate;
        if(Position(previous,oldAnchor,&p,&oldRate)){
            if(!elapsed&&!rate){
                // No clock publication: retain the original anchor, not now.
                m[MPNowPlayingInfoPropertyElapsedPlaybackTime]=previous[MPNowPlayingInfoPropertyElapsedPlaybackTime];
                m[MPNowPlayingInfoPropertyPlaybackRate]=previous[MPNowPlayingInfoPropertyPlaybackRate];
                *anchor=oldAnchor;
            }else{
                if(!elapsed)m[MPNowPlayingInfoPropertyElapsedPlaybackTime]=@(p);
                if(!rate)m[MPNowPlayingInfoPropertyPlaybackRate]=@(oldRate);
            }
            partial=YES;
        }
    }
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
static void SetHook(MPNowPlayingInfoCenter *self,SEL cmd,NSDictionary *incoming) {
    if(self!=Center){@synchronized(Gate){Count(&OtherCenters);}OriginalSet(self,cmd,incoming);return;}
    @synchronized(Gate){
        Count(&HostUpdates);
        if(!Active){
            // Remember only the host's current in-process snapshot and the
            // actual publication time. No lookup/network or display change.
            NSTimeInterval now=CACurrentMediaTime(),newAnchor=now;
            NSDictionary *snapshot=Coalesce(Raw,incoming,Anchor,now,&newAnchor);
            if(!SameTrack(Raw,snapshot))Generation++;
            Raw=snapshot;Observed=[incoming copy];SawEmpty=!String(Raw[MPMediaItemPropertyTitle]).length;Anchor=newAnchor;Published=nil;LastDisplay=nil;
            double pos;if(Position(Raw,Anchor,&pos,NULL))Count(&ClockReady);
            OriginalSet(self,cmd,incoming);return;
        }
        // Hosts can read back our display dictionary before updating an unrelated
        // key. Restore the original artist only for the same identified item.
        NSDictionary *clean=incoming;
        NSDictionary *display=Published?:LastDisplay;
        if(display&&SameIdentity(display,incoming,YES)&&
           SameValue(incoming[MPMediaItemPropertyArtist],display[MPMediaItemPropertyArtist])){
            NSMutableDictionary *m=[incoming mutableCopy];
            if(Raw[MPMediaItemPropertyArtist])m[MPMediaItemPropertyArtist]=Raw[MPMediaItemPropertyArtist];
            else [m removeObjectForKey:MPMediaItemPropertyArtist];
            clean=m;
        }
        NSTimeInterval now=CACurrentMediaTime(),newAnchor=now;
        NSDictionary *snapshot=Coalesce(Raw,clean,Anchor,now,&newAnchor);
        if(!SameTrack(Raw,snapshot)){Generation++;LastDisplay=nil;}
        if(!String(snapshot[MPMediaItemPropertyTitle]).length&&!SawEmpty)Count(&EmptyTransitions);
        Raw=snapshot;Observed=[clean copy];SawEmpty=!String(Raw[MPMediaItemPropertyTitle]).length;Anchor=newAnchor;Published=nil;
        double pos;if(Position(Raw,Anchor,&pos,NULL))Count(&ClockReady);
        OriginalSet(self,cmd,clean);
    }
    dispatch_async(dispatch_get_main_queue(),^{QueueTick(0);});
}
BOOL YMCNowLyricsAvailable(void){return OriginalSet!=NULL&&Center!=nil;}
BOOL YMCNowLyricsEnabled(void){@synchronized(Gate){return Active;}}
NSDictionary *YMCNowLyricsOriginalInfo(void){
    if(!YMCNowLyricsAvailable())return MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    @synchronized(Gate){
        NSDictionary *actual=Center.nowPlayingInfo;
        if(!Published||!SameTrack(actual,Published))return actual;
        NSMutableDictionary *m=[actual mutableCopy];
        if(Raw[MPMediaItemPropertyArtist])m[MPMediaItemPropertyArtist]=Raw[MPMediaItemPropertyArtist];
        else [m removeObjectForKey:MPMediaItemPropertyArtist];
        return m;
    }
}
// Only replace artist, and refresh the elapsed timestamp so changing display
// metadata cannot reset the host's playhead indicator.
static void PublishLocked(NSString *line) {
    NSDictionary *actual=Center.nowPlayingInfo;
    NSDictionary *expected=Published?:Observed?:Raw;
    if(!SameTrack(actual,expected))return; // e.g. automatic Now Playing publisher changed the item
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
        Active=enabled;Generation++;Published=nil;LastDisplay=nil;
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
        if(tid.length){
            @synchronized(Gate){if(Active&&Generation==generation)Count(&Matches);}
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
            // Reuse the canonical observed track metadata only when the exact
            // ID is already unambiguous and normalized fields still agree.
            // This eliminates duplicate cache keys for the native player and
            // Now Playing's slightly different millisecond representation.
            NSDictionary *seen=tid.length?YMCSeenInfo(tid):nil;
            NSInteger observed=LyricsDuration(seen[@"d"]);
            if(observed&&llabs((long long)observed-ms)<=2000&&
               [YMCLRCLIBCleanTitle(title) isEqual:YMCLRCLIBCleanTitle(seen[@"t"])]&&
               [LyricsMetadataNorm(artist) isEqual:LyricsMetadataNorm(seen[@"a"])]){
                title=seen[@"t"];artist=seen[@"a"];ms=observed;
            }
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
            @synchronized(Gate){if(!Active||Generation!=generation)return;}
            if(LoadGeneration!=generation)return;
            Loading=NO;Loaded=cues.length>0;
            LoadedTrackID=[tid copy];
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
static BOOL SameClock(NSDictionary *a,NSDictionary *b){
    return SameValue(a[MPNowPlayingInfoPropertyElapsedPlaybackTime],b[MPNowPlayingInfoPropertyElapsedPlaybackTime])&&
           SameValue(a[MPNowPlayingInfoPropertyPlaybackRate],b[MPNowPlayingInfoPropertyPlaybackRate]);
}
static void ObserveHostLocked(void){
    NSDictionary *actual=Center.nowPlayingInfo;
    if(!String(actual[MPMediaItemPropertyTitle]).length){
        if(Raw){Raw=nil;Published=nil;LastDisplay=nil;Generation++;}
        if(!SawEmpty)Count(&EmptyTransitions);
        Observed=nil;SawEmpty=YES;return;
    }
    if(Published&&SameTrack(actual,Published)){
        SawEmpty=NO;
        // Preserve our original artist; only accept independently changed
        // real timing, keeping the display snapshot for safe restoration.
        if(!SameClock(actual,Published)){
            double p,r;NSTimeInterval now=CACurrentMediaTime();
            if(Position(actual,now,&p,&r)){
                NSMutableDictionary *m=[actual mutableCopy];if(Raw[MPMediaItemPropertyArtist])m[MPMediaItemPropertyArtist]=Raw[MPMediaItemPropertyArtist];
                Raw=[m copy];Anchor=now;Published=[actual copy];Count(&PassiveUpdates);Count(&ClockReady);
            }
        }
        Observed=[actual copy];return;
    }
    if(Published)Published=nil; // overwritten by the host; not ours anymore
    if(Raw&&SameTrack(actual,Raw)&&SameClock(actual,Raw)){Observed=[actual copy];SawEmpty=NO;return;}
    BOOL changed=Observed&&(!SameTrack(actual,Observed)||!SameClock(actual,Observed));
    double p,r;NSTimeInterval now=CACurrentMediaTime();
    if(Position(actual,now,&p,&r)&&(changed||SawEmpty||r==0||(Raw&&!SameTrack(actual,Raw)))){
        NSTimeInterval newAnchor=now;NSDictionary *snapshot=Coalesce(Raw,actual,Anchor,now,&newAnchor);
        if(!SameTrack(Raw,snapshot)){Generation++;LastDisplay=nil;}
        Raw=snapshot;Anchor=newAnchor;Count(&PassiveUpdates);Count(&ClockReady);
    }
    Observed=[actual copy];SawEmpty=NO;
}
static void Tick(void){
    NSDictionary *snapshot;uint64_t generation;NSTimeInterval anchor;
    @synchronized(Gate){
        if(!Active){LRC=nil;CueBytes=nil;Loaded=Loading=NO;LoadGeneration=0;Misses=0;LoadedTrackID=nil;return;}
        ObserveHostLocked();
        snapshot=Raw;generation=Generation;anchor=Anchor;
    }
    if(!snapshot){QueueTick(2);return;}
    if(LoadGeneration!=generation){
        LoadGeneration=generation;LRC=nil;CueBytes=nil;Loaded=Loading=NO;RetryAt=0;Misses=0;LoadedTrackID=nil;
    }
    double position,rate,duration;
    // Fetch on stable metadata immediately, even while the player is still
    // publishing its timing fields; display still waits for a verified clock.
    if(String(snapshot[MPMediaItemPropertyTitle]).length&&String(snapshot[MPMediaItemPropertyArtist]).length&&
       Number(snapshot[MPMediaItemPropertyPlaybackDuration],&duration)&&duration>=1&&duration<=86400)BeginLoad(snapshot,generation);
    if(!String(snapshot[MPMediaItemPropertyArtist]).length||!Position(snapshot,anchor,&position,&rate)){QueueTick(1);return;}
    NSString *line=nil;
    if(position<[snapshot[MPMediaItemPropertyPlaybackDuration] doubleValue]&&CueBytes.length&&LRC.length){
        const YMCNLLine *c=CueBytes.bytes;
        ptrdiff_t i=YMCNLIndex(c,CueBytes.length/sizeof(*c),(int64_t)floor(position*1000));
        if(i>=0&&c[i].length&&c[i].length<=2048&&c[i].start<=LRC.length&&c[i].length<=LRC.length-c[i].start){
            NSString *s=[[NSString alloc]initWithBytes:(const char *)LRC.bytes+c[i].start length:c[i].length encoding:NSUTF8StringEncoding];
            s=[s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if(s.length&&s.length<=280&&[s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound)line=s;
        }
    }
    @synchronized(Gate){
        if(!Active||Generation!=generation||Raw!=snapshot){QueueTick(0);return;}
        PublishLocked(line);
    }
    // A paused track is static; a host seek/resume wakes us. No extra poll when
    // metadata doesn't exist. Retry unresolved track IDs only while playing.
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
        // A preloaded lyric for a different playlist item must not reset the
        // current track or invalidate an already successful load.
        if(!Loaded||[LoadedTrackID isEqual:tid])YMCNowLyricsInvalidate();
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
