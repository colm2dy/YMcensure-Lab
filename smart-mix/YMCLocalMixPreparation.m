#import "YMCLocalMixPreparation.h"
#import "YMCFileMixAnalysis.h"
#import <string.h>

@interface YMCLocalMixTicket ()
@property(atomic, getter=isCancelled) BOOL cancelled;
@end
@implementation YMCLocalMixTicket
- (void)cancel { self.cancelled=YES; }
@end

static NSError *Problem(NSInteger code, NSString *text) {
    return [NSError errorWithDomain:@"YMC.LocalPreparation" code:code userInfo:@{NSLocalizedDescriptionKey:text}];
}

static BOOL AllowedFormat(AVAudioFile *file) {
    AVAudioFormat *f=file.processingFormat;
    return file && file.length>0 && f.commonFormat==AVAudioPCMFormatFloat32 && !f.isInterleaved &&
        isfinite(f.sampleRate) && f.sampleRate>=32000 && f.sampleRate<=96000 &&
        f.channelCount>=1 && f.channelCount<=2;
}

static AVAudioPCMBuffer *Slice(AVAudioFile *file, double start, AVAudioFrameCount count,
                                YMCMixCancelled stop, NSError **error) {
    double sr=file.processingFormat.sampleRate;
    double pos=start*sr;
    // Conservative upper bound before llround: no unstable frame offsets for pathological headers.
    if(!isfinite(pos)||pos<0||pos>0x1p52||count==0||count>6*sr) {
        *error=Problem(4,@"Invalid slice geometry");return nil;
    }
    AVAudioFramePosition first=llround(pos);
    if(first>file.length || count>file.length-first) {
        *error=Problem(4,@"Slice or lookahead exceeds source");return nil;
    }
    file.framePosition=first;
    if(file.framePosition!=first){*error=Problem(4,@"Slice seek did not reach requested frame");return nil;}
    AVAudioPCMBuffer *dst=[[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:count];
    AVAudioPCMBuffer *tmp=[[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:MIN(count,4096u)];
    if(!dst.floatChannelData||!tmp.floatChannelData){*error=Problem(4,@"Cannot allocate local slice");return nil;}
    dst.frameLength=count;
    for(AVAudioFrameCount n=0;n<count;) {
        if(stop()){*error=Problem(2,@"Cancelled");return nil;}
        AVAudioFrameCount want=MIN(count-n,tmp.frameCapacity);
        if(![file readIntoBuffer:tmp frameCount:want error:error])return nil;
        AVAudioFrameCount got=tmp.frameLength;
        if(!got||got>want||file.framePosition!=first+n+got){*error=Problem(4,@"Incomplete slice");return nil;}
        for(unsigned c=0;c<file.processingFormat.channelCount;c++)
            memcpy(dst.floatChannelData[c]+n,tmp.floatChannelData[c],sizeof(float)*got);
        n+=got;
    }
    return dst;
}

static AVAudioPCMBuffer *Prepare(YMCNativeQueueCandidate *pair, YMCLocalMediaStore *store,
                                  YMCLocalMixTicket *ticket, YMCMixPlan *plan, NSError **err) {
    YMCMixCancelled stop=^BOOL{ return ticket.isCancelled; };
    if(stop()){*err=Problem(2,@"Cancelled");return nil;}
    if(![pair filesStillMatchStore:store]){*err=Problem(3,@"Imported pair changed");return nil;}
    // Only the two exact private copies approved by the snapshot can reach this point.
    for(NSURL *url in @[pair.outgoingURL,pair.incomingURL]){
        if([AVURLAsset URLAssetWithURL:url options:nil].hasProtectedContent){
            *err=Problem(4,@"Protected local asset is ineligible");return nil;
        }
    }
    AVAudioFile *a=[[AVAudioFile alloc] initForReading:pair.outgoingURL commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:err];
    if(!a||stop())return nil;
    AVAudioFile *b=[[AVAudioFile alloc] initForReading:pair.incomingURL commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:err];
    if(!b)return nil;
    if(!AllowedFormat(a)||!AllowedFormat(b)||![a.processingFormat isEqual:b.processingFormat]) {
        *err=Problem(4,@"Unmatched or unsupported local formats");return nil;
    }
    if(![pair filesStillMatchStore:store]){*err=Problem(3,@"Imported pair changed");return nil;}
    YMCFileMixAnalysis left,right;
    if(!YMCAnalyzeOpenMixFile(a,YES,stop,&left,err)||!YMCAnalyzeOpenMixFile(b,NO,stop,&right,err))return nil;
    *plan=YMCMixPlanForGrids(left.duration,right.duration,left.grid,right.grid);
    if(plan->seconds<.25||plan->seconds>4||!isfinite(plan->seconds)){
        *err=Problem(4,@"No bounded local transition");return nil;
    }
    double sr=a.processingFormat.sampleRate;
    AVAudioFrameCount frames=(AVAudioFrameCount)llround(sr*plan->seconds);
    BOOL stretch=fabs(plan->incomingRate-1)>1e-8;
    AVAudioFrameCount needed=(AVAudioFrameCount)(ceil(frames*plan->incomingRate)+(stretch?ceil(.5*sr):0));
    AVAudioPCMBuffer *out=Slice(a,plan->outgoingStart,frames,stop,err);
    if(!out)return nil;
    AVAudioPCMBuffer *in=Slice(b,plan->incomingStart,needed,stop,err);
    if(!in)return nil;
    return YMCRenderVerifiedLocalOverlap(out,in,*plan,stop,NULL,err);
}

YMCLocalMixTicket *YMCPrepareImportedQueueOverlap(AVQueuePlayer *queue,YMCLocalMediaStore *store,
                                                  YMCPreparedLocalMix completion) {
    YMCLocalMixTicket *ticket=[YMCLocalMixTicket new];
    // Main-thread-owned admission flag; no unbounded queue of audio buffers/jobs.
    static BOOL occupied=NO;
    YMCNativeQueueCandidate *pair=nil;
    @try {
        if(NSThread.isMainThread && !occupied)pair=[YMCNativeQueueCandidate snapshotQueue:queue store:store];
    } @catch (NSException *exception) {
        pair=nil;
    }
    if(!pair){
        NSError *why=Problem(1,@"Missing eligible pair, busy, or not on main");
        dispatch_async(dispatch_get_main_queue(),^{ completion(nil,(YMCMixPlan){0},why); });
        return ticket;
    }
    occupied=YES;
    __weak AVQueuePlayer *weakQueue=queue;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{ @autoreleasepool {
        NSError *err=nil;
        YMCMixPlan plan={0};
        AVAudioPCMBuffer *pcm=nil;
        @try {
            pcm=Prepare(pair,store,ticket,&plan,&err);
        } @catch (NSException *exception) {
            err=Problem(4,@"Offline decoder or renderer raised an exception");
            pcm=nil;
        }
        dispatch_async(dispatch_get_main_queue(),^{
            occupied=NO;
            NSError *why=err;
            if(ticket.isCancelled)why=Problem(2,@"Cancelled");
            else {
                @try {
                    if(![pair isCurrentForQueue:weakQueue store:store])
                        why=Problem(3,@"Queue or imported source changed");
                    else if(!pcm && !why)why=Problem(4,@"Offline preparation failed");
                } @catch (NSException *exception) {
                    why=Problem(3,@"Queue identity could not be revalidated");
                }
            }
            completion(why?nil:pcm,why?(YMCMixPlan){0}:plan,why);
        });
    }});
    return ticket;
}
