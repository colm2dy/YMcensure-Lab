// SPDX-License-Identifier: MIT
#import <UIKit/UIKit.h>
#import "YMCAuraCore.h"

// Attach inside a clipped container. Only the image moves, never touch targets.
@interface YMCAuraCoverView : UIImageView
@property(nonatomic) BOOL motionEnabled;
@property(nonatomic) BOOL presentationActive;
@property(nonatomic, readonly) BOOL moving;
@end

UIColor *YMCAuraColor(YMCAuraRGB rgb);
YMCAuraPalette YMCAuraColors(UIImage *image);

// Uses a security-scoped URL from an explicit Files selection or the local
// media store. The synchronous reader runs on the caller's background queue.
BOOL YMCAuraReadLocal(NSURL *url, NSUInteger limit, BOOL (^reader)(NSURL *, NSUInteger));

extern NSNotificationName const YMCAuraLookChanged;
@interface YMCAuraLook : NSObject
+ (instancetype)shared;
@property(nonatomic, strong, readonly) UIImage *image;
@property(nonatomic, readonly) YMCAuraPalette palette;
@property(nonatomic, readonly) BOOL busy;
@property(nonatomic, copy, readonly) NSString *status;
@property(nonatomic) BOOL motion;
@property(nonatomic) BOOL colors;
- (void)restore;
- (void)choose:(NSURL *)url;
- (void)remove;
@end
