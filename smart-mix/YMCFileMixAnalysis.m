#import "YMCFileMixAnalysis.h"
#import "YMCOnsetEnvelope.h"
#import <AVFoundation/AVFoundation.h>

static NSString *const YMCFileMixDomain=@"com.ymcensure.smartmix";
static BOOL Fail(NSError **err,NSInteger code,NSString *message){
    if(err)*err=[NSError errorWithDomain:YMCFileMixDomain code:code userInfo:@{NSLocalizedDescriptionKey:message}];
    return NO;
}

BOOL YMCAnalyzeLocalMixFile(NSURL *url, BOOL tail, YMCFileMixAnalysis *out, NSError **error) {
    if(out)*out=(YMCFileMixAnalysis){0};
    if(!out||!url.isFileURL)return Fail(error,1,@"Smart Mix requires an explicitly selected local audio file.");
    NSNumber *regular=nil;
    if(![url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:error]||!regular.boolValue)
        return Fail(error,2,@"The selected file is not a readable regular file.");
    AVAudioFile *file=[[AVAudioFile alloc] initForReading:url commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:error];
    if(!file)return NO;
    return YMCAnalyzeOpenMixFile(file,tail,nil,out,error);
}

BOOL YMCAnalyzeOpenMixFile(AVAudioFile *file, BOOL tail, BOOL (^cancelled)(void), YMCFileMixAnalysis *out, NSError **error) {
    if(out)*out=(YMCFileMixAnalysis){0};
    if(!file||!out)return Fail(error,1,@"Missing opened local file or output");
    if(cancelled && cancelled())return Fail(error,9,@"Cancelled");
    AVAudioFormat *format=file.processingFormat;
    double hz=format.sampleRate,total=(double)file.length/hz;
    if(!isfinite(total)||total<=0||hz<8000||hz>192000||format.channelCount<1||format.channelCount>YMC_ONSET_MAX_CHANNELS)
        return Fail(error,3,@"Unsupported audio format or duration.");
    if(format.commonFormat!=AVAudioPCMFormatFloat32 || format.isInterleaved)
        return Fail(error,3,@"Expected planar Float32");
    out->duration=total;
    // At most twenty seconds per track; analyze the tail of A and head of B.
    if(total<5)return YES; // valid file, not enough evidence for beat matching
    AVAudioFramePosition count=MIN(file.length,(AVAudioFramePosition)floor(hz*20));
    AVAudioFramePosition start=tail? file.length-count:0;
    file.framePosition=start;
    if(file.framePosition!=start)return Fail(error,8,@"Analysis seek did not reach requested frame");
    AVAudioFramePosition position=start;
    AVAudioPCMBuffer *buffer=[[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:4096];
    if(!buffer)return Fail(error,4,@"Unable to allocate analysis buffer.");
    float envelope[20*YMC_ONSET_HZ+2];
    YMCOnsetExtractor extractor;
    if(!YMCOnsetInit(&extractor,hz,format.channelCount,envelope,sizeof(envelope)/sizeof(envelope[0])))
        return Fail(error,5,@"Unsupported analysis configuration.");
    while(count>0){
        if(cancelled && cancelled())return Fail(error,9,@"Cancelled");
        AVAudioFrameCount want=(AVAudioFrameCount)MIN(count,(AVAudioFramePosition)buffer.frameCapacity);
        if(![file readIntoBuffer:buffer frameCount:want error:error])return NO;
        if(!buffer.frameLength || buffer.frameLength>want)return Fail(error,8,@"Incomplete analysis window");
        position+=buffer.frameLength;
        if(file.framePosition!=position)return Fail(error,8,@"Analysis read position mismatch");
        if(!buffer.floatChannelData)return Fail(error,8,@"Float PCM data unavailable.");
        const float *planes[YMC_ONSET_MAX_CHANNELS];
        for(unsigned c=0;c<format.channelCount;c++)planes[c]=buffer.floatChannelData[c];
        if(!YMCOnsetFeed(&extractor,planes,buffer.frameLength))return Fail(error,6,@"Invalid audio analysis data.");
        count-=buffer.frameLength;
    }
    out->grid=YMCBeatGridEstimate(envelope,extractor.written,YMC_ONSET_HZ);
    if(out->grid.period>0){
        // Phase expressed in whole-file coordinates, not within the tail window.
        out->grid.phase=fmod((double)start/hz+out->grid.phase,out->grid.period);
    }
    return YES;
}

BOOL YMCPlanLocalMix(NSURL *outgoingURL, NSURL *incomingURL, YMCMixPlan *out, NSError **error) {
    if(!out)return Fail(error,7,@"Missing output plan.");
    *out=(YMCMixPlan){0,0,0,1,false};
    YMCFileMixAnalysis a,b;
    if(!YMCAnalyzeLocalMixFile(outgoingURL,YES,&a,error) || !YMCAnalyzeLocalMixFile(incomingURL,NO,&b,error))return NO;
    *out=YMCMixPlanForGrids(a.duration,b.duration,a.grid,b.grid);
    return YES;
}
