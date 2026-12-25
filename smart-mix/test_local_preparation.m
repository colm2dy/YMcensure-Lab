#import "YMCLocalMixPreparation.h"
#import "YMCFileMixAnalysis.h"
#import <assert.h>
#import <stdio.h>
#import <string.h>

// Silence with one diagnostic PCM impulse; no music, network, playback or export.
static NSURL *Diagnostic(NSURL *dir, NSString *name, uint32_t rate, uint32_t impulse, int16_t value) {
    uint32_t samples=8*rate, length=2*samples, chunk=36+length, fmt=16, bytes=2*rate;
    uint16_t pcm=1, channels=1, block=2, bits=16;
    NSMutableData *data=[NSMutableData dataWithLength:44+length]; char *p=data.mutableBytes;
    memcpy(p,"RIFF",4);memcpy(p+4,&chunk,4);memcpy(p+8,"WAVEfmt ",8);memcpy(p+16,&fmt,4);
    memcpy(p+20,&pcm,2);memcpy(p+22,&channels,2);memcpy(p+24,&rate,4);memcpy(p+28,&bytes,4);
    memcpy(p+32,&block,2);memcpy(p+34,&bits,2);memcpy(p+36,"data",4);memcpy(p+40,&length,4);
    assert(impulse<samples);memcpy(p+44+2*impulse,&value,2);
    NSURL *url=[dir URLByAppendingPathComponent:name];assert([data writeToURL:url atomically:YES]);return url;
}
static AVQueuePlayer *Pair(NSURL *a, NSURL *b) {
    return [AVQueuePlayer queuePlayerWithItems:@[[AVPlayerItem playerItemWithURL:a],[AVPlayerItem playerItemWithURL:b]]];
}
static void Run(AVQueuePlayer *queue, YMCLocalMediaStore *store, int expectedCode,
                void (^edit)(YMCLocalMixTicket *)) {
    __attribute__((objc_precise_lifetime)) AVQueuePlayer *live=queue;
    __block unsigned calls=0;
    YMCLocalMixTicket *ticket=YMCPrepareImportedQueueOverlap(live,store,^(AVAudioPCMBuffer *pcm,YMCMixPlan plan,YMCTransitionTimeline timeline,NSError *err){
        assert(NSThread.isMainThread && !calls);calls++;
        if(expectedCode){
            if(!err||err.code!=expectedCode)fprintf(stderr,"unexpected disposition: %s\n",err.description.UTF8String?:"<nil>");
            assert(!pcm && err && err.code==expectedCode && plan.seconds==0 && timeline.outputFrames==0 && timeline.incomingContinuationFrame==0);return;
        }
        if(!pcm)fprintf(stderr,"prepare failed: %s\n",err.description.UTF8String);
        assert(pcm && !err && !plan.beatAligned && plan.incomingRate==1 && plan.seconds==3);
        assert(plan.outgoingStart==5 && plan.incomingStart==0 && pcm.frameLength==3*32000);
        assert(timeline.sampleRate==32000 && timeline.appliedRate==1 && timeline.outputFrames==pcm.frameLength);
        assert(timeline.outgoingStartFrame==5*32000 && timeline.outgoingEndFrame==8*32000);
        assert(timeline.incomingStartFrame==0 && timeline.incomingReadEndFrame==3*32000 &&
               timeline.incomingContinuationFrame==3*32000);
        const float *s=pcm.floatChannelData[0];
        assert(fabs(s[0]-.25)<.001 && fabs(s[pcm.frameLength-1]+.5)<.001);
        for(unsigned i=1;i<pcm.frameLength-1;i++) assert(s[i]==0.f);
    });
    if(edit)edit(ticket);
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:20];
    while(!calls && deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    assert(calls==1);
}
static BOOL WriteImpulses(NSURL *url,double period,double phase,double duration) {
    AVAudioFormat *fmt=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:48000 channels:2];
    NSError *err=nil;
    AVAudioFile *file=[[AVAudioFile alloc] initForWriting:url settings:fmt.settings commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:&err];
    if(!file){NSLog(@"write error %@",err);return NO;}
    AVAudioPCMBuffer *buf=[[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:(AVAudioFrameCount)llround(duration*48000)];
    buf.frameLength=buf.frameCapacity;
    for(unsigned c=0;c<2;c++)memset(buf.floatChannelData[c],0,buf.frameLength*sizeof(float));
    for(double t=phase;t<duration;t+=period){
        size_t k=(size_t)llround(t*48000);
        for(unsigned j=0;j<320&&k+j<buf.frameLength;j++){
            float v=(float)(.65*exp(-(double)j/48.0)*(j%2?1:-1));
            buf.floatChannelData[0][k+j]=v;buf.floatChannelData[1][k+j]=-v;
        }
    }
    BOOL ok=[file writeFromBuffer:buf error:&err];if(!ok)NSLog(@"write error %@",err);return ok;
}

