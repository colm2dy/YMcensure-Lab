#import "YMCLocalOverlap.h"
#import <math.h>
#import <string.h>

static AVAudioPCMBuffer *YMCFail(NSError **error, NSInteger code, NSString *message) {
    if (error) *error = [NSError errorWithDomain:@"YMC.LocalOverlap" code:code
        userInfo:@{NSLocalizedDescriptionKey:message}];
    return nil;
}
static BOOL YMCValidPCM(AVAudioPCMBuffer *b) {
    AVAudioFormat *f=b.format;
    if (!b || f.commonFormat!=AVAudioPCMFormatFloat32 || f.isInterleaved ||
        !isfinite(f.sampleRate) || f.sampleRate<32000 || f.sampleRate>96000 ||
        f.channelCount<1 || f.channelCount>2 || !b.floatChannelData ||
        !b.frameLength || b.frameLength>6*f.sampleRate) return NO;
    for (AVAudioChannelCount c=0;c<f.channelCount;c++) {
        const float *s=b.floatChannelData[c];
        for (AVAudioFrameCount i=0;i<b.frameLength;i++)
            if (!isfinite(s[i])||fabsf(s[i])>1.0f) return NO;
    }
    return YES;
}

static AVAudioPCMBuffer *YMCStretch(AVAudioPCMBuffer *in, AVAudioFrameCount count,
                                   double rate, YMCMixCancelled cancelled, NSError **error) {
    AVAudioFormat *format=in.format;
    AVAudioEngine *engine=[AVAudioEngine new];
    AVAudioPlayerNode *node=[AVAudioPlayerNode new];
    AVAudioUnitTimePitch *pitch=[AVAudioUnitTimePitch new];
    pitch.rate=(float)rate;
    pitch.pitch=0; // cents; preserve pitch rather than resampling the input
    [engine attachNode:node]; [engine attachNode:pitch];
    [engine connect:node to:pitch format:format];
    [engine connect:pitch to:engine.mainMixerNode format:format];
    const AVAudioFrameCount quantum=1024;
    if (![engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline
                                    format:format maximumFrameCount:quantum error:error]) return nil;
    AVAudioPCMBuffer *result=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:count];
    AVAudioPCMBuffer *chunk=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:quantum];
    if (!result || !chunk) return YMCFail(error,3,@"Cannot allocate overlap buffers");
    result.frameLength=count;
    [node scheduleBuffer:in atTime:nil options:0 completionHandler:nil];
    if (![engine startAndReturnError:error]) return nil;
    [node play];
    AVAudioFrameCount written=0;
    unsigned stalls=0;
    BOOL failed=NO;
    while (written<count) {
        if (cancelled && cancelled()) { YMCFail(error,2,@"Cancelled"); failed=YES; break; }
        AVAudioFrameCount request=MIN(quantum,count-written);
        chunk.frameLength=0;
        AVAudioEngineManualRenderingStatus status=[engine renderOffline:request toBuffer:chunk error:error];
        if (status==AVAudioEngineManualRenderingStatusError) { failed=YES; break; }
        if (chunk.frameLength>request) { YMCFail(error,4,@"Unexpected render length"); failed=YES; break; }
        if (!chunk.frameLength) {
            if (++stalls>16) { YMCFail(error,4,@"Offline renderer stalled"); failed=YES; break; }
            continue;
        }
        stalls=0;
        for (AVAudioChannelCount c=0;c<format.channelCount;c++)
            memcpy(result.floatChannelData[c]+written,chunk.floatChannelData[c],
                   sizeof(float)*chunk.frameLength);
        written+=chunk.frameLength;
    }
    [node stop]; [engine stop]; [engine disableManualRenderingMode];
    return failed?nil:result;
}

AVAudioPCMBuffer *YMCRenderLocalOverlap(AVAudioPCMBuffer *outgoing, AVAudioPCMBuffer *incoming,
                                        YMCMixPlan plan, YMCMixCancelled cancelled, NSError **error) {
    if (error) *error=nil;
    if (cancelled && cancelled()) return YMCFail(error,2,@"Cancelled");
    if (!YMCValidPCM(outgoing)||!YMCValidPCM(incoming)||
        ![outgoing.format isEqual:incoming.format]||
        !isfinite(plan.seconds)||plan.seconds<0.25||plan.seconds>4.0||
        !isfinite(plan.incomingRate)||plan.incomingRate<.92||plan.incomingRate>1.08||
        (!plan.beatAligned && fabs(plan.incomingRate-1)>1e-8))
        return YMCFail(error,1,@"Unsupported format or overlap plan");
    double hz=outgoing.format.sampleRate;
    AVAudioFrameCount frames=(AVAudioFrameCount)llround(plan.seconds*hz);
    BOOL stretch=fabs(plan.incomingRate-1)>1e-8;
    // Time-pitch requires lookahead: never silently pad or extrapolate a too-short source.
    double needed=ceil(frames*plan.incomingRate)+(stretch?ceil(.5*hz):0);
    if (outgoing.frameLength<frames||incoming.frameLength<needed)
        return YMCFail(error,1,@"Not enough source frames for overlap");
    AVAudioPCMBuffer *adjusted=stretch?YMCStretch(incoming,frames,plan.incomingRate,cancelled,error):incoming;
    if (!adjusted) return nil;
    AVAudioPCMBuffer *result=[[AVAudioPCMBuffer alloc] initWithPCMFormat:outgoing.format frameCapacity:frames];
    if (!result) return YMCFail(error,3,@"Cannot allocate mixed buffer");
    result.frameLength=frames;
    AVAudioChannelCount channels=outgoing.format.channelCount;
    // A time-pitch unit can overshoot normalized input. Apply a single incoming
    // gain trim, only when needed, to avoid clipping/distorting the overlap.
    double peak=1;
    for (AVAudioChannelCount c=0;c<channels;c++) for (AVAudioFrameCount i=0;i<frames;i++) {
        float s=adjusted.floatChannelData[c][i];
        if (!isfinite(s)) return YMCFail(error,4,@"Invalid rendered PCM");
        peak=fmax(peak,fabs(s));
    }
    for (AVAudioFrameCount i=0;i<frames;i++) {
        if (!(i%1024) && cancelled && cancelled()) return YMCFail(error,2,@"Cancelled");
        YMCMixGains g=YMCMixGainsAt((double)i/(frames-1));
        for (AVAudioChannelCount c=0;c<channels;c++)
            result.floatChannelData[c][i]=(float)(g.outgoing*outgoing.floatChannelData[c][i]+
                 g.incoming*adjusted.floatChannelData[c][i]/peak);
    }
    return result;
}
