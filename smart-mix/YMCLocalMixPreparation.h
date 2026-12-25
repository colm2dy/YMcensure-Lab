#import "YMCNativeQueueCandidate.h"
#import "YMCLocalOverlap.h"
#import "YMCTransitionTimeline.h"

NS_ASSUME_NONNULL_BEGIN
// Lab entry point only. No output file, session, host queue mutation, or playback.
// Call on main. At most one job is admitted. Completion runs once, on main.
// Cancel the token on pause/seek/etc; immediate queue/file identity is also
// revalidated on delivery. A buffer is not permission to substitute a player item.
@interface YMCLocalMixTicket : NSObject
- (void)cancel;
@end
typedef void (^YMCPreparedLocalMix)(AVAudioPCMBuffer * _Nullable buffer, YMCMixPlan plan,
                                    YMCTransitionTimeline timeline, NSError * _Nullable error);
YMCLocalMixTicket *YMCPrepareImportedQueueOverlap(AVQueuePlayer *queue, YMCLocalMediaStore *store,
                                                  YMCPreparedLocalMix completion);
NS_ASSUME_NONNULL_END
