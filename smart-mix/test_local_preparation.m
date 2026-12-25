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
    YMCLocalMixTicket *ticket=YMCPrepareImportedQueueOverlap(live,store,^(AVAudioPCMBuffer *pcm,YMCMixPlan plan,NSError *err){
        assert(NSThread.isMainThread && !calls);calls++;
        if(expectedCode){
            if(!err||err.code!=expectedCode)fprintf(stderr,"unexpected disposition: %s\n",err.description.UTF8String?:"<nil>");
            assert(!pcm && err && err.code==expectedCode && plan.seconds==0);return;
        }
        if(!pcm)fprintf(stderr,"prepare failed: %s\n",err.description.UTF8String);
        assert(pcm && !err && !plan.beatAligned && plan.incomingRate==1 && plan.seconds==3);
        assert(plan.outgoingStart==5 && plan.incomingStart==0 && pcm.frameLength==3*32000);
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
            YMCPrepareImportedQueueOverlap(q,store,^(AVAudioPCMBuffer *pcm,YMCMixPlan plan,NSError *err){
                assert(NSThread.isMainThread && !busyCalls && !pcm && err.code==1 && plan.seconds==0);busyCalls++;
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
        [q removeAllItems];assert([fm removeItemAtURL:dir error:NULL]);
        puts("PASS: real queue -> import provenance -> bounded same-handle analysis/slices -> verified offline PCM; exact endpoints, mismatch, cancellation, queue/removal invalidation");
    }
}
