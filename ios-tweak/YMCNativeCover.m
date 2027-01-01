#import "YMCNativeCover.h"
#import "YMCNativeCoverCore.h"
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <CoreGraphics/CoreGraphics.h>
#include <string.h>

static NSString *const Pref=@"ymc_native_cover_motion";
static __weak UIView *ScopedRoot;
static __weak CALayer *HostLayer;
static CALayer *Overlay,*Moving;
static id HostContents;
static CGRect MountedBounds;
static MPMediaItemArtwork *Artwork;
static YMCCoverSample Sample;
static BOOL SampleReady;
static CFTimeInterval LastScan,LastSampleAttempt;
static NSUInteger Unmatched;
static NSUInteger Scans,ImageCandidates,Matches,Mounts;
static NSString *Reason=@"no-player";
#ifdef YMC_GLASS_TESTING
static NSDictionary *FixtureMetadata;
static NSInteger FixtureReduceMotion=-1;
void YMCNativeCoverTestMetadata(NSDictionary *info){FixtureMetadata=[info copy];}
void YMCNativeCoverTestReduceMotion(BOOL reduced){FixtureReduceMotion=reduced?1:0;}
BOOL YMCNativeCoverTestMountedOn(CALayer *layer){return Overlay&&HostLayer==layer&&Overlay.superlayer==layer&&[Moving animationForKey:@"ymc.cover.motion"]!=nil;}
#endif

