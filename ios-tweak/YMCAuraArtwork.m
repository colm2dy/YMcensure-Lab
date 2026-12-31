// SPDX-License-Identifier: MIT
// Aura for Spotify
// Copyright © 2026 fuckmmw
// Original source https://github.com/fuckmmw-afk/aura-spotify
// Independent implementation for user-owned still images in YMcensure.
#import "YMCAuraArtwork.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const MotionKey = @"ymc.cover.motion.v1";
static NSString *const ColorKey = @"ymc.cover.colors.v1";
static NSString *const ZoomKey = @"ymc.cover.breathe";
NSNotificationName const YMCAuraLookChanged = @"ymc.cover.changed.v1";

@implementation YMCAuraCoverView
- (BOOL)moving { return [self.layer animationForKey:ZoomKey] != nil; }
- (void)refreshMotion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshMotion]; });
        return;
    }
    UIWindowScene *scene = self.window.windowScene;
    BOOL visible = self.window && !self.window.hidden && !self.hidden && self.alpha > 0;
    for (UIView *parent = self.superview; visible && parent; parent = parent.superview)
        visible = !parent.hidden && parent.alpha > 0;
    NSProcessInfo *process = NSProcessInfo.processInfo;
    YMCAuraMotionState state = {
        .consent = self.motionEnabled, .hasArtwork = self.image != nil, .visible = visible,
        .foreground = scene && scene.activationState == UISceneActivationStateForegroundActive,
        .active = self.presentationActive, .reduceMotion = UIAccessibilityIsReduceMotionEnabled(),
        .lowPower = process.lowPowerModeEnabled,
        .seriousThermalState = process.thermalState >= NSProcessInfoThermalStateSerious
    };
    if (!YMCAuraShouldMove(state)) {
        if (self.moving) [self.layer removeAnimationForKey:ZoomKey];
        return;
    }
    if (self.moving) return;
    CABasicAnimation *zoom = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    zoom.fromValue = @1.0; zoom.toValue = @1.085;
    zoom.duration = 9.5; zoom.autoreverses = YES; zoom.repeatCount = HUGE_VALF;
    zoom.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [self.layer addAnimation:zoom forKey:ZoomKey];
}
- (void)policyChanged:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self policyChanged:note]; });
        return;
    }
    if ([note.object isKindOfClass:UIScene.class] && note.object != self.window.windowScene) return;
    if ([note.name isEqual:UISceneWillDeactivateNotification] ||
        [note.name isEqual:UIApplicationWillResignActiveNotification]) {
        [self.layer removeAnimationForKey:ZoomKey];
        return;
    }
    [self refreshMotion];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    NSArray *names = @[UIAccessibilityReduceMotionStatusDidChangeNotification,
                       NSProcessInfoPowerStateDidChangeNotification,
                       NSProcessInfoThermalStateDidChangeNotification,
                       UISceneDidActivateNotification, UISceneWillDeactivateNotification,
                       UIApplicationDidBecomeActiveNotification, UIApplicationWillResignActiveNotification];
    for (NSNotificationName name in names) {
        [nc removeObserver:self name:name object:nil];
        if (self.window) [nc addObserver:self selector:@selector(policyChanged:) name:name object:nil];
    }
    [self refreshMotion];
}
- (void)setImage:(UIImage *)image {
    if (image == self.image) return;
    [self.layer removeAnimationForKey:ZoomKey];
    [super setImage:image];
    [self refreshMotion];
}
- (void)setMotionEnabled:(BOOL)enabled {
    if (_motionEnabled == enabled) return;
    _motionEnabled = enabled;
    [self refreshMotion];
}
- (void)setPresentationActive:(BOOL)active {
    if (_presentationActive == active) return;
    _presentationActive = active;
    [self refreshMotion];
}
@end

UIColor *YMCAuraColor(YMCAuraRGB rgb) {
    return [UIColor colorWithRed:rgb.r green:rgb.g blue:rgb.b alpha:1];
}

static CGContextRef AuraBitmap(void *bytes, size_t width, size_t height) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!space) return NULL;
    CGContextRef ctx = CGBitmapContextCreate(bytes, width, height, 8, width * 4, space,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast | (CGBitmapInfo)kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    return ctx;
}

