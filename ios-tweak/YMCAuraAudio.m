// SPDX-License-Identifier: MIT
#import "YMCAuraAudio.h"
#import "YMCAuraArtwork.h"
#import <AVFoundation/AVFoundation.h>

@interface YMCAuraRenderedFile ()
@property(nonatomic, strong) NSURL *folder;
@property(nonatomic, strong, readwrite) NSURL *file;
@end

@implementation YMCAuraRenderedFile
- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSURL *temp = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSURL *dir = [temp URLByAppendingPathComponent:
        [@"ymc-eq-" stringByAppendingString:NSUUID.UUID.UUIDString] isDirectory:YES];
    if (![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:NO
              attributes:@{NSFileProtectionKey:NSFileProtectionComplete} error:NULL]) return nil;
    _folder = dir;
    _file = [dir URLByAppendingPathComponent:@"YMcensure-EQ.wav" isDirectory:NO];
    return self;
}
- (void)dealloc {
    // Only the UUID directory successfully created by this token can be removed.
    if (_folder) [NSFileManager.defaultManager removeItemAtURL:_folder error:NULL];
}
@end

@implementation YMCAuraRenderJob
- (BOOL)scan:(AVAudioFile *)input into:(AVAudioFile *)output gains:(YMCAuraGains)gains
        trim:(double)trim peak:(double *)peak {
    AVAudioFormat *format = input.processingFormat;
    AVAudioFramePosition remaining = input.length;
    YMCAuraEQ eq;
    if (format.commonFormat != AVAudioPCMFormatFloat32 || format.isInterleaved ||
        !YMCAuraAudioAllowed(format.sampleRate, format.channelCount, remaining) ||
        !YMCAuraEQInit(&eq, format.sampleRate, format.channelCount, gains)) return NO;
    AVAudioPCMBuffer *pcm = [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:YMCAuraBlock];
    if (!pcm) return NO;
    while (remaining > 0) {
        @autoreleasepool {
            if (self.cancelled) return NO;
            AVAudioFrameCount ask = (AVAudioFrameCount)MIN(remaining, (AVAudioFramePosition)YMCAuraBlock);
            if (![input readIntoBuffer:pcm frameCount:ask error:NULL] ||
                !pcm.frameLength || pcm.frameLength > ask ||
                !YMCAuraEQProcess(&eq, pcm.floatChannelData, pcm.frameLength, trim)) return NO;
            if (output && (eq.peak > .986 || ![output writeFromBuffer:pcm error:NULL])) return NO;
            remaining -= pcm.frameLength;
        }
    }
    *peak = eq.peak;
    return !self.cancelled;
}
- (BOOL)render:(NSURL *)source to:(NSURL *)destination gains:(YMCAuraGains)gains {
    AVAudioFile *input = [[AVAudioFile alloc] initForReading:source commonFormat:AVAudioPCMFormatFloat32
                                                interleaved:NO error:NULL];
    double peak = 0;
    if (!input || ![self scan:input into:nil gains:gains trim:1 peak:&peak]) return NO;
    AVAudioFormat *format = input.processingFormat;
    AVAudioFramePosition frames = input.length;
    NSDictionary *settings = @{AVFormatIDKey:@(kAudioFormatLinearPCM),
        AVSampleRateKey:@(format.sampleRate), AVNumberOfChannelsKey:@(format.channelCount),
        AVLinearPCMBitDepthKey:@16, AVLinearPCMIsFloatKey:@NO, AVLinearPCMIsBigEndianKey:@NO};
    // Reopen for identical decoder state, including codecs with leading padding.
    @autoreleasepool {
        AVAudioFile *again = [[AVAudioFile alloc] initForReading:source commonFormat:AVAudioPCMFormatFloat32
                                                     interleaved:NO error:NULL];
        if (!again || again.length != frames || ![again.processingFormat isEqual:format]) return NO;
        AVAudioFile *output = [[AVAudioFile alloc] initForWriting:destination settings:settings
                                                     commonFormat:AVAudioPCMFormatFloat32 interleaved:NO error:NULL];
        if (!output || ![self scan:again into:output gains:gains trim:YMCAuraHeadroom(peak) peak:&peak]) return NO;
        // AVAudioFile finalizes the header when released, before verification.
        output = nil;
    }
    AVAudioFile *check = [[AVAudioFile alloc] initForReading:destination error:NULL];
    return !self.cancelled && check && check.length == frames &&
        check.processingFormat.sampleRate == format.sampleRate &&
        check.processingFormat.channelCount == format.channelCount;
}
- (void)start:(NSURL *)localURL gains:(YMCAuraGains)gains
   completion:(void (^)(YMCAuraRenderedFile *))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            __block YMCAuraRenderedFile *result = nil;
            BOOL ok = !self.cancelled && YMCAuraReadLocal(localURL, YMCAuraMaxAudioBytes,
                ^BOOL(NSURL *item, __unused NSUInteger bytes) {
                    NSSet *types = [NSSet setWithObjects:@"wav", @"wave", @"aif", @"aiff", @"aifc",
                                    @"caf", @"m4a", @"mp3", @"flac", @"aac", nil];
                    if (self.cancelled || ![types containsObject:item.pathExtension.lowercaseString]) return NO;
                    result = [YMCAuraRenderedFile new];
                    return result && [self render:item to:result.file gains:gains];
                });
            if (!ok) result = nil;
            dispatch_async(dispatch_get_main_queue(), ^{ completion(self.cancelled ? nil : result); });
        }
    });
}
@end