BOOL YMCNativeCoverEnabled(void){
    id val=[NSUserDefaults.standardUserDefaults objectForKey:Pref];
    return val?[val boolValue]:YES; // automatic after installation
}
static void Remove(void){
    [Moving removeAllAnimations];[Overlay removeAllAnimations];[Overlay removeFromSuperlayer];
    Overlay=nil;Moving=nil;HostLayer=nil;HostContents=nil;MountedBounds=CGRectZero;
}
void YMCNativeCoverStop(void){
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{YMCNativeCoverStop();});return;}
    Remove();ScopedRoot=nil;Artwork=nil;SampleReady=NO;LastScan=LastSampleAttempt=0;Unmatched=0;Reason=@"inactive";
}
void YMCSetNativeCoverEnabled(BOOL enabled){
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:Pref];
    if(!enabled)YMCNativeCoverStop();
}
NSString *YMCNativeCoverDiagnostics(void){
    return [NSString stringWithFormat:@"Штатная обложка · %@ · %@ · проходов %lu · кандидатов %lu · совпадений %lu · установок %lu",
            YMCNativeCoverEnabled()?@"авто":@"выкл.",Reason,(unsigned long)Scans,(unsigned long)ImageCandidates,(unsigned long)Matches,(unsigned long)Mounts];
}
static void Count(NSUInteger *n){if(*n<999999)(*n)++;}
static YMCCoverRect YMCCoverRectFromCGRect(CGRect r){return (YMCCoverRect){r.origin.x,r.origin.y,r.size.width,r.size.height};}
static BOOL RootVisible(UIView *root){
    UIWindow *w=root.window;
    if(!root||!w||!w.isKeyWindow||w.windowLevel!=UIWindowLevelNormal||
       w.windowScene.activationState!=UISceneActivationStateForegroundActive)return NO;
    UIView *a=root;NSUInteger depth=0;
    for(;a&&depth<32;a=a.superview,depth++){
        if(a.hidden||a.alpha<.99||a.layer.hidden||a.layer.opacity<.99||!CGAffineTransformIsIdentity(a.transform))return NO;
        if(a==w)break;
    }
    if(a!=w)return NO;
    CGRect b=w.bounds,f=[root convertRect:root.bounds toView:w],overlap=CGRectIntersection(b,f);
    if(!YMCCoverFinite(YMCCoverRectFromCGRect(b))||!YMCCoverFinite(YMCCoverRectFromCGRect(f))||CGRectIsNull(overlap))return NO;
    return overlap.size.width>=b.size.width*.85&&overlap.size.height>=b.size.height*.85;
}
static NSDictionary *Metadata(void){
#ifdef YMC_GLASS_TESTING
    if(FixtureMetadata)return FixtureMetadata;
#endif
    return MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
}
static BOOL ImageShape(CGImageRef image){
    if(!image)return NO;
    size_t w=CGImageGetWidth(image),h=CGImageGetHeight(image);
    if(w<48||h<48||w>8192||h>8192)return NO;
    double ratio=(double)w/(double)h;
    return ratio>=.86&&ratio<=1.16;
}
static BOOL ReadSample(CGImageRef image,YMCCoverSample *s){
    if(!ImageShape(image)||!s)return NO;
    CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if(!rgb)return NO;
    CGContextRef ctx=CGBitmapContextCreate(s->rgba,YMCCOVER_SIDE,YMCCOVER_SIDE,8,YMCCOVER_SIDE*4,rgb,
        kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);if(!ctx)return NO;
    CGContextClearRect(ctx,CGRectMake(0,0,YMCCOVER_SIDE,YMCCOVER_SIDE));
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);
    CGContextDrawImage(ctx,CGRectMake(0,0,YMCCOVER_SIDE,YMCCOVER_SIDE),image);
    CGContextRelease(ctx);return YMCCoverInformative(s);
}
static CGImageRef LayerImage(CALayer *layer){
    id object=layer.contents;if(!object)return NULL;
    // Core Animation contents can also be private IOSurface or non-image
    // objects. Inspect only known CF-backed objects, never render a view tree.
    const char *name=object_getClassName(object);
    if(!name||(strcmp(name,"__NSCFType")&&strcmp(name,"CGImage")&&strcmp(name,"__CGImage")))return NULL;
    CFTypeRef cf=(__bridge CFTypeRef)object;
    return CFGetTypeID(cf)==CGImageGetTypeID()?(CGImageRef)cf:NULL;
}
static BOOL CandidateGeometry(CALayer *layer,CALayer *root){
    if(!layer||layer==root||!CGRectEqualToRect(layer.contentsRect,CGRectMake(0,0,1,1))||
       !CGRectEqualToRect(layer.contentsCenter,CGRectMake(0,0,1,1)))return NO;
    NSString *gravity=layer.contentsGravity;
    if(![@[kCAGravityResize,kCAGravityResizeAspect,kCAGravityResizeAspectFill] containsObject:gravity?:@""])return NO;
    CGRect rect=[layer convertRect:layer.bounds toLayer:root];
    if(!YMCCoverGeometry(YMCCoverRectFromCGRect(rect),YMCCoverRectFromCGRect(root.bounds)))return NO;
    CALayer *a=layer;NSUInteger depth=0;
    for(;a&&depth<24;a=a.superlayer,depth++){
        if(a.hidden||a.opacity<.99||a.mask||!CATransform3DIsIdentity(a.transform)||
           !CATransform3DIsIdentity(a.sublayerTransform)||a.animationKeys.count)return NO;
        if(a.masksToBounds&&a!=layer){
            CGRect projected=[layer convertRect:layer.bounds toLayer:a];
            if(!CGRectContainsRect(CGRectInset(a.bounds,-.5,-.5),projected))return NO;
        }
        if(a==root)break;
    }
    return a==root;
}
typedef struct {NSUInteger budget,painted,matched;BOOL exhausted;} Search;
static void Visit(CALayer *layer,CALayer *root,NSUInteger depth,Search *scan,NSMutableArray<CALayer *> *matches){
    if(!layer||layer==Overlay||layer==Moving||layer.hidden||layer.opacity<.99)return;
    if(!scan->budget||depth>24){scan->exhausted=YES;return;}
    scan->budget--;
    if(layer!=root&&layer.contents&&CandidateGeometry(layer,root)){
        CGImageRef image=LayerImage(layer);
        if(image&&ImageShape(image)){
            if(scan->painted>=12){scan->exhausted=YES;return;}
            scan->painted++;Count(&ImageCandidates);
            YMCCoverSample candidate;
            if(ReadSample(image,&candidate)&&YMCCoverMatch(&Sample,&candidate)){
                scan->matched++;Count(&Matches);[matches addObject:layer];
                if(scan->matched>1)return;
            }
        }
    }
    for(CALayer *child in layer.sublayers.copy){
        if(scan->exhausted||scan->matched>1)return;
        Visit(child,root,depth+1,scan,matches);
    }
}
static void Mount(CALayer *host){
    if(HostLayer==host&&Overlay.superlayer==host&&HostContents==host.contents&&CGRectEqualToRect(MountedBounds,host.bounds))return;
    Remove();
    CGImageRef image=LayerImage(host);if(!image)return;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    CALayer *clip=[CALayer layer];clip.name=@"ymc.native.cover";
    clip.frame=host.bounds;clip.masksToBounds=YES;clip.cornerRadius=host.cornerRadius;
    clip.maskedCorners=host.maskedCorners;clip.cornerCurve=host.cornerCurve;
    CALayer *motion=[CALayer layer];motion.frame=clip.bounds;
    motion.contents=(__bridge id)image;motion.contentsGravity=host.contentsGravity;
    motion.contentsScale=host.contentsScale;motion.contentsRect=host.contentsRect;
    [clip addSublayer:motion];[host insertSublayer:clip atIndex:0]; // existing controls/effects stay above
    CABasicAnimation *scale=[CABasicAnimation animationWithKeyPath:@"transform.scale"];
    scale.fromValue=@1.02;scale.toValue=@1.075;scale.duration=9;
    CABasicAnimation *pan=[CABasicAnimation animationWithKeyPath:@"position.x"];
    pan.fromValue=@(motion.position.x-host.bounds.size.width*.005);
    pan.toValue=@(motion.position.x+host.bounds.size.width*.012);pan.duration=9;
    CAAnimationGroup *group=[CAAnimationGroup animation];group.animations=@[scale,pan];group.duration=9;
    group.autoreverses=YES;group.repeatCount=HUGE_VALF;
    group.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [motion addAnimation:group forKey:@"ymc.cover.motion"];
    [CATransaction commit];
    HostLayer=host;HostContents=host.contents;MountedBounds=host.bounds;Overlay=clip;Moving=motion;Count(&Mounts);
}
void YMCNativeCoverReconcile(UIView *root){
    if(!NSThread.isMainThread)return;
    if(ScopedRoot!=root){YMCNativeCoverStop();ScopedRoot=root;}
    BOOL visible=RootVisible(root);
    NSDictionary *np=visible?Metadata():nil;
    id rawRate=np[MPNowPlayingInfoPropertyPlaybackRate];double rate=[rawRate isKindOfClass:NSNumber.class]?[rawRate doubleValue]:0;
    NSProcessInfo *p=NSProcessInfo.processInfo;
    BOOL reduced=UIAccessibilityIsReduceMotionEnabled();
#ifdef YMC_GLASS_TESTING
    if(FixtureReduceMotion>=0)reduced=FixtureReduceMotion!=0;
#endif
    if(!YMCNativeCoverEnabled()||!YMCCoverMotion(visible,visible,reduced,
        p.lowPowerModeEnabled,p.thermalState>=NSProcessInfoThermalStateSerious,rate)){
        Remove();Reason=@"paused-or-inactive";return;
    }
    // A native animated asset is already richer than our static-art motion.
    // Preserve it rather than covering it or extracting its video handler.
    if(@available(iOS 26.0,*)){
        if([np[MPNowPlayingInfoProperty1x1AnimatedArtwork] isKindOfClass:MPMediaItemAnimatedArtwork.class]||
           [np[MPNowPlayingInfoProperty3x4AnimatedArtwork] isKindOfClass:MPMediaItemAnimatedArtwork.class]){
            Remove();Reason=@"native-animated-art-present";return;
        }
    }
    // The host already has this artwork. No fetch, no asset lookup or manual input.
    MPMediaItemArtwork *art=np[MPMediaItemPropertyArtwork];
    if(![art isKindOfClass:MPMediaItemArtwork.class]){Remove();Artwork=nil;SampleReady=NO;Reason=@"no-now-playing-art";return;}
    BOOL changed=art!=Artwork;
    CFTimeInterval now=CACurrentMediaTime();
    if(changed)Unmatched=0;
    if(changed||(!SampleReady&&now-LastSampleAttempt>=3)){
        LastSampleAttempt=now;Artwork=art;UIImage *small=[art imageWithSize:CGSizeMake(96,96)];
        SampleReady=small.imageOrientation==UIImageOrientationUp&&ReadSample(small.CGImage,&Sample);
    }
    if(!SampleReady){Remove();Reason=@"art-unavailable-or-flat";return;}
    if(HostLayer&&(!CandidateGeometry(HostLayer,root.layer)||HostContents!=HostLayer.contents||
                   !CGRectEqualToRect(MountedBounds,HostLayer.bounds)||Overlay.superlayer!=HostLayer)){Remove();changed=YES;}
    CFTimeInterval spacing=Unmatched?MIN(2.4,.6+.35*Unmatched):.6;
    if(!changed&&now-LastScan<spacing)return;
    LastScan=now;Count(&Scans);
    Search scan={.budget=700};NSMutableArray<CALayer *> *matches=[NSMutableArray new];
    Visit(root.layer,root.layer,0,&scan,matches);
    if(scan.exhausted||scan.matched!=1){if(Unmatched<8)Unmatched++;Remove();Reason=scan.exhausted?@"bounded-scan":(scan.matched?@"ambiguous-art":@"no-matching-visible-layer");return;}
    Unmatched=0;Mount(matches.firstObject);
    Reason=Overlay?@"moving-existing-cover":@"mount-failed";
}
