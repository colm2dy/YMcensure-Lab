// SPDX-License-Identifier: MIT
#import <Foundation/Foundation.h>
#import "YMCAuraEQ.h"

// A private, temporary PCM copy. Keep the token alive during export or playback.
@interface YMCAuraRenderedFile : NSObject
@property(nonatomic, strong, readonly) NSURL *file;
@end

@interface YMCAuraRenderJob : NSObject
@property(atomic, getter=isCancelled) BOOL cancelled;
// Start once from the main thread. The completion always returns on main.
- (void)start:(NSURL *)localURL gains:(YMCAuraGains)gains
   completion:(void (^)(YMCAuraRenderedFile *result))completion;
@end