static void TestRhythmicPair(AVQueuePlayer *queue,YMCLocalMediaStore *store,BOOL stretch,BOOL cancel) {
    __attribute__((objc_precise_lifetime)) AVQueuePlayer *live=queue;
    NSArray *same=live.items;
    __block BOOL done=NO;
    YMCLocalMixTicket *ticket=YMCPrepareImportedQueueOverlap(live,store,
        ^(AVAudioPCMBuffer *pcm,YMCMixPlan plan,YMCTransitionTimeline t,NSError *err){
        assert(!done && NSThread.isMainThread);done=YES;
        if(cancel){assert(!pcm&&err.code==2&&t.outputFrames==0);return;}
        if(!pcm){
            // Actual DSP transient alignment may fail on a particular OS.
            // Only a real guard rejection is accepted as evidence of safe fallback;
            // analysis, slicing, duration and generic render errors fail the fixture.
            fprintf(stderr,"rhythmic guard: %s / %s\n",err.description.UTF8String,err.userInfo.description.UTF8String);
            assert(stretch && [err.domain isEqualToString:@"YMC.LocalOverlap"] && err.code==5);
            assert(err.userInfo[@"alignmentPeakCount"]!=nil && t.outputFrames==0 && !plan.beatAligned);
            return;
        }
        assert(!err&&plan.beatAligned&&pcm.frameLength==t.outputFrames && t.sampleRate==48000);
        assert(fabs(plan.incomingRate-(stretch?1.04:1))<.03);
        assert(t.outgoingStartFrame==llround(plan.outgoingStart*t.sampleRate) &&
               t.outgoingEndFrame==t.outgoingStartFrame+t.outputFrames);
        assert(t.incomingStartFrame==llround(plan.incomingStart*t.sampleRate) &&
               t.incomingContinuationFrame==t.incomingStartFrame+llround(t.outputFrames*t.appliedRate));
        assert(t.incomingReadEndFrame>=t.incomingContinuationFrame);
        if(stretch)assert(t.alignment.usable&&fabs(t.alignment.delay)<=.02&&
                          t.incomingReadEndFrame>t.incomingContinuationFrame);
        else assert(t.appliedRate==1 && t.incomingReadEndFrame==t.incomingContinuationFrame);
        float peak=0;
        for(AVAudioFrameCount i=0;i<pcm.frameLength;i++){
            float sample=pcm.floatChannelData[0][i];
            assert(isfinite(sample)&&fabsf(sample)<=1.000001f);peak=fmaxf(peak,fabsf(sample));
        }
        assert(peak>.01);
        printf("rhythmic overlap accepted: rate %.4f, frames %u, measured alignment delay %.0f ms, continuation %lld\n",
            plan.incomingRate,t.outputFrames,t.alignment.delay*1000,(long long)t.incomingContinuationFrame);
    });
    if(cancel)[ticket cancel];
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:20];
    while(!done&&deadline.timeIntervalSinceNow>0)
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    assert(done && live.rate==0 && [live.items isEqualToArray:same] && live.currentItem==same[0]);
}

