#import <AVFoundation/AVFoundation.h>
#import "../ios-tweak/YMCLocalMedia.h"

NS_ASSUME_NONNULL_BEGIN
// Read-only experimental queue snapshot. Explicitly imported local files only;
// arbitrary file URLs and streaming-service caches are not accepted. This does
// not establish an overlap path: AVQueuePlayer remains sequential.
@interface YMCNativeQueueCandidate : NSObject
@property(nonatomic,readonly) NSURL *outgoingURL;
@property(nonatomic,readonly) NSURL *incomingURL;
+ (nullable instancetype)snapshotQueue:(AVQueuePlayer *)queue store:(YMCLocalMediaStore *)store;
// Thread-safe store/file identity check; does not access the queue or any AVAsset.
- (BOOL)filesStillMatchStore:(YMCLocalMediaStore *)store;
- (BOOL)isCurrentForQueue:(AVQueuePlayer *)queue store:(YMCLocalMediaStore *)store;
@end

// Metadata-only provenance check. Never opens an asset, makes a network request,
// or changes a player. Caller must still verify audio/file eligibility before decode.
BOOL YMCQueueURLIsImported(NSURL *url,YMCLocalMediaStore *store);
NS_ASSUME_NONNULL_END
