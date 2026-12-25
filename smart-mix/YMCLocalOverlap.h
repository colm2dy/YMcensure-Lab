#import <AVFoundation/AVFoundation.h>
#import "YMCSmartMixPlan.h"

NS_ASSUME_NONNULL_BEGIN
// Experimental OFFLINE renderer. The caller pre-slices two explicitly authorized
// local PCM segments at plan.outgoingStart/incomingStart. No playback, URL, session,
// network, or host hooks. Both buffers must have identical normalized Float32 PCM
// format; mono/stereo 32–96 kHz. Incoming may include up to 0.5s of lookahead.
// This does not yet compensate time-pitch latency or verify beat onset alignment.
typedef BOOL (^YMCMixCancelled)(void);
AVAudioPCMBuffer * _Nullable YMCRenderLocalOverlap(
    AVAudioPCMBuffer *outgoing, AVAudioPCMBuffer *incoming, YMCMixPlan plan,
    YMCMixCancelled _Nullable cancelled, NSError **error);
NS_ASSUME_NONNULL_END