YMCAuraPalette YMCAuraColors(UIImage *image) {
    if (!image.CGImage) return YMCAuraGold();
    uint8_t bytes[YMCAuraSampleSide * YMCAuraSampleSide * 4] = {0};
    CGContextRef ctx = AuraBitmap(bytes, YMCAuraSampleSide, YMCAuraSampleSide);
    if (!ctx) return YMCAuraGold();
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0, 0, YMCAuraSampleSide, YMCAuraSampleSide), image.CGImage);
    CGContextRelease(ctx);
    return YMCAuraSample(bytes, YMCAuraSampleSide * YMCAuraSampleSide);
}

BOOL YMCAuraReadLocal(NSURL *url, NSUInteger limit, BOOL (^reader)(NSURL *, NSUInteger)) {
    if (!url.isFileURL || !reader) return NO;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    __block BOOL ok = NO;
    NSError *error = nil;
    @try {
        NSFileCoordinator *coordinator = [[NSFileCoordinator alloc] initWithFilePresenter:nil];
        [coordinator coordinateReadingItemAtURL:url options:NSFileCoordinatorReadingWithoutChanges
            error:&error byAccessor:^(NSURL *item) {
                if (!item.isFileURL) return;
                NSDictionary *v = [item resourceValuesForKeys:@[NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey,
                                                                 NSURLFileSizeKey] error:NULL];
                NSNumber *bytes = v[NSURLFileSizeKey];
                if (![v[NSURLIsRegularFileKey] boolValue] || !v[NSURLIsSymbolicLinkKey] ||
                    [v[NSURLIsSymbolicLinkKey] boolValue] || !bytes.unsignedLongLongValue ||
                    bytes.unsignedLongLongValue > limit) return;
                ok = reader(item, bytes.unsignedIntegerValue);
            }];
    } @finally {
        if (scoped) [url stopAccessingSecurityScopedResource];
    }
    return ok && !error;
}

// Decode only an allow-listed still image. Re-draw into a new sRGB bitmap, so
// the stored PNG carries no filename, original EXIF, location or auxiliary images.
static UIImage *AuraThumbnail(NSURL *url, NSUInteger size) {
    NSDictionary *flags = @{(__bridge NSString *)kCGImageSourceShouldCache:@NO};
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, (__bridge CFDictionaryRef)flags);
    if (!src) return nil;
    NSString *type = (__bridge NSString *)CGImageSourceGetType(src);
    BOOL allowed = [type isEqual:UTTypeJPEG.identifier] || [type isEqual:UTTypePNG.identifier] ||
                   [type isEqual:UTTypeHEIC.identifier];
    if (!allowed || CGImageSourceGetCount(src) != 1) { CFRelease(src); return nil; }
    NSDictionary *props = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
    if (!YMCAuraAcceptImage(size, [props[(__bridge NSString *)kCGImagePropertyPixelWidth] doubleValue],
                            [props[(__bridge NSString *)kCGImagePropertyPixelHeight] doubleValue])) {
        CFRelease(src); return nil;
    }
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                               (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES,
                               (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@(YMCAuraMaxThumbnail),
                               (__bridge NSString *)kCGImageSourceShouldCacheImmediately:@YES};
    CGImageRef thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)options);
    CFRelease(src);
    if (!thumb) return nil;
    size_t w = CGImageGetWidth(thumb), h = CGImageGetHeight(thumb);
    CGContextRef ctx = w && h && w <= YMCAuraMaxThumbnail && h <= YMCAuraMaxThumbnail ?
                       AuraBitmap(NULL, w, h) : NULL;
    if (!ctx) { CGImageRelease(thumb); return nil; }
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), thumb);
    CGImageRelease(thumb);
    CGImageRef clean = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    UIImage *result = clean ? [UIImage imageWithCGImage:clean] : nil;
    if (clean) CGImageRelease(clean);
    return result;
}