int main(void) {
    @autoreleasepool {
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *dir=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
        assert([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
        NSURL *rawA=Diagnostic(dir,@"out.wav",32000,5*32000,8192);
        NSURL *rawB=Diagnostic(dir,@"in.wav",32000,3*32000-1,-16384);
        NSURL *rawC=Diagnostic(dir,@"bad-rate.wav",48000,0,4096);
        YMCLocalMediaStore *store=[[YMCLocalMediaStore alloc] initWithDirectory:[dir URLByAppendingPathComponent:@"imports"] error:NULL];
        NSDictionary *ra=[store importFile:rawA error:NULL],*rb=[store importFile:rawB error:NULL],*rc=[store importFile:rawC error:NULL];
        assert(ra&&rb&&rc);
        NSURL *a=[store fileURLForTrack:ra],*b=[store fileURLForTrack:rb],*c=[store fileURLForTrack:rc];
        AVAudioFile *opened=[[AVAudioFile alloc] initForReading:a commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:NULL];
        __block unsigned poll=0;NSError *err=nil;YMCFileMixAnalysis partial;
        assert(!YMCAnalyzeOpenMixFile(opened,YES,^BOOL{ return ++poll==3; },&partial,&err));
        assert(err.code==9 && poll==3);
        AVQueuePlayer *q=Pair(a,b);NSArray *same=q.items;
        Run(q,store,0,nil);
        assert(q.rate==0 && [q.items isEqualToArray:same] && q.currentItem==same[0]);
        __block unsigned busyCalls=0;
        Run(q,store,2,^(YMCLocalMixTicket *t){
            YMCPrepareImportedQueueOverlap(q,store,^(AVAudioPCMBuffer *pcm,YMCMixPlan plan,YMCTransitionTimeline timeline,NSError *err){
                assert(NSThread.isMainThread && !busyCalls && !pcm && err.code==1 && plan.seconds==0 && timeline.outputFrames==0 && timeline.incomingContinuationFrame==0);busyCalls++;
            });
            [t cancel];
        });
        NSDate *busyDeadline=[NSDate dateWithTimeIntervalSinceNow:2];
        while(!busyCalls && busyDeadline.timeIntervalSinceNow>0)
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
        assert(busyCalls==1);
        Run(q,store,0,nil); // cancelled job and rejected admission do not wedge later work
        Run(Pair(a,rawB),store,1,nil);
        Run(Pair(a,c),store,4,nil);
        Run(q,store,3,^(YMCLocalMixTicket *t){[q removeItem:q.items.lastObject];});
        q=Pair(a,b);
        Run(q,store,3,^(YMCLocalMixTicket *t){assert([store removeTrack:rb error:NULL]);});
        [q removeAllItems];
        NSURL *beatA=[dir URLByAppendingPathComponent:@"beatA.caf"],*beatB=[dir URLByAppendingPathComponent:@"beatB.caf"],
              *beatC=[dir URLByAppendingPathComponent:@"beatC.caf"];
        assert(WriteImpulses(beatA,.5,.12,24.3)&&WriteImpulses(beatB,.5,.16,18)&&WriteImpulses(beatC,.52,.16,18));
        NSDictionary *ba=[store importFile:beatA error:NULL],*bb=[store importFile:beatB error:NULL],*bc=[store importFile:beatC error:NULL];
        assert(ba&&bb&&bc);
        NSURL *ua=[store fileURLForTrack:ba],*ub=[store fileURLForTrack:bb],*uc=[store fileURLForTrack:bc];
        TestRhythmicPair(Pair(ua,ub),store,NO,NO);
        TestRhythmicPair(Pair(ua,uc),store,YES,YES);
        TestRhythmicPair(Pair(ua,uc),store,YES,NO);
        assert([fm removeItemAtURL:dir error:NULL]);
        puts("PASS: real queue -> import provenance -> bounded same-handle analysis/slices -> verified offline PCM; exact endpoints, mismatch, cancellation, queue/removal invalidation");
    }
}
