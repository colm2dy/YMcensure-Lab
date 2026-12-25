#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import "YMCFileMixAnalysis.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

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
int main(void){@autoreleasepool{
    NSURL *dir=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    assert([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil]);
    NSURL *a=[dir URLByAppendingPathComponent:@"a.caf"],*b=[dir URLByAppendingPathComponent:@"b.caf"];
    assert(WriteImpulses(a,.5,.12,24.3)&&WriteImpulses(b,.52,.16,18));
    NSError *err=nil; YMCFileMixAnalysis x;
    assert(YMCAnalyzeLocalMixFile(a,YES,&x,&err));
    assert(fabs(x.duration-24.3)<.03&&fabs(x.grid.period-.5)<.012&&fabs(x.grid.phase-.12)<.035);
    YMCMixPlan p;assert(YMCPlanLocalMix(a,b,&p,&err));
    assert(p.beatAligned&&fabs(p.incomingRate-1.04)<.03&&p.outgoingStart+p.seconds<=x.duration);
    assert(!YMCAnalyzeLocalMixFile([NSURL URLWithString:@"https://example.invalid/audio"],NO,&x,&err));
    assert(err!=nil);
    [fm removeItemAtURL:dir error:nil];
    puts("PASS: actual AVAudioFile analysis of independent test impulses, tail phase, local-only safety and transition plan");
}}