static NSURL *AuraCache(BOOL create) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *base = [fm URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask
                     appropriateForURL:nil create:create error:NULL];
    NSURL *dir = [base URLByAppendingPathComponent:@"YMCAura-v1" isDirectory:YES];
    if (!dir) return nil;
    if (create && ![fm createDirectoryAtURL:dir withIntermediateDirectories:YES
                                 attributes:@{NSFileProtectionKey:NSFileProtectionComplete} error:NULL]) return nil;
    NSNumber *link = nil;
    if (![dir getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:NULL] || link.boolValue) return nil;
    if (create && ![dir setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:NULL]) return nil;
    return [dir URLByAppendingPathComponent:@"cover.png" isDirectory:NO];
}

@interface YMCAuraLook ()
@property(nonatomic, strong, readwrite) UIImage *image;
@property(nonatomic, readwrite) YMCAuraPalette palette;
@property(nonatomic, readwrite) BOOL busy;
@property(nonatomic, copy, readwrite) NSString *status;
@property(nonatomic) BOOL restored;
@end

@implementation YMCAuraLook
+ (instancetype)shared {
    static YMCAuraLook *look;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        look = [YMCAuraLook new];
        look.palette = YMCAuraGold();
        look.status = @"Выбери своё изображение из «Файлов».";
    });
    return look;
}
- (void)notify {
    [NSNotificationCenter.defaultCenter postNotificationName:YMCAuraLookChanged object:self];
}
- (BOOL)motion { return [NSUserDefaults.standardUserDefaults boolForKey:MotionKey]; }
- (void)setMotion:(BOOL)enabled {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:MotionKey];
    [self notify];
}
- (BOOL)colors {
    NSNumber *value = [NSUserDefaults.standardUserDefaults objectForKey:ColorKey];
    return ![value isKindOfClass:NSNumber.class] || value.boolValue;
}
- (void)setColors:(BOOL)enabled {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:ColorKey];
    [self notify];
}
- (void)loadURL:(NSURL *)selection removing:(BOOL)remove {
    if (self.busy) return;
    self.busy = YES;
    self.status = remove ? @"Убираю миниатюру…" : @"Проверяю изображение…";
    [self notify];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSURL *cache = AuraCache(selection != nil);
            BOOL exists = cache && [NSFileManager.defaultManager fileExistsAtPath:cache.path];
            __block UIImage *image = nil;
            BOOL ok = NO;
            if (remove) {
                NSNumber *regular = nil, *link = nil;
                BOOL ownFile = [cache getResourceValue:&regular forKey:NSURLIsRegularFileKey error:NULL] &&
                               [cache getResourceValue:&link forKey:NSURLIsSymbolicLinkKey error:NULL] &&
                               regular.boolValue && !link.boolValue;
                ok = cache && (!exists || (ownFile && [NSFileManager.defaultManager removeItemAtURL:cache error:NULL]));
            } else if (!selection && !exists) {
                ok = YES;
            } else if (cache) {
                ok = YMCAuraReadLocal(selection ?: cache, YMCAuraMaxImageBytes, ^BOOL(NSURL *item, NSUInteger size) {
                    image = AuraThumbnail(item, size);
                    return image != nil;
                });
                if (ok && selection) {
                    NSData *png = UIImagePNGRepresentation(image);
                    ok = png.length && [png writeToURL:cache
                        options:NSDataWritingAtomic | NSDataWritingFileProtectionComplete error:NULL];
                }
            }
            YMCAuraPalette palette = YMCAuraColors(image);
            dispatch_async(dispatch_get_main_queue(), ^{
                self.busy = NO;
                self.restored = ok || self.image != nil;
                if (ok) { self.image = image; self.palette = palette; }
                if (!ok) self.status = remove ? @"Не удалось убрать миниатюру. Попробуй ещё раз." :
                    @"Не удалось открыть или сохранить обложку. Проверь формат, размер и доступ к файлу.";
                else if (!image) self.status = @"Выбери своё изображение из «Файлов».";
                else self.status = palette.chromatic ? @"Обложка сохранена на устройстве." :
                    @"Обложка сохранена. Для нейтрального изображения выбран золотой акцент.";
                [self notify];
            });
        }
    });
}
- (void)restore { if (!self.restored) [self loadURL:nil removing:NO]; }
- (void)choose:(NSURL *)url { if (url.isFileURL) [self loadURL:url removing:NO]; }
- (void)remove { if (self.image) [self loadURL:nil removing:YES]; }
@end
