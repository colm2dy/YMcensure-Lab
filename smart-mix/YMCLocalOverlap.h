#import <AVFoundation/AVFoundation.h>
#import "YMCSmartMixPlan.h"
#import "YMCMixAlignment.h"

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
// Guarded offline experiment: for tempo-changed beat plans, measure the real
// rendered onset envelope, compensate a trustworthy positive delay, and recheck.
// Return nil rather than guessing when confidence/length/latency is inadequate.
// The caller should keep normal playback or choose an ordinary no-tempo crossfade.
AVAudioPCMBuffer * _Nullable YMCRenderVerifiedLocalOverlap(
    AVAudioPCMBuffer *outgoing, AVAudioPCMBuffer *incoming, YMCMixPlan plan,
    YMCMixCancelled _Nullable cancelled, YMCMixAlignment * _Nullable measured, NSError **error);
NS_ASSUME_NONNULL_END
