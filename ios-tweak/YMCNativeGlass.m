#import "YMCNativeGlass.h"
#import "YMCPlayerMenuRow.h"
#import "YMCNativeCover.h"
#import "YMCAuraArtwork.h"
#import <MediaPlayer/MediaPlayer.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *const kGlassEnabled=@"ymc_native_glass_enabled";
static const char kStyleState,kScanState;
static NSHashTable<UIView *> *Styled;
static NSHashTable<UIView *> *KnownRoots;
static NSHashTable<UIView *> *KnownPlayerRoots;
static NSHashTable<UIView *> *ActivePlayerRoots;
static NSMutableSet<NSString *> *Logged;
static void (^Log)(NSString *);
static BOOL Installed;

@interface YMCGlassState : NSObject
@property(nonatomic,strong) UIVisualEffectView *added;
@property(nonatomic,strong) UIVisualEffectView *backgroundEffectView;
@property(nonatomic,strong) UIVisualEffect *oldEffect;
@property(nonatomic,strong) UIVisualEffect *appliedEffect;
@property(nonatomic) BOOL configuredButton;
@property(nonatomic,strong) UIColor *oldBaseColor;
@property(nonatomic,strong) UIColor *oldConfigBackground;
@property(nonatomic,strong) UIColor *appliedBaseColor;
@property(nonatomic,strong) UIColor *appliedConfigBackground;
@property(nonatomic) CGFloat configuredRadius;
@property(nonatomic) CGFloat configuredBackgroundRadius;
@property(nonatomic) CGFloat configuredLayerRadius;
@property(nonatomic) UIButtonConfigurationCornerStyle configuredCornerStyle;
@property(nonatomic) BOOL configuredCapsule;
@property(nonatomic,strong) UIColor *oldBackground;
@property(nonatomic) BOOL clearedBackground;
@property(nonatomic) BOOL playerSetting;
@property(nonatomic,weak) UIView *playerScope;
@end
@implementation YMCGlassState
@end
@interface YMCGlassScan : NSObject
@property(nonatomic) BOOL pending;
@end
@implementation YMCGlassScan
@end

BOOL YMCNativeGlassEnabled(void) {
    id val=[NSUserDefaults.standardUserDefaults objectForKey:kGlassEnabled];
    return val?[val boolValue]:YES;
}
#ifdef YMC_GLASS_TESTING
static NSInteger TestTransparency=-1;
#endif
static BOOL NativeGlassAllowed(void) {
    BOOL reduced=UIAccessibilityIsReduceTransparencyEnabled();
#ifdef YMC_GLASS_TESTING
    if(TestTransparency>=0)reduced=TestTransparency!=0;
#endif
    return YMCNativeGlassEnabled() && !reduced;
}
static void RememberRoot(UIView *root) {
    if(!root)return;
    if(!KnownRoots)KnownRoots=[NSHashTable weakObjectsHashTable];
    [KnownRoots addObject:root];
}
static NSSet<NSString *> *IDs(void){
    static NSSet *ids;static dispatch_once_t once;
    dispatch_once(&once,^{ids=[NSSet setWithArray:@[
        @"big_player_component_context_menu_button",@"big_player_component_dislike_button",
        @"big_player_component_like_button",@"big_player_component_lyrics_fullscreen_button",
        @"big_player_component_next_button",@"big_player_component_play_pause_button",
        @"big_player_component_prev_button",@"big_player_component_share_button",
        @"main_player_header_close_button",@"main_player_header_list_button",
        @"fullscreen_player_close_button",@"generative_player_dislike_button",@"generative_player_like_button",
        @"mini_player_play_button",@"mini_player_controls_like",
        @"wave_screen_play_button",@"wave_screen_context_reset_button",
        @"wave_screen_mini_player_like_button",@"wave_screen_mini_player_pause_button"
    ]];});return ids;
}
// Verified Maple 8.23 setting-button literals; only inside an already
// observed native player controller's view. No speed/timer/download or
// progress/timeline targets.
static NSSet<NSString *> *PlayerSettingIDs(void){
    static NSSet *ids;static dispatch_once_t once;
    dispatch_once(&once,^{ids=[NSSet setWithArray:@[
        @"setting_buttons_component_repeat_button",
        @"setting_buttons_component_shuffle_button",
        @"setting_buttons_component_lyrics_button"
    ]];});return ids;
}
// Diagnostic evidence only, never added to Target() styling allowlist.
static NSSet<NSString *> *PlayerContentIDs(void){
    static NSSet *ids;static dispatch_once_t once;
    dispatch_once(&once,^{ids=[NSSet setWithArray:@[
        @"big_player_component_active_lyrics_line",
        @"big_player_component_lyrics_line",
        @"big_player_component_sync_lyrics",
        @"big_player_component_fullscreen_track_lyrics",
        @"big_player_component_text_lyrics",
        @"big_player_component_track_lyrics",
        @"big_player_component_artwork",
        @"big_player_component_title",
        @"big_player_component_subtitle",
        @"main_player_header_now_playing_title",
        @"main_player_header_now_playing_subtitle"
    ]];});return ids;
}
static BOOL IsPlayerScopeName(NSString *name){
    return [name isEqualToString:@"MusicPlayerLandingMaple.PlayerViewController"]||
           [name isEqualToString:@"MusicLegacyMaple.YPPlayerDetailsViewController"]||
           [name isEqualToString:@"MusicLegacyMaple.YPGenerativePlayerViewController"];
}
static void RememberPlayerRoot(UIView *root){
    if(!root)return;
    if(!KnownPlayerRoots)KnownPlayerRoots=[NSHashTable weakObjectsHashTable];
    [KnownPlayerRoots addObject:root];
}
static BOOL InKnownPlayerRoot(UIView *view){
    for(NSUInteger depth=0;view&&depth<=14;depth++,view=view.superview)
        if([KnownPlayerRoots containsObject:view])return YES;
    return NO;
}
static void ActivatePlayerRoot(UIView *root){
    if(!root)return;
    RememberPlayerRoot(root);
    if(!ActivePlayerRoots)ActivePlayerRoots=[NSHashTable weakObjectsHashTable];
    [ActivePlayerRoots addObject:root];
}
#ifdef YMC_GLASS_TESTING
static NSHashTable<UIView *> *FixturePlayerRoots;
#endif
// A known controller can remain in the hierarchy when the player is
// minimized or while an unrelated screen is presented. Layout callbacks
// merely observe that controller; a completed appearance owns styling.
static UIView *ActivePlayerRootForView(UIView *view){
    UIWindow *window=view.window;
    if(!window||!window.windowScene||!window.isKeyWindow||window.windowLevel!=UIWindowLevelNormal||
       window.windowScene.activationState!=UISceneActivationStateForegroundActive)return nil;
    UIView *scope=nil;
    NSUInteger depth=0;
    for(UIView *a=view;a&&depth<=14;a=a.superview,depth++){
        if(a.hidden||a.alpha<.05)return nil;
        if(!scope&&[ActivePlayerRoots containsObject:a])scope=a;
    }
    if(!scope)return nil;
    CGRect f=[scope convertRect:scope.bounds toView:window],w=window.bounds;
#ifdef YMC_GLASS_TESTING
    // Explicit synthetic test scopes may be smaller than the full screen.
    if([FixturePlayerRoots containsObject:scope])return scope;
#endif
    // Verify the rest of the owner chain and the actual window overlap.
    UIView *ancestor=scope;NSUInteger ancestors=0;
    for(;ancestor&&ancestor!=window&&ancestors<=32;ancestor=ancestor.superview,ancestors++)
        if(ancestor.hidden||ancestor.alpha<.05)return nil;
    if(ancestor!=window||window.hidden||window.alpha<.05)return nil;
    if(!YMCPlayerGlassScopeVisible((YMCMenuRect){f.origin.x,f.origin.y,f.size.width,f.size.height},
        (YMCMenuRect){w.origin.x,w.origin.y,w.size.width,w.size.height},YES,YES,YES,YES))return nil;
    CGRect target=[view convertRect:view.bounds toView:window];
    if(!isfinite(target.origin.x)||!isfinite(target.origin.y)||!isfinite(target.size.width)||!isfinite(target.size.height)||
       CGRectIsEmpty(target)||!CGRectIntersectsRect(target,w))return nil;
    return scope;
}
// Explicit, local, memory-only diagnostic window. No new hook or network
// operation is installed. Counts are bounded and use only our known literal
// identifiers/scopes and fixed outcomes, never arbitrary AX data.
typedef NS_ENUM(NSUInteger,YMCGlassOutcome){
    YMCGlassOutcomeOutsideScope,YMCGlassOutcomeSize,YMCGlassOutcomeDisabled,YMCGlassOutcomeAncestor,
    YMCGlassOutcomeAlreadyNative,YMCGlassOutcomeRetained,YMCGlassOutcomeUnknownShape,YMCGlassOutcomeCustom,
    YMCGlassOutcomeNoForeground,YMCGlassOutcomeConfigured,YMCGlassOutcomeExistingMaterial,YMCGlassOutcomeForeground,YMCGlassOutcomeHostChanged
};
static CFTimeInterval DiagDeadline;
static BOOL DiagStarted;
static NSMutableDictionary<NSString *,NSMutableDictionary<NSString *,NSNumber *> *> *DiagTargets,*DiagContent;
static NSMutableDictionary<NSString *,NSNumber *> *DiagScopes,*DiagRows,*DiagAXOnly,*DiagContentAXOnly;
static NSMutableSet<NSString *> *InstalledScopes;
static NSMapTable<UIView *,NSNumber *> *DiagAXState; // weak roots, one unavailable retry only
static NSMutableDictionary<NSString *,NSNumber *> *DiagRootCoverage,*DiagViewCoverage,*DiagAXCoverage;
static NSUInteger DiagPlayerRowRefreshScans;
static NSUInteger DiagScans,DiagPlayerScans,DiagBudgetStops,DiagDepthStops,DiagAXUnavailable,DiagAXReads,DiagAXRetries,DiagAXRetryAvailable;
static NSString *OutcomeName(YMCGlassOutcome outcome){
    static NSArray<NSString *> *names;static dispatch_once_t once;
    dispatch_once(&once,^{names=@[@"outside-player",@"size",@"disabled",@"ancestor-lens",@"native-existing",@"retained",
        @"unknown-shape",@"custom-background",@"no-foreground",@"applied-config",@"applied-blur",@"applied-foreground",@"host-changed"];});
    return names[outcome];
}
BOOL YMCNativeGlassDiagnosticsRunning(void){
    return DiagStarted&&CACurrentMediaTime()<DiagDeadline;
}
static void Bump(NSMutableDictionary<NSString *,NSNumber *> *counts,NSString *key){
    NSUInteger n=[counts[key] unsignedIntegerValue];if(n<9999)counts[key]=@(n+1);
}
// Existing scoped pass only. Fixed categories, never class names,
// identifiers, raw coordinates or scene/window identity in this summary.
static void NoteRootCoverage(UIView *root){
    if(!YMCNativeGlassDiagnosticsRunning())return;
    UIWindow *window=root.window;
    if(!window){Bump(DiagRootCoverage,@"no-window");return;}
    Bump(DiagRootCoverage,window.windowLevel==UIWindowLevelNormal?@"normal-window":@"other-window");
    Bump(DiagRootCoverage,window.isKeyWindow?@"key-window":@"nonkey-window");
    UIWindowScene *scene=window.windowScene;
    Bump(DiagRootCoverage,!scene?@"no-scene":(scene.activationState==UISceneActivationStateForegroundActive?@"foreground-active":@"scene-not-active"));
    UIView *ancestor=root;
    BOOL obscured=NO;
    NSUInteger depth=0;
    for(;ancestor&&depth<=14;ancestor=ancestor.superview,depth++){
        if(ancestor.hidden||ancestor.alpha<.05)obscured=YES;
        if(ancestor==window)break;
    }
    Bump(DiagRootCoverage,obscured?@"hidden-ancestor":(ancestor==window?@"ancestor-chain-flags-clear":@"ancestor-depth-unknown"));
    CGRect viewport=window.bounds,frame=[root convertRect:root.bounds toView:window];
    CGRect overlap=CGRectIntersection(viewport,frame);
    if(CGRectIsEmpty(viewport)||!isfinite(viewport.size.width)||!isfinite(viewport.size.height)||
        !isfinite(frame.size.width)||!isfinite(frame.size.height)||!isfinite(frame.origin.x)||!isfinite(frame.origin.y))
        Bump(DiagRootCoverage,@"viewport-unknown");
    else if(CGRectIsNull(overlap)||CGRectIsEmpty(overlap))Bump(DiagRootCoverage,@"offscreen-viewport");
    else if(overlap.size.width>=viewport.size.width*.85&&overlap.size.height>=viewport.size.height*.85)
        Bump(DiagRootCoverage,@"near-full-viewport-85pct");
    else Bump(DiagRootCoverage,@"partial-viewport");
}
static void NoteVisitedView(UIView *view,NSString *identifier){
    if(!YMCNativeGlassDiagnosticsRunning())return;
    Bump(DiagViewCoverage,@"visited");
    Bump(DiagViewCoverage,[identifier isKindOfClass:NSString.class]&&identifier.length?@"with-id":@"without-id");
    if([view isKindOfClass:UILabel.class])Bump(DiagViewCoverage,@"UILabel");
    else if([view isKindOfClass:UIImageView.class])Bump(DiagViewCoverage,@"UIImageView");
    else if([view isKindOfClass:UIScrollView.class])Bump(DiagViewCoverage,@"UIScrollView");
    else if([view isKindOfClass:UIControl.class])Bump(DiagViewCoverage,@"UIControl");
    else Bump(DiagViewCoverage,@"other-UIView");
}
static void AppendCounts(NSMutableString *report,NSDictionary<NSString *,NSNumber *> *counts){
    for(NSString *key in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)])
        [report appendFormat:@"%@: %@\n",key,counts[key]];
    if(!counts.count)[report appendString:@"Нет наблюдений.\n"];
}
static BOOL DiagnosticID(NSString *identifier){
    if(![identifier isKindOfClass:NSString.class])return NO;
    return [IDs() containsObject:identifier?:@""]||[PlayerSettingIDs() containsObject:identifier?:@""]||
        [identifier isEqualToString:@"native_mini_player_capsule"]||[identifier isEqualToString:@"native_player_navigation_button"];
}
static void NoteOutcome(NSString *identifier,YMCGlassOutcome outcome){
    if(!YMCNativeGlassDiagnosticsRunning()||!DiagnosticID(identifier))return;
    NSMutableDictionary *row=DiagTargets[identifier];
    if(!row){row=[NSMutableDictionary new];DiagTargets[identifier]=row;}
    Bump(row,OutcomeName(outcome));
}
// Fixed UIKit class buckets. Do not read text/attributedText/image, AX
// label/value, font contents, lyric timing/index, or raw class/hierarchy.
static void NotePlayerContent(UIView *view,NSString *identifier){
    if(!YMCNativeGlassDiagnosticsRunning()||![PlayerContentIDs() containsObject:identifier?:@""])return;
    NSMutableDictionary *counts=DiagContent[identifier];
    if(!counts){counts=[NSMutableDictionary new];DiagContent[identifier]=counts;}
    Bump(counts,@"seen");
    if([view isKindOfClass:UILabel.class]){
        Bump(counts,@"UILabel");
        Bump(counts,((UILabel *)view).adjustsFontForContentSizeCategory?@"dynamic-type":@"fixed-type");
    }else if([view isKindOfClass:UIImageView.class])Bump(counts,@"UIImageView");
    else if([view isKindOfClass:UIScrollView.class])Bump(counts,@"UIScrollView");
    else if([view isKindOfClass:UIControl.class])Bump(counts,@"UIControl");
    else Bump(counts,@"other-UIView");
    // Mere viewport intersection, not proof of actual visibility or hit
    // testing; the existing scan skips hidden/low-alpha subtrees.
    UIWindow *window=view.window;
    if(window&&!CGRectIsEmpty(view.bounds)&&CGRectIntersectsRect([view convertRect:view.bounds toView:window],window.bounds))Bump(counts,@"in-window");
}
static void NoteScope(NSString *name){
    if(YMCNativeGlassDiagnosticsRunning())Bump(DiagScopes,name);
}
static void NoteInstalled(NSString *name){
    if(!InstalledScopes)InstalledScopes=[NSMutableSet new];
    [InstalledScopes addObject:name]; // name supplied only by literal existing hook list
}
BOOL YMCNativeGlassDiagnosticsAvailable(void){
    if(@available(iOS 26.0,*)){
        id flag=[NSBundle.mainBundle objectForInfoDictionaryKey:@"YMCGlassDiagnostics"];
        return flag==(__bridge id)kCFBooleanTrue;
    }
    return NO;
}
// Diagnostic-only backdrop feasibility probe. The public root color is the
// sole input; the real host hierarchy, material, geometry and actions stay
// unchanged. A nil/transparent/custom/covered root is not forced to reveal
// anything. The user observes the actual native screen, never a proxy.
static BOOL BackgroundProbeActive,BackgroundProbeEverAttached,BackgroundProbeLifecycleInstalled;
static uint64_t BackgroundProbeGeneration;
static CFTimeInterval BackgroundProbeDeadline;
static __weak UIViewController *BackgroundProbeOwner;
static __weak UIView *BackgroundProbeRoot;
static __weak UIWindowScene *BackgroundProbeArmingScene;
static __weak UIWindow *BackgroundProbeAttachedWindow;
static CAGradientLayer *BackgroundProbeLayer;
static NSString *BackgroundProbeResult;
#ifdef YMC_GLASS_TESTING
static BOOL BackgroundProbeTestGate;
static NSInteger BackgroundProbeTestReduced=-1,BackgroundProbeTestContrast=-1;
#endif
static BOOL BackgroundProbeAvailable(void){
#ifdef YMC_GLASS_TESTING
    if(BackgroundProbeTestGate)return YES;
#endif
    return YMCNativeGlassDiagnosticsAvailable()&&BackgroundProbeLifecycleInstalled;
}
static BOOL BackgroundProbeAllowed(void){
    BOOL reduced=UIAccessibilityIsReduceMotionEnabled(),contrast=UIAccessibilityDarkerSystemColorsEnabled();
#ifdef YMC_GLASS_TESTING
    if(BackgroundProbeTestReduced>=0)reduced=BackgroundProbeTestReduced!=0;
    if(BackgroundProbeTestContrast>=0)contrast=BackgroundProbeTestContrast!=0;
#endif
    return BackgroundProbeAvailable()&&NativeGlassAllowed()&&!reduced&&!contrast;
}
static void BackgroundProbeRemove(void){
    [CATransaction begin];[CATransaction setDisableActions:YES];
    [BackgroundProbeLayer removeFromSuperlayer];BackgroundProbeLayer=nil;
    [CATransaction commit];
    BackgroundProbeRoot=nil;BackgroundProbeAttachedWindow=nil;
}
static void BackgroundProbeEnd(NSString *reason){
    BackgroundProbeRemove();BackgroundProbeOwner=nil;BackgroundProbeArmingScene=nil;
    BackgroundProbeActive=NO;++BackgroundProbeGeneration;
    BackgroundProbeResult=reason;
}
BOOL YMCNativeGlassBackgroundProbeRunning(void){
    return BackgroundProbeActive&&CACurrentMediaTime()<BackgroundProbeDeadline;
}
void YMCNativeGlassBackgroundProbeStop(void){
    if(!NSThread.isMainThread||!BackgroundProbeActive)return;
    BackgroundProbeEnd(@"Выключена пользователем.");
}
static void BackgroundProbeExpireGeneration(uint64_t generation){
    if(BackgroundProbeActive&&generation==BackgroundProbeGeneration)BackgroundProbeEnd(@"Проба завершилась автоматически.");
}
BOOL YMCNativeGlassBackgroundProbeBegin(UIWindowScene *scene){
    if(!NSThread.isMainThread)return NO;
    if(!BackgroundProbeAvailable()){
        if(YMCNativeGlassDiagnosticsAvailable())BackgroundProbeResult=@"Поддерживаемый контроллер плеера недоступен.";
        return NO;
    }
    if(!BackgroundProbeAllowed()){
        if(BackgroundProbeActive)BackgroundProbeEnd(@"Системные параметры запрещают пробу.");
        else BackgroundProbeResult=@"Стекло выключено либо включены уменьшение прозрачности, движения или усиленный контраст.";
        return NO;
    }
    if(!scene||scene.activationState!=UISceneActivationStateForegroundActive||
       ![UIApplication.sharedApplication.connectedScenes containsObject:scene]){
        if(BackgroundProbeActive)BackgroundProbeEnd(@"Активная сцена недоступна.");
        else BackgroundProbeResult=@"Активная сцена недоступна.";
        return NO;
    }
    BackgroundProbeRemove();BackgroundProbeOwner=nil;BackgroundProbeArmingScene=scene;
    BackgroundProbeActive=YES;BackgroundProbeEverAttached=NO;
    BackgroundProbeResult=@"Ожидается новый показ штатного плеера.";
    BackgroundProbeDeadline=CACurrentMediaTime()+30;
    uint64_t generation=++BackgroundProbeGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        BackgroundProbeExpireGeneration(generation);
    });
    return YES;
}
NSString *YMCNativeGlassBackgroundProbeReport(void){
    return [NSString stringWithFormat:@"Проба фона: %@\n%@\nСлой добавлялся: %@ (не доказательство видимых пикселей).",
        YMCNativeGlassBackgroundProbeRunning()?@"вкл.":@"выкл.",
        BackgroundProbeResult?:@"Не запускалась.",
        BackgroundProbeEverAttached?@"да":@"нет"];
}
static BOOL BackgroundProbeFiniteRect(CGRect r){
    return !CGRectIsEmpty(r)&&isfinite(r.size.width)&&isfinite(r.size.height)&&isfinite(r.origin.x)&&isfinite(r.origin.y);
}
static BOOL BackgroundProbeViewport(UIView *root){
    UIWindow *window=root.window;
    UIWindowScene *scene=BackgroundProbeArmingScene;
    if(!scene||!window||window.windowScene!=scene||!window.isKeyWindow||window.windowLevel!=UIWindowLevelNormal||
       scene.activationState!=UISceneActivationStateForegroundActive)return NO;
    UIView *a=root;NSUInteger depth=0;
    for(;a&&depth<=14;a=a.superview,depth++){
        CALayer *l=a.layer;
        // Exact full opacity and identity transform at every ancestor.
        // Opacity composes across ancestors; near-full converted bounds
        // alone cannot establish visibility with a mask or transform.
        if(a.hidden||a.alpha!=1||l.hidden||l.opacity!=1||l.mask||
           !CGAffineTransformIsIdentity(a.transform)||!CATransform3DIsIdentity(l.transform)||
           !CATransform3DIsIdentity(l.sublayerTransform))return NO;
        if(a.clipsToBounds||l.masksToBounds){
            CGRect projected=[root convertRect:root.bounds toView:a];
            if(l.cornerRadius!=0||!BackgroundProbeFiniteRect(a.bounds)||!BackgroundProbeFiniteRect(projected)||
               !CGRectContainsRect(a.bounds,projected))return NO;
        }
        if(a==window)break;
    }
    if(a!=window)return NO;
    CGRect viewport=window.bounds,frame=[root convertRect:root.bounds toView:window];
    if(!BackgroundProbeFiniteRect(viewport)||!BackgroundProbeFiniteRect(frame))return NO;
    CGRect overlap=CGRectIntersection(viewport,frame);
    return !CGRectIsNull(overlap)&&overlap.size.width>=.85*viewport.size.width&&overlap.size.height>=.85*viewport.size.height;
}
// A plain root that owns only its normal child UIView layers. Even an
// otherwise eligible custom-drawn/hosting root or extra host layer fails
// closed. Never alter its backgroundColor or layer contents.
static BOOL BackgroundProbePlainRoot(UIView *root){
    if(![root isMemberOfClass:UIView.class]||![root.layer isMemberOfClass:CALayer.class]||
       root.layer.contents||root.layer.mask||root.layer.delegate!=(id)root||root.layer.cornerRadius!=0||
       !CGRectEqualToRect(root.bounds,root.layer.bounds)||!CGRectEqualToRect(root.frame,root.layer.frame)||
       !CGPointEqualToPoint(root.layer.anchorPoint,CGPointMake(.5,.5))||root.layer.anchorPointZ!=0)return NO;
    NSArray<UIView *> *children=root.subviews;
    NSArray<CALayer *> *layers=root.layer.sublayers?:@[];
    BOOL containsOurs=BackgroundProbeLayer&&BackgroundProbeLayer.superlayer==root.layer;
    if(layers.count!=children.count+(containsOurs?1:0)||
       (containsOurs&&(layers.firstObject!=BackgroundProbeLayer||BackgroundProbeLayer.zPosition!=0)))return NO;
    for(NSUInteger i=0;i<children.count;i++){
        CALayer *l=layers[i+(containsOurs?1:0)];
        if(l!=children[i].layer||l.zPosition!=0)return NO;
    }
    return YES;
}
static double BackgroundProbeLinear(double x){return x<=.04045?x/12.92:pow((x+.055)/1.055,2.4);}
// 1 = named nonlinear sRGB, 2 = named nonlinear extended sRGB.
// A finite RGB-model UIColor alone is not evidence of its primaries or
// transfer curve. No conversion/guessing from P3, linear, gray or ICC.
static NSUInteger BackgroundProbeComponents(CGColorRef cg, CGFloat out[4]){
    CGColorSpaceRef space=cg?CGColorGetColorSpace(cg):NULL;
    if(!space||CGColorSpaceGetModel(space)!=kCGColorSpaceModelRGB||CGColorGetNumberOfComponents(cg)!=4)return 0;
    CFStringRef name=CGColorSpaceCopyName(space);
    NSUInteger kind=0;
    if(name){
        if(CFEqual(name,kCGColorSpaceSRGB))kind=1;
        else if(CFEqual(name,kCGColorSpaceExtendedSRGB))kind=2;
        CFRelease(name);
    }
    if(!kind)return 0;
    CGColorSpaceRef canonical=CGColorSpaceCreateWithName(kind==1?kCGColorSpaceSRGB:kCGColorSpaceExtendedSRGB);
    BOOL same=canonical&&CFEqual(space,canonical);
    if(canonical)CGColorSpaceRelease(canonical);
    if(!same)return 0;
    const CGFloat *components=CGColorGetComponents(cg);
    if(!components||components[3]!=1)return 0;
    for(NSUInteger i=0;i<4;i++){
        if(!isfinite(components[i])||components[i]<0||components[i]>1)return 0;
        out[i]=components[i];
    }
    return kind;
}
static NSArray *BackgroundProbeColors(UIView *root){
    CGFloat rgba[4]={0},layerRGBA[4]={0};
    UIColor *resolved=[root.backgroundColor resolvedColorWithTraitCollection:root.traitCollection];
    NSUInteger source=BackgroundProbeComponents(resolved.CGColor,rgba);
    NSUInteger layer=BackgroundProbeComponents(root.layer.backgroundColor,layerRGBA);
    if(!source||source!=layer)return nil;
    // Refuse ambiguous directly supplied layer backgrounds, without SDR
    // conversion or tolerant mismatches.
    for(NSUInteger i=0;i<4;i++)if(rgba[i]!=layerRGBA[i])return nil;
    double r=BackgroundProbeLinear(rgba[0]),g=BackgroundProbeLinear(rgba[1]),b=BackgroundProbeLinear(rgba[2]);
    double y=.2126*r+.7152*g+.0722*b;
    if(MAX(MAX(r,g),b)-MIN(MIN(r,g),b)<.005)return nil; // no chroma to derive
    // Both endpoints have the same theoretical linear-sRGB luminance as
    // the source (mix a color with its equal-luminance gray). No darkening
    // or brightening of labels. Actual compositing/contrast is not proven.
    const CGFloat first[]={(CGFloat)r,(CGFloat)g,(CGFloat)b,1};
    const CGFloat last[]={(CGFloat)(.65*r+.35*y),(CGFloat)(.65*g+.35*y),(CGFloat)(.65*b+.35*y),1};
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB);
    if(!space)return nil;
    CGColorRef c1=CGColorCreate(space,first),c2=CGColorCreate(space,last);
    CGColorSpaceRelease(space);
    NSArray *result=(c1&&c2)?@[(__bridge id)c1,(__bridge id)c2]:nil;
    if(c1)CGColorRelease(c1);if(c2)CGColorRelease(c2);
    return result;
}
static void BackgroundProbeReconcile(UIView *root){
    if(!BackgroundProbeActive)return;
    if(!YMCNativeGlassBackgroundProbeRunning()){BackgroundProbeEnd(@"Проба завершилась автоматически.");return;}
    if(!BackgroundProbeAllowed()){BackgroundProbeEnd(@"Системные параметры запретили пробу.");return;}
    UIWindowScene *armed=BackgroundProbeArmingScene;
    if(!armed||armed.activationState!=UISceneActivationStateForegroundActive){BackgroundProbeEnd(@"Сцена плеера перестала быть активной.");return;}
    if(!root||!BackgroundProbeViewport(root)){
        if(BackgroundProbeLayer)BackgroundProbeEnd(@"Плеер покинул допустимую область.");
        else BackgroundProbeResult=@"Плеер вне допустимой области окна.";
        return;
    }
    if(BackgroundProbeLayer&&(root!=BackgroundProbeRoot||root.window!=BackgroundProbeAttachedWindow)){
        BackgroundProbeEnd(@"Контейнер плеера изменился.");return;
    }
    if(BackgroundProbeLayer&&BackgroundProbeLayer.superlayer!=root.layer){
        BackgroundProbeEnd(@"Владелец изменил слой; проба снята.");return;
    }
    if(!BackgroundProbePlainRoot(root)){
        BackgroundProbeEnd(@"Контейнер имеет неподдерживаемую структуру; ничего не изменено.");return;
    }
    NSArray *colors=BackgroundProbeColors(root);
    if(!colors){BackgroundProbeEnd(@"Неподходящий цвет фона; ничего не изменено.");return;}
    [CATransaction begin];[CATransaction setDisableActions:YES];
    if(!BackgroundProbeLayer){
        BackgroundProbeLayer=[CAGradientLayer layer];
        BackgroundProbeLayer.startPoint=CGPointMake(0,0);
        BackgroundProbeLayer.endPoint=CGPointMake(1,1);
        BackgroundProbeLayer.zPosition=0;
        BackgroundProbeRoot=root;BackgroundProbeAttachedWindow=root.window;
        [root.layer insertSublayer:BackgroundProbeLayer atIndex:0];
        BackgroundProbeEverAttached=YES;
    }
    BackgroundProbeLayer.frame=root.bounds;
    BackgroundProbeLayer.colors=colors;
    [CATransaction commit];
    BackgroundProbeResult=@"Добавлен только нижний цветовой слой. Проверьте его видимость, не предполагая её.";
}
static BOOL IsBackgroundProbeControllerName(NSString *name){
    return [name isEqualToString:@"MusicPlayerLandingMaple.PlayerViewController"];
}
static void BackgroundProbeAppeared(UIViewController *owner){
    if(!YMCNativeGlassBackgroundProbeRunning()||!owner.isViewLoaded||!BackgroundProbeArmingScene||
       owner.view.window.windowScene!=BackgroundProbeArmingScene)return;
    if(BackgroundProbeOwner&&BackgroundProbeOwner!=owner){BackgroundProbeEnd(@"Контейнер плеера изменился.");return;}
    BackgroundProbeOwner=owner;
    BackgroundProbeReconcile(owner.view);
}
static void BackgroundProbeDidLayout(UIViewController *owner){
    if(BackgroundProbeOwner==owner&&owner.isViewLoaded)BackgroundProbeReconcile(owner.view);
}
static void BackgroundProbeWillDisappear(UIViewController *owner){
    if(owner&&BackgroundProbeOwner==owner)BackgroundProbeEnd(@"Штатный плеер закрыт.");
}
static void BackgroundProbeWindowResigned(UIWindow *window){
    // Compare the captured attached key-window, not the owner's current
    // (possibly already nil) view.window. Overlay handoff while awaiting a
    // same-scene appearance is allowed because no key-window is attached.
    if(BackgroundProbeActive&&window&&window==BackgroundProbeAttachedWindow)BackgroundProbeEnd(@"Окно плеера перестало быть активным.");
}
static void BackgroundProbeSceneDeactivated(UIScene *scene){
    // The verified arming scene is known before any player appearance.
    if(BackgroundProbeActive&&scene&&scene==BackgroundProbeArmingScene)BackgroundProbeEnd(@"Сцена плеера перестала быть активной.");
}
static void PlayerMenuDiagnosticStart(void);
static NSString *PlayerMenuDiagnosticReport(void);
BOOL YMCNativeGlassDiagnosticsBegin(void){
    if(!NSThread.isMainThread)return NO;
    if(@available(iOS 26.0,*)){}else{return NO;}
#ifndef YMC_GLASS_TESTING
    if(!YMCNativeGlassDiagnosticsAvailable())return NO;
#endif
    DiagStarted=YES;DiagDeadline=CACurrentMediaTime()+15;
    DiagTargets=[NSMutableDictionary new];DiagScopes=[NSMutableDictionary new];DiagContent=[NSMutableDictionary new];
    DiagRows=[NSMutableDictionary new];DiagAXOnly=[NSMutableDictionary new];DiagContentAXOnly=[NSMutableDictionary new];
    DiagAXState=[NSMapTable weakToStrongObjectsMapTable];
    DiagRootCoverage=[NSMutableDictionary new];DiagViewCoverage=[NSMutableDictionary new];DiagAXCoverage=[NSMutableDictionary new];
    DiagPlayerRowRefreshScans=DiagScans=DiagPlayerScans=DiagBudgetStops=DiagDepthStops=DiagAXUnavailable=DiagAXReads=DiagAXRetries=DiagAXRetryAvailable=0;
    PlayerMenuDiagnosticStart();
    return YES;
}
static NSString *PlayerRowKind(NSDictionary<NSString *,NSArray<UIView *> *> *found){
    NSArray *repeat=found[@"setting_buttons_component_repeat_button"],*lyrics=found[@"setting_buttons_component_lyrics_button"],*shuffle=found[@"setting_buttons_component_shuffle_button"];
    if(repeat.count==1&&lyrics.count==1){
        UIView *r=repeat.firstObject,*l=lyrics.firstObject;
        UIView *dock=YMCNativeGlassPlayerMenuButton(r.window.windowScene);
        if(dock&&dock.superview==r.superview&&dock.superview==l.superview)return @"ymc-row-native-verified";
    }
    if(!repeat.count||!lyrics.count||!shuffle.count)return @"missing-UIView";
    if(repeat.count!=1||lyrics.count!=1||shuffle.count!=1)return @"duplicate";
    UIView *r=repeat.firstObject,*l=lyrics.firstObject,*s=shuffle.firstObject,*parent=r.superview;
    if(!parent||l.superview!=parent||s.superview!=parent)return @"different-parent";
    if(![parent isKindOfClass:UIStackView.class])return @"same-parent-not-stack";
    UIStackView *stack=(UIStackView *)parent;
    if(stack.axis!=UILayoutConstraintAxisHorizontal)return @"stack-not-horizontal";
    NSArray *items=stack.arrangedSubviews;
    if(items.count!=3||items[0]!=r||items[1]!=l||items[2]!=s)return @"stack-other-order-or-items";
    if(![r isKindOfClass:UIControl.class]||![l isKindOfClass:UIControl.class]||![s isKindOfClass:UIControl.class])return @"stack-custom-views";
    CGFloat margins=stack.layoutMarginsRelativeArrangement?stack.layoutMargins.left+stack.layoutMargins.right:0;
    CGFloat spacing=MAX(0,stack.spacing);
    if(stack.bounds.size.width-margins-spacing*3<176)return @"stack-no-room-44";
    if(r.bounds.size.width<44||l.bounds.size.width<44||s.bounds.size.width<44||
        r.bounds.size.height<44||l.bounds.size.height<44||s.bounds.size.height<44)return @"stack-existing-target-small";
    return @"direct-stack-candidate"; // diagnostic only; no row insertion
}
// Inspect only a public explicit array from an already scoped root. No
// accessibilityElementCount/atIndex, labels, values, private AX tree or
// additional layout. Nested arrays cap at 100 entries and depth 14.
static void CountExplicitAX(id node,NSUInteger depth,NSUInteger *budget,NSSet<NSString *> *matchedViews){
    if(!node||!*budget||depth>14)return;
    --*budget; // count every visited array/leaf, including the root.
    Bump(DiagAXCoverage,@"visited");
    if([node isKindOfClass:NSArray.class]){
        Bump(DiagAXCoverage,@"array");
        if(depth>=14)return; // never enumerate inaccessible children.
        NSArray *items=(NSArray *)node;
        NSUInteger count=items.count;
        for(NSUInteger i=0;i<count&&*budget;i++)CountExplicitAX(items[i],depth+1,budget,matchedViews);
    }else if([node isKindOfClass:UIView.class])Bump(DiagAXCoverage,@"UIView");
    else if([node respondsToSelector:@selector(accessibilityIdentifier)]){
        NSString *identifier=[(id<UIAccessibilityIdentification>)node accessibilityIdentifier];
        Bump(DiagAXCoverage,[identifier isKindOfClass:NSString.class]&&identifier.length?@"nonUIView-with-id":@"nonUIView-without-id");
        if(![matchedViews containsObject:identifier?:@""]){
            if([PlayerSettingIDs() containsObject:identifier?:@""])Bump(DiagAXOnly,identifier);
            else if([PlayerContentIDs() containsObject:identifier?:@""])Bump(DiagContentAXOnly,identifier);
        }
    }else Bump(DiagAXCoverage,@"other-object");
}
static void ProbeExplicitAX(UIView *root,NSSet<NSString *> *matchedViews){
    if(!YMCNativeGlassDiagnosticsRunning())return;
    NSNumber *state=[DiagAXState objectForKey:root];
    if(state.integerValue==2)return; // completed or retry exhausted
    BOOL retry=state.integerValue==1;
    [DiagAXState setObject:@2 forKey:root]; // guard any reentrant getter
    if(DiagAXReads<9999)DiagAXReads++;
    if(retry&&DiagAXRetries<9999)DiagAXRetries++;
    NSArray *elements=root.accessibilityElements;
    if(!YMCNativeGlassDiagnosticsRunning())return; // getter may outlast the session
    BOOL missing=!elements||([elements isKindOfClass:NSArray.class]&&!elements.count);
    if(missing||![elements isKindOfClass:NSArray.class]){
        if(DiagAXUnavailable<9999)DiagAXUnavailable++;
        if(missing&&!retry)[DiagAXState setObject:@1 forKey:root];
        return;
    }
    if(retry&&DiagAXRetryAvailable<9999)DiagAXRetryAvailable++;
    // At most one nonempty traversal per weak root, even if the initial
    // property read was nil/empty; the same 100-object/depth-14 cap.
    NSUInteger budget=100;CountExplicitAX(elements,0,&budget,matchedViews);
}
NSString *YMCNativeGlassDiagnosticsReport(void){
    if(!DiagStarted)return @"";
    NSMutableString *report=[NSMutableString stringWithFormat:@"Проверка стекла · %@\nТолько локальные агрегированные счётчики проверок UI (не уникальные кнопки).\nСтекло: %@ · уменьшение прозрачности: %@\nПроходов: %lu · проходов полного корня плеера: %lu · лимит прохода: %lu · глубина: %lu\n",
        YMCNativeGlassDiagnosticsRunning()?@"идёт":@"готово",YMCNativeGlassEnabled()?@"вкл.":@"выкл.",UIAccessibilityIsReduceTransparencyEnabled()?@"вкл.":@"выкл.",
        (unsigned long)DiagScans,(unsigned long)DiagPlayerScans,(unsigned long)DiagBudgetStops,(unsigned long)DiagDepthStops];
    [report appendString:@"\nУстановленные области (вызовы):\n"];
    for(NSString *name in [InstalledScopes.allObjects sortedArrayUsingSelector:@selector(compare:)])
        [report appendFormat:@"%@: %@\n",name,DiagScopes[name]?:@0];
    [report appendString:@"\nОкно/охват корня (счётчики проходов, не доказательство видимости; near-full: ≥85% ширины и высоты окна, ancestor-chain-flags-clear: проверенные флаги hidden/alpha без скрытия):\n"];
    AppendCounts(report,DiagRootCoverage);
    [report appendString:@"\nПосещённые UIView в этих проходах (типы UIKit, наличие ID без его значения):\n"];
    AppendCounts(report,DiagViewCoverage);
    [report appendString:@"\nРазрешённые UI-ID (результаты):\n"];
    for(NSString *identifier in [DiagTargets.allKeys sortedArrayUsingSelector:@selector(compare:)]){
        NSDictionary *row=DiagTargets[identifier];NSMutableArray *parts=[NSMutableArray array];
        for(NSString *key in [row.allKeys sortedArrayUsingSelector:@selector(compare:)])[parts addObject:[NSString stringWithFormat:@"%@ %@",key,row[key]]];
        [report appendFormat:@"%@: %@\n",identifier,[parts componentsJoinedByString:@", "]];
    }
    if(!DiagTargets.count)[report appendString:@"Не обнаружены UIView с разрешёнными ID.\n"];
    [report appendString:@"\nРяд Repeat / Текст / Shuffle:\n"];
    for(NSString *kind in [DiagRows.allKeys sortedArrayUsingSelector:@selector(compare:)])[report appendFormat:@"%@: %@\n",kind,DiagRows[kind]];
    if(!DiagRows.count)[report appendString:@"Полный корень плеера не наблюдался.\n"];
    [report appendFormat:@"Доп. проходов ряда после перестройки: %lu\n",(unsigned long)DiagPlayerRowRefreshScans];
    [report appendString:@"\nЯвные AX без совпавшего UIView в проходе (три известных ID):\n"];
    for(NSString *identifier in [DiagAXOnly.allKeys sortedArrayUsingSelector:@selector(compare:)])[report appendFormat:@"%@: %@\n",identifier,DiagAXOnly[identifier]];
    [report appendString:@"\nСодержимое плеера (только известные UI-ID, тип UIKit и попадание в окно):\n"];
    for(NSString *identifier in [DiagContent.allKeys sortedArrayUsingSelector:@selector(compare:)]){
        NSDictionary *counts=DiagContent[identifier];NSMutableArray *parts=[NSMutableArray array];
        for(NSString *key in [counts.allKeys sortedArrayUsingSelector:@selector(compare:)])[parts addObject:[NSString stringWithFormat:@"%@ %@",key,counts[key]]];
        [report appendFormat:@"%@: %@\n",identifier,[parts componentsJoinedByString:@", "]];
    }
    if(!DiagContent.count)[report appendString:@"Не обнаружены известные UIView текста/обложки/заголовков.\n"];
    [report appendString:@"Явные AX текста/обложки/заголовков без совпавшего UIView в проходе:\n"];
    for(NSString *identifier in [DiagContentAXOnly.allKeys sortedArrayUsingSelector:@selector(compare:)])[report appendFormat:@"%@: %@\n",identifier,DiagContentAXOnly[identifier]];
    if(!DiagContentAXOnly.count)[report appendString:@"Нет совпадений в доступной пробе.\n"];
    [report appendString:@"\nЯвный AX-просмотр (типы объектов, наличие ID без его значения):\n"];
    AppendCounts(report,DiagAXCoverage);
    [report appendFormat:@"Чтений AX-массива: %lu · недоступен/пуст: %lu · повторных чтений: %lu · повторно доступен: %lu. Не более двух чтений на корень, один непустой просмотр. Отсутствие совпадения не доказывает отсутствие элемента или SwiftUI. Тексты/изображения и их значения не читаются.\n",
        (unsigned long)DiagAXReads,(unsigned long)DiagAXUnavailable,(unsigned long)DiagAXRetries,(unsigned long)DiagAXRetryAvailable];
    [report appendString:PlayerMenuDiagnosticReport()];
    return report;
}
static BOOL IsHostContainerName(NSString *name){
    return ([name containsString:@"MusicPlayerLandingMaple"]&&[name containsString:@"PlayerNavBar"])
        || ([name containsString:@"MusicWaveScreenMaple"]&&[name containsString:@"WaveScreenNavigationBar"]);
}
static NSString *Target(UIView *view){
    NSString *identifier=view.accessibilityIdentifier;
    if([IDs() containsObject:identifier ?: @""])return identifier;
    if([PlayerSettingIDs() containsObject:identifier?:@""]&&ActivePlayerRootForView(view))return identifier;
    NSString *name=NSStringFromClass(view.class);
    if([name isEqual:@"MusicLegacyMaple.MiniPlayerCapsuleView"] || [name isEqual:@"_TtC16MusicLegacyMaple21MiniPlayerCapsuleView"])return @"native_mini_player_capsule";
    // Only the specific host button type inside an observed host navigation bar,
    // never all UIButtons, all SwiftUI hosting views or all controls.
    if([view isKindOfClass:UIControl.class] && ([name isEqual:@"MusicCommonUI.HitTestButton"]||[name isEqual:@"_TtC13MusicCommonUI13HitTestButton"])){
        UIView *parent=view.superview;
        for(NSUInteger i=0;parent&&i<6;i++,parent=parent.superview)if(IsHostContainerName(NSStringFromClass(parent.class)))return @"native_player_navigation_button";
    }
    return nil;
}
static BOOL Fits(UIView *v,NSString *idValue){
    CGSize s=v.bounds.size;
    if(!v.window||v.hidden||v.alpha<0.05||!isfinite(s.width)||!isfinite(s.height))return NO;
    if([idValue isEqual:@"native_mini_player_capsule"])return s.width>=100&&s.width<=520&&s.height>=36&&s.height<=100&&s.width/s.height>=2;
    return s.width>=26&&s.height>=26&&s.width<=320&&s.height<=110&&s.width/s.height>=.45&&s.width/s.height<=5;
}
static BOOL ExistingGlass(UIView *v,UIView *ours,NSUInteger depth){
    if(depth>4)return NO;
    for(UIView *child in v.subviews){
        if(child==ours)continue;
        NSString *name=NSStringFromClass(child.class);
        if([name containsString:@"LiquidGlassBackgroundView"])return YES;
        if(@available(iOS 26.0,*))if([child isKindOfClass:UIVisualEffectView.class]&&[((UIVisualEffectView *)child).effect isKindOfClass:UIGlassEffect.class])return YES;
        if(ExistingGlass(child,ours,depth+1))return YES;
    }
    return NO;
}
// Do not put a second independent lens over a parent capsule/material.
// Inspect only the bounded ancestors of an already allowlisted target.
static BOOL AncestorLens(UIView *view){
    if(@available(iOS 26.0,*)){
        UIView *childOnPath=view,*parent=view.superview;
        for(NSUInteger depth=0;parent&&depth<14;depth++,childOnPath=parent,parent=parent.superview){
            if([parent isKindOfClass:UIVisualEffectView.class]&&[((UIVisualEffectView *)parent).effect isKindOfClass:UIGlassEffect.class])return YES;
            YMCGlassState *state=objc_getAssociatedObject(parent,&kStyleState);
            if(state.added.superview==parent||[state.backgroundEffectView.effect isKindOfClass:UIGlassEffect.class])return YES;
            if([parent isKindOfClass:UIButton.class]&&[((UIButton *)parent).configuration.background.visualEffect isKindOfClass:UIGlassEffect.class])return YES;
            NSUInteger siblings=0;
            for(UIView *sibling in parent.subviews){
                if(++siblings>32)break;
                if(sibling==childOnPath||sibling.hidden||sibling.alpha<.05||![sibling isKindOfClass:UIVisualEffectView.class])continue;
                if(![((UIVisualEffectView *)sibling).effect isKindOfClass:UIGlassEffect.class])continue;
                CGRect a=sibling.frame,b=parent.bounds;
                if(fabs(a.origin.x-b.origin.x)<3&&fabs(a.origin.y-b.origin.y)<3&&
                   fabs(a.size.width-b.size.width)<3&&fabs(a.size.height-b.size.height)<3)return YES;
            }
            if(parent==view.window)break;
        }
    }
    return NO;
}
static BOOL HasForeground(UIView *v,NSUInteger depth) {
    if(depth>3)return NO;
    if([v isKindOfClass:UIButton.class]) {
        UIButton *b=(UIButton *)v;return b.currentImage!=nil||b.currentTitle.length>0||b.configuration.image!=nil||b.configuration.title.length>0;
    }
    for(UIView *sub in v.subviews){
        if(sub.hidden||sub.alpha<.05||[sub isKindOfClass:UIVisualEffectView.class])continue;
        if([sub isKindOfClass:UILabel.class]||[sub isKindOfClass:UIImageView.class]||HasForeground(sub,depth+1))return YES;
    }
    return NO;
}
static UIVisualEffectView *FullSizeBlur(UIView *view) {
    for(UIView *v in view.subviews){
        if(![v isKindOfClass:UIVisualEffectView.class]||v.hidden)continue;
        UIVisualEffectView *effect=(UIVisualEffectView *)v;
        CGRect f=v.frame,b=view.bounds;
        if([effect.effect isKindOfClass:UIBlurEffect.class]&&fabs(f.size.width-b.size.width)<3&&fabs(f.size.height-b.size.height)<3&&fabs(f.origin.x-b.origin.x)<3&&fabs(f.origin.y-b.origin.y)<3)return effect;
    }
    return nil;
}
static UIGlassEffect *NewGlass(UIColor *color) API_AVAILABLE(ios(26.0)){
    UIGlassEffect *glass=[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
    // Passive so the real host control owns interaction and highlight semantics.
    glass.interactive=NO;
    if(color){
        CGFloat r=0,g=0,b=0,a=0,w=0;
        BOOL rgb=[color getRed:&r green:&g blue:&b alpha:&a];
        if(!rgb&&[color getWhite:&w alpha:&a])r=g=b=w;
        // Preserve the host's colored fills. Neutral materials remain system glass.
        CGFloat spread=MAX(r,MAX(g,b))-MIN(r,MIN(g,b));
        if(a>.08&&spread>.12)glass.tintColor=[color colorWithAlphaComponent:MIN(a,.75)];
    }
    return glass;
}
static BOOL ColorMatches(UIColor *a,UIColor *b){
    if(a==b)return YES;
    if(!a||!b)return NO;
    if([a isEqual:b])return YES;
    CGFloat ar,ag,ab,aa,br,bg,bb,ba;
    if([a getRed:&ar green:&ag blue:&ab alpha:&aa]&&[b getRed:&br green:&bg blue:&bb alpha:&ba]){
        if(aa<.001&&ba<.001)return YES;
        return fabs(ar-br)<.001&&fabs(ag-bg)<.001&&fabs(ab-bb)<.001&&fabs(aa-ba)<.001;
    }
    return NO;
}
static BOOL EffectMatches(UIVisualEffect *a,UIVisualEffect *b){
    if(a==b)return YES;
    if(!a||!b)return NO;
    if(a==b||[a isEqual:b])return YES;
    // UIKit copies value-like effects when configurations are reassigned,
    // including on a title/image update by the host. Compare the public
    // effect attributes rather than requiring identical object identity.
    if(@available(iOS 26.0,*))if([a isKindOfClass:UIGlassEffect.class]&&[b isKindOfClass:UIGlassEffect.class]){
        UIGlassEffect *x=(UIGlassEffect *)a,*y=(UIGlassEffect *)b;
        return x.interactive==y.interactive&&ColorMatches(x.tintColor,y.tintColor);
    }
    return NO;
}
static BOOL ConfigGeometryOwned(UIButton *button,YMCGlassState *state) {
    UIButtonConfiguration *config=button.configuration;
    return config&&!config.background.image&&!config.background.customView&&
        config.cornerStyle==state.configuredCornerStyle&&
        fabs(config.background.cornerRadius-state.configuredBackgroundRadius)<.01&&
        fabs(button.layer.cornerRadius-state.configuredLayerRadius)<.01;
}
static char kMiniRim;
static NSHashTable<UIView *> *RimOwners;
static void MiniRim(UIView *v,BOOL show);
static void Restore(UIView *v){
    if(objc_getAssociatedObject(v,&kMiniRim))MiniRim(v,NO);
    YMCGlassState *s=objc_getAssociatedObject(v,&kStyleState);if(!s)return;
    if(s.configuredButton&&[v isKindOfClass:UIButton.class]){
        UIButton *b=(UIButton *)v;
        if(ConfigGeometryOwned(b,s)&&EffectMatches(b.configuration.background.visualEffect,s.appliedEffect)&&
           ColorMatches(b.configuration.background.backgroundColor,s.appliedConfigBackground)&&
           ColorMatches(b.configuration.baseBackgroundColor,s.appliedBaseColor)){
            // Preserve any native state/title/icon changes made while glass was enabled.
            UIButtonConfiguration *current=[b.configuration copy];
            UIBackgroundConfiguration *background=[current.background copy];
            background.visualEffect=s.oldEffect;
            if(ColorMatches(background.backgroundColor,s.appliedConfigBackground))background.backgroundColor=s.oldConfigBackground;
            if(ColorMatches(current.baseBackgroundColor,s.appliedBaseColor))current.baseBackgroundColor=s.oldBaseColor;
            current.background=background;b.configuration=current;
        }
    }
    if(s.backgroundEffectView&&(!s.playerSetting||s.backgroundEffectView.superview==v)&&
       EffectMatches(s.backgroundEffectView.effect,s.appliedEffect))s.backgroundEffectView.effect=s.oldEffect;
    // Never detach an overlay the host has already moved into a different owner.
    if(s.added.superview==v)[s.added removeFromSuperview];
    if(s.clearedBackground&&[v.backgroundColor isEqual:UIColor.clearColor])v.backgroundColor=s.oldBackground;
    objc_setAssociatedObject(v,&kStyleState,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
// Only retire the material owned by this tweak; do not mutate a foreign
// view or infer a target from its shape, position, label or accessibility text.
static void RestorePlayerRowForRoot(UIView *root){
    for(UIView *v in Styled.allObjects){
        YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
        if(state.playerSetting&&(!root||state.playerScope==root))Restore(v);
    }
}
static void PrunePlayerRowStyles(void){
    for(UIView *v in Styled.allObjects){
        YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
        if(!state.playerSetting)continue;
        NSString *identifier=v.accessibilityIdentifier;
        if(![PlayerSettingIDs() containsObject:identifier?:@""]||
           !state.playerScope || ActivePlayerRootForView(v)!=state.playerScope ||
           !NativeGlassAllowed()||UIAccessibilityDarkerSystemColorsEnabled()||!Fits(v,identifier)||
           ([v isKindOfClass:UIControl.class]&&!((UIControl *)v).enabled))Restore(v);
    }
}
static void DeactivatePlayerRoot(UIView *root){
    if(!root)return;
    [ActivePlayerRoots removeObject:root];
    RestorePlayerRowForRoot(root);
}
static void Record(UIView *v,YMCGlassState *s,NSString *identifier,NSString *strategy){
    s.playerSetting=[PlayerSettingIDs() containsObject:identifier?:@""];
    if(s.playerSetting)s.playerScope=ActivePlayerRootForView(v);
    objc_setAssociatedObject(v,&kStyleState,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if(!Styled)Styled=[NSHashTable weakObjectsHashTable];[Styled addObject:v];
    if(!Logged)Logged=[NSMutableSet new];
    NSString *entry=[NSString stringWithFormat:@"%@ · %@",identifier,strategy];
    if(![Logged containsObject:entry]){[Logged addObject:entry];if(Log)Log([@"native glass: " stringByAppendingString:entry]);}
}
// Only our passive color layer. No host image, player delegate or audio mutation.
static UIView *RimContainer(UIView *v){
    return [v isKindOfClass:UIVisualEffectView.class] ? ((UIVisualEffectView *)v).contentView : v;
}
static BOOL CapsuleHasMaterial(UIView *v){
    if([v isKindOfClass:UIVisualEffectView.class])return YES;
    if(@available(iOS 26.0,*)){
        if([v isKindOfClass:UIButton.class] &&
           [((UIButton *)v).configuration.background.visualEffect isKindOfClass:UIGlassEffect.class])return YES;
    }
    return ExistingGlass(v,nil,0);
}
// Concept credit: Aura for Spotify, © 2026 fuckmmw. Independent MIT implementation.
// https://github.com/fuckmmw-afk/aura-spotify
@interface YMCPlaybackWash : UIView
@property(nonatomic,weak) UIView *owner;
@property(nonatomic,strong) UIColor *painted;
@property(nonatomic) BOOL flowing;
@property(nonatomic) BOOL badge, rim;
@end

static NSHashTable<YMCPlaybackWash *> *Washes;
static NSTimer *WashTimer;
static __weak MPMediaItemArtwork *LastArtwork;
static UIColor *LastAccent;
static BOOL DidSampleArtwork;

@implementation YMCPlaybackWash
+ (Class)layerClass { return CAGradientLayer.class; }
- (void)layoutSubviews {
    [super layoutSubviews];
    if(!self.rim)return;
    CAShapeLayer *mask=(CAShapeLayer *)self.layer.mask;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    mask.frame=self.bounds;
    CGRect path=CGRectInset(self.bounds,1.75,1.75);
    mask.path=CGRectIsEmpty(path)?NULL:[UIBezierPath bezierPathWithRoundedRect:path cornerRadius:path.size.height/2].CGPath;
    [CATransaction commit];
}
- (BOOL)eligible {
    UIView *v=self.owner;
    if(!self.window || !v || ![self isDescendantOfView:v] ||
       self.window.windowScene.activationState!=UISceneActivationStateForegroundActive ||
       !NativeGlassAllowed() || UIAccessibilityDarkerSystemColorsEnabled()) return NO;
    if(self.rim && (self.superview!=RimContainer(v) || !Fits(v,@"native_mini_player_capsule") || !CapsuleHasMaterial(v)))return NO;
    NSString *key=self.badge ? nil : Target(v);
    if(!self.badge && ![key isEqual:@"native_mini_player_capsule"] && ![PlayerSettingIDs() containsObject:key ?: @""])return NO;
    for(UIView *a=self; a; a=a.superview) if(a.hidden || a.alpha<.05)return NO;
    return CGRectIntersectsRect([v convertRect:v.bounds toView:self.window], self.window.bounds);
}
- (void)paint:(UIColor *)accent moving:(BOOL)moving {
    moving=accent && moving;
    if(self.painted==accent && self.flowing==moving && (!moving || [self.layer animationForKey:@"ymc.flow"]))return;
    self.painted=accent; self.flowing=moving;
    CAGradientLayer *g=(CAGradientLayer *)self.layer;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    if(!accent){
        g.colors=nil;
    } else {
        g.startPoint=CGPointMake(0,.2); g.endPoint=CGPointMake(1,.8);
        CGFloat edge=self.rim ? .97 : (self.badge ? .36 : .17);
        g.colors=@[(id)[accent colorWithAlphaComponent:edge].CGColor,
                   (id)[accent colorWithAlphaComponent:(self.rim ? .36 : .025)].CGColor,
                   (id)[accent colorWithAlphaComponent:(self.rim ? .84 : (self.badge ? .32 : .12))].CGColor];
        g.locations=@[@0,@0.5,@1];
    }
    if(!accent || !moving) [g removeAnimationForKey:@"ymc.flow"];
    else if(![g animationForKey:@"ymc.flow"]){
        CABasicAnimation *a=[CABasicAnimation animationWithKeyPath:@"locations"];
        a.fromValue=@[@0,@0.22,@1]; a.toValue=@[@0,@0.78,@1];
        a.duration=6; a.autoreverses=YES; a.repeatCount=HUGE_VALF;
        a.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [g addAnimation:a forKey:@"ymc.flow"];
    }
    [CATransaction commit];
}
+ (void)tick {
    NSArray<YMCPlaybackWash *> *views=Washes.allObjects;
    BOOL visible=NO;
    for(YMCPlaybackWash *w in views) if(w.eligible){visible=YES;break;}
    NSDictionary *info=visible ? MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo : nil;
    MPMediaItemArtwork *art=info[MPMediaItemPropertyArtwork];
    if(![art isKindOfClass:MPMediaItemArtwork.class])art=nil;
    if(!art || art!=LastArtwork || !DidSampleArtwork){
        LastArtwork=art; LastAccent=nil; DidSampleArtwork=NO;
        if(art){
            UIImage *image=[art imageWithSize:CGSizeMake(48,48)];
            if(image.CGImage){
                DidSampleArtwork=YES;
                YMCAuraPalette palette=YMCAuraColors(image);
                if(palette.chromatic)LastAccent=YMCAuraColor(palette.accent);
            }
        }
    }
    NSNumber *rate=info[MPNowPlayingInfoPropertyPlaybackRate];
    NSProcessInfo *p=NSProcessInfo.processInfo;
    YMCAuraPlaybackMode mode=YMCAuraPlayback((YMCAuraMotionState){
        .consent=NativeGlassAllowed(), .hasArtwork=LastAccent!=nil, .visible=visible,
        .foreground=visible, .active=NO,
        .reduceMotion=UIAccessibilityIsReduceMotionEnabled(), .lowPower=p.lowPowerModeEnabled,
        .seriousThermalState=p.thermalState>=NSProcessInfoThermalStateSerious}, [rate isKindOfClass:NSNumber.class] ? rate.doubleValue : 0);
    for(YMCPlaybackWash *w in views)[w paint:(mode!=YMCWashNone && w.eligible) ? LastAccent : nil moving:mode==YMCWashMoving];
    if(!views.count){[WashTimer invalidate]; WashTimer=nil;}
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if(!self.window){
        [Washes removeObject:self]; [self paint:nil moving:NO];
        if(!Washes.count){[WashTimer invalidate]; WashTimer=nil; LastAccent=nil; LastArtwork=nil;}
        return;
    }
    if(!Washes){
        Washes=[NSHashTable weakObjectsHashTable];
        for(NSNotificationName name in @[UIAccessibilityReduceMotionStatusDidChangeNotification,
                UIAccessibilityDarkerSystemColorsStatusDidChangeNotification,
                NSProcessInfoPowerStateDidChangeNotification, NSProcessInfoThermalStateDidChangeNotification,
                UIApplicationDidBecomeActiveNotification, UISceneDidActivateNotification]){
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *event){ if(Washes.count)[YMCPlaybackWash tick]; }];
        }
        [NSNotificationCenter.defaultCenter addObserverForName:UISceneWillDeactivateNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
                for(YMCPlaybackWash *w in Washes.allObjects)
                    if(w.window.windowScene==event.object)[w paint:nil moving:NO];
            }];
    }
    [Washes addObject:self];
    if(!WashTimer){
        WashTimer=[NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *t){
            [YMCPlaybackWash tick];
        }];
        WashTimer.tolerance=.15;
        dispatch_async(dispatch_get_main_queue(), ^{ [YMCPlaybackWash tick]; });
    }
}
@end

// Overlay just the inner rim of the existing mini capsule. No second effect,
// no replacement of the glass and no changes to foreground or target geometry.
static void MiniRim(UIView *v,BOOL show){
    YMCPlaybackWash *rim=objc_getAssociatedObject(v,&kMiniRim);
    UIView *container=RimContainer(v);
    if(!show || !NativeGlassAllowed() || UIAccessibilityDarkerSystemColorsEnabled()){
        if(rim.superview==container || [rim isDescendantOfView:v])[rim removeFromSuperview];
        objc_setAssociatedObject(v,&kMiniRim,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [RimOwners removeObject:v];
        return;
    }
    if(!rim){
        rim=[[YMCPlaybackWash alloc]initWithFrame:v.bounds];
        rim.rim=YES;rim.owner=v;rim.userInteractionEnabled=NO;rim.accessibilityElementsHidden=YES;
        rim.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        CAShapeLayer *mask=[CAShapeLayer layer];
        mask.fillColor=UIColor.clearColor.CGColor;mask.strokeColor=UIColor.whiteColor.CGColor;
        mask.lineWidth=2.5;rim.layer.mask=mask;
        objc_setAssociatedObject(v,&kMiniRim,rim,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if(!RimOwners)RimOwners=[NSHashTable weakObjectsHashTable];
        [RimOwners addObject:v];
    }
    if(!rim.superview)[container addSubview:rim];
    if(rim.superview!=container)return;
    if(!CGRectEqualToRect(rim.frame,container.bounds))rim.frame=container.bounds;
    if(container.subviews.lastObject!=rim)[container bringSubviewToFront:rim];
}

static UIVisualEffectView *MaterialFor(UIView *v,UIGlassEffect *glass,CGFloat radius,BOOL capsule) API_AVAILABLE(ios(26.0)){
    UIVisualEffectView *material=[[UIVisualEffectView alloc]initWithEffect:glass];
    material.frame=v.bounds;
    material.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    material.layer.cornerRadius=MAX(0,MIN(radius,MIN(v.bounds.size.width,v.bounds.size.height)/2));
    material.layer.cornerCurve=capsule?kCACornerCurveCircular:kCACornerCurveContinuous;
    material.clipsToBounds=YES;material.userInteractionEnabled=NO;material.accessibilityElementsHidden=YES;
    NSString *scope=Target(v);
    if([scope isEqual:@"native_mini_player_capsule"] || [PlayerSettingIDs() containsObject:scope ?: @""]){
        YMCPlaybackWash *wash=[[YMCPlaybackWash alloc] initWithFrame:material.contentView.bounds];
        wash.owner=v; wash.userInteractionEnabled=NO; wash.accessibilityElementsHidden=YES;
        wash.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [material.contentView addSubview:wash];
    }
    return material;
}
static void YMCStyleNativeControl(UIView *v){
    if(@available(iOS 26.0,*)){
        if(!NativeGlassAllowed()){Restore(v);return;}
        NSString *identifier=Target(v);
        if(!identifier){
            if(YMCNativeGlassDiagnosticsRunning()&&[PlayerSettingIDs() containsObject:v.accessibilityIdentifier?:@""])
                NoteOutcome(v.accessibilityIdentifier,YMCGlassOutcomeOutsideScope);
            Restore(v);return;
        }
        // Preserve the original player controls when Increase Contrast is on.
        // Use only the existing scoped player allowlist and the owned style state.
        if ([PlayerSettingIDs() containsObject:identifier] && UIAccessibilityDarkerSystemColorsEnabled()) {
            Restore(v);
            return;
        }
        if(!Fits(v,identifier)){NoteOutcome(identifier,YMCGlassOutcomeSize);Restore(v);return;}
        if([v isKindOfClass:UIControl.class]&&!((UIControl *)v).enabled){NoteOutcome(identifier,YMCGlassOutcomeDisabled);Restore(v);return;}
        if(AncestorLens(v)){NoteOutcome(identifier,YMCGlassOutcomeAncestor);Restore(v);return;}
        YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
        if(state){
            if(state.added){
                // UIKit may rebuild a button's background hierarchy. A strong
                // reference is not proof our clipped material still backs v.
                // Relinquish this pass instead of resizing a detached (or
                // reparented) view and leaving the button's native fill clear.
                if(state.added.superview!=v){NoteOutcome(identifier,YMCGlassOutcomeHostChanged);Restore(v);return;}
                if(ExistingGlass(v,state.added,0)){
                    NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative);Restore(v);
                    if([identifier isEqual:@"native_mini_player_capsule"])MiniRim(v,YES);
                    return;
                }
                if(state.configuredButton){
                    UIButton *button=(UIButton *)v;
                    UIButtonConfiguration *current=button.configuration;
                    // Host replaced its backplate or geometry independently
                    // of our cleared colors. Retire only the overlay; don't
                    // restore stale material fields or guess the new shape.
                    if(!ConfigGeometryOwned(button,state)){NoteOutcome(identifier,YMCGlassOutcomeHostChanged);Restore(v);return;}
                    if(!current||!EffectMatches(current.background.visualEffect,state.appliedEffect)||
                        !ColorMatches(current.background.backgroundColor,state.appliedConfigBackground)||
                        !ColorMatches(current.baseBackgroundColor,state.appliedBaseColor)){
                        Restore(v);state=nil; // host supplied new material, apply to new native state
                    }
                }
                if(state){
                    state.added.frame=v.bounds;
                    CGFloat half=MIN(v.bounds.size.width,v.bounds.size.height)/2;
                    state.added.layer.cornerRadius=(state.configuredButton&&!state.configuredCapsule)?MIN(state.configuredRadius,half):half;
                    NoteOutcome(identifier,YMCGlassOutcomeRetained);return;
                }
            }
            if(state.backgroundEffectView&&(!state.playerSetting||state.backgroundEffectView.superview==v)&&
               EffectMatches(state.backgroundEffectView.effect,state.appliedEffect)){NoteOutcome(identifier,YMCGlassOutcomeRetained);return;}
            // Host supplied a new appearance; never restore a stale configuration.
            Restore(v);
        }
        BOOL mini=[identifier isEqual:@"native_mini_player_capsule"];
        if(mini ? CapsuleHasMaterial(v) : ExistingGlass(v,nil,0)){
            if(mini)MiniRim(v,YES);
            NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative);return;
        }
        if(objc_getAssociatedObject(v,&kMiniRim))MiniRim(v,NO);
        if([v isKindOfClass:UIButton.class]){
            UIButton *b=(UIButton *)v;UIButtonConfiguration *configuration=b.configuration;
            if(configuration&&[configuration.background.visualEffect isKindOfClass:UIGlassEffect.class]){NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative);return;}
            // An explicit host image/custom background owns the backplate;
            // an inserted effect behind it would be obscured or alter it.
            if(configuration&&(configuration.background.image||configuration.background.customView)){NoteOutcome(identifier,YMCGlassOutcomeCustom);return;}
            if(configuration){
                state=[YMCGlassState new];state.configuredButton=YES;
                state.oldEffect=configuration.background.visualEffect;
                state.oldBaseColor=configuration.baseBackgroundColor;
                state.oldConfigBackground=configuration.background.backgroundColor;
                UIButtonConfiguration *changed=[configuration copy];UIBackgroundConfiguration *background=[configuration.background copy];
                UIColor *base=configuration.baseBackgroundColor?:background.backgroundColor?:b.backgroundColor;
                UIGlassEffect *glass=NewGlass(base);
                state.configuredCapsule=configuration.cornerStyle==UIButtonConfigurationCornerStyleCapsule;
                state.configuredCornerStyle=configuration.cornerStyle;
                state.configuredBackgroundRadius=configuration.background.cornerRadius;
                state.configuredLayerRadius=v.layer.cornerRadius;
                // UIButtonConfiguration does not clip visual effects to its cornerStyle.
                // Keep the native button's shape and put one clipped, non-interactive
                // material behind its normal content instead.
                state.configuredRadius=MAX(configuration.background.cornerRadius,v.layer.cornerRadius);
                if(!state.configuredCapsule&&state.configuredRadius<=0){NoteOutcome(identifier,YMCGlassOutcomeUnknownShape);return;} // avoid guessing
                CGFloat half=MIN(v.bounds.size.width,v.bounds.size.height)/2;
                CGFloat radius=state.configuredCapsule?half:MIN(state.configuredRadius,half);
                state.added=MaterialFor(v,glass,radius,state.configuredCapsule);
                background.visualEffect=nil;background.backgroundColor=UIColor.clearColor;
                changed.background=background;changed.baseBackgroundColor=UIColor.clearColor;
                Record(v,state,identifier,@"clipped native configuration");b.configuration=changed;
                state.appliedEffect=b.configuration.background.visualEffect;
                state.appliedBaseColor=b.configuration.baseBackgroundColor;
                state.appliedConfigBackground=b.configuration.background.backgroundColor;
                [v insertSubview:state.added atIndex:0];NoteOutcome(identifier,YMCGlassOutcomeConfigured);return;
            }
            if([b backgroundImageForState:UIControlStateNormal]){NoteOutcome(identifier,YMCGlassOutcomeCustom);return;}
        }
        UIVisualEffectView *existing=FullSizeBlur(v);
        if(existing){
            state=[YMCGlassState new];state.backgroundEffectView=existing;state.oldEffect=existing.effect;
            state.appliedEffect=NewGlass(v.backgroundColor);Record(v,state,identifier,@"existing material");existing.effect=state.appliedEffect;NoteOutcome(identifier,YMCGlassOutcomeExistingMaterial);return;
        }
        // Never paint over a custom-drawn bitmap/layer. Only insert under a
        // real foreground UIKit button/icon/label hierarchy.
        if(v.layer.contents){NoteOutcome(identifier,YMCGlassOutcomeCustom);return;}
        if(!HasForeground(v,0)){NoteOutcome(identifier,YMCGlassOutcomeNoForeground);return;}
        if([v isKindOfClass:UIVisualEffectView.class]){NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative);return;}
        state=[YMCGlassState new];state.oldBackground=v.backgroundColor;state.clearedBackground=v.backgroundColor!=nil;
        UIGlassEffect *glass=NewGlass(v.backgroundColor);
        UIVisualEffectView *material=MaterialFor(v,glass,MIN(v.bounds.size.width,v.bounds.size.height)/2,YES);
        state.added=material;Record(v,state,identifier,@"behind foreground");
        if(state.clearedBackground)v.backgroundColor=UIColor.clearColor;
        [v insertSubview:material atIndex:0];NoteOutcome(identifier,YMCGlassOutcomeForeground);
    }
}
static void Scan(UIView *v,NSUInteger depth,NSUInteger *budget,NSMutableDictionary<NSString *,NSMutableArray<UIView *> *> *rowViews,NSMutableSet<NSString *> *contentViews) {
    if(!v||!*budget||v.hidden||v.alpha<.05)return;
    if(depth>14){if(YMCNativeGlassDiagnosticsRunning()&&DiagDepthStops<9999)DiagDepthStops++;return;}
    --*budget;
    if(rowViews){
        NSString *identifier=v.accessibilityIdentifier;
        NoteVisitedView(v,identifier);
        if([PlayerSettingIDs() containsObject:identifier?:@""]&&InKnownPlayerRoot(v)){
            NSMutableArray *same=rowViews[identifier];
            if(!same){same=[NSMutableArray new];rowViews[identifier]=same;}
            if(same.count<2)[same addObject:v]; // only enough to detect ambiguity
        }
        if([PlayerContentIDs() containsObject:identifier?:@""]&&InKnownPlayerRoot(v)){
            [contentViews addObject:identifier];
            NotePlayerContent(v,identifier);
        }
    }
    YMCStyleNativeControl(v);
    YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
    for(UIView *child in v.subviews.copy){if(!*budget)break;if(child!=state.added)Scan(child,depth+1,budget,rowViews,contentViews);}
}
// The host may instantiate its row well after the final controller
// layout callback. Follow up only on the current fullscreen owner, at the
// existing monitor's cadence; do not run a new general app-wide scanner.
static void ScanPlayerRow(UIView *v,NSUInteger depth,NSUInteger *budget){
    if(!v||!*budget||depth>14||v.hidden||v.alpha<.05)return;
    --*budget;
    if([PlayerSettingIDs() containsObject:v.accessibilityIdentifier?:@""])YMCStyleNativeControl(v);
    YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
    for(UIView *child in v.subviews.copy){
        if(!*budget)break;
        if(child!=state.added)ScanPlayerRow(child,depth+1,budget);
    }
}
static void RefreshPlayerRow(UIView *root){
    PrunePlayerRowStyles();
    if(!root||ActivePlayerRootForView(root)!=root||!NativeGlassAllowed()||
       UIAccessibilityDarkerSystemColorsEnabled())return;
    if(YMCNativeGlassDiagnosticsRunning()&&DiagPlayerRowRefreshScans<9999)DiagPlayerRowRefreshScans++;
    NSUInteger budget=900;
    ScanPlayerRow(root,0,&budget);
}
static void PlayerMenuReconcile(UIView *root);
void YMCNativeGlassStyleTree(UIView *root){
    if(!NSThread.isMainThread)return;
    RememberRoot(root);
    PlayerMenuReconcile(root);
    if(!NativeGlassAllowed())return;
    PrunePlayerRowStyles();
    BOOL diagnostic=YMCNativeGlassDiagnosticsRunning();
    BOOL player=diagnostic&&[KnownPlayerRoots containsObject:root];
    if(diagnostic&&DiagScans<9999)DiagScans++;
    if(player){if(DiagPlayerScans<9999)DiagPlayerScans++;NoteRootCoverage(root);}
    NSMutableDictionary *rowViews=player?[NSMutableDictionary new]:nil;
    NSMutableSet *contentViews=player?[NSMutableSet new]:nil;
    NSUInteger budget=900;Scan(root,0,&budget,rowViews,contentViews);
    if(diagnostic&&!budget&&DiagBudgetStops<9999)DiagBudgetStops++;
    if(player&&YMCNativeGlassDiagnosticsRunning()){
        Bump(DiagRows,PlayerRowKind(rowViews));
        [contentViews addObjectsFromArray:rowViews.allKeys];
        ProbeExplicitAX(root,contentViews);
    }
}
static void RefreshNativeGlass(void){
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{RefreshNativeGlass();});return;}
    if(!NativeGlassAllowed()){
        if(BackgroundProbeActive)BackgroundProbeEnd(@"Системные параметры или стекло изменены.");
        for(UIView *v in RimOwners.allObjects)MiniRim(v,NO);
        for(UIView *v in Styled.allObjects)Restore(v);
        return;
    }
    for(UIView *v in RimOwners.allObjects)YMCStyleNativeControl(v);
    for(UIView *v in Styled.allObjects)YMCStyleNativeControl(v);
    for(UIView *root in KnownRoots.allObjects)if(root.window)YMCNativeGlassStyleTree(root);
}
void YMCSetNativeGlassEnabled(BOOL enabled){
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{YMCSetNativeGlassEnabled(enabled);});return;}
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kGlassEnabled];
    RefreshNativeGlass();
}
#ifdef YMC_GLASS_TESTING
void YMCNativeGlassTestSetReduceTransparency(BOOL reduced){
    TestTransparency=reduced?1:0;
    RefreshNativeGlass();
}
void YMCNativeGlassTestMarkPlayerScope(UIView *root){
    if(!FixturePlayerRoots)FixturePlayerRoots=[NSHashTable weakObjectsHashTable];
    [FixturePlayerRoots addObject:root];ActivatePlayerRoot(root);
}
void YMCNativeGlassTestFinishDiagnostics(void){DiagDeadline=0;}
void YMCNativeGlassTestBackgroundProbeEnable(BOOL enable){
    if(!enable&&BackgroundProbeActive)BackgroundProbeEnd(@"Test ended.");
    BackgroundProbeTestGate=enable;BackgroundProbeTestReduced=enable?0:-1;BackgroundProbeTestContrast=enable?0:-1;
}
void YMCNativeGlassTestBackgroundProbeReconcile(UIView *root){if(BackgroundProbeTestGate)BackgroundProbeReconcile(root);}
void YMCNativeGlassTestBackgroundProbeAppear(UIViewController *owner){if(BackgroundProbeTestGate)BackgroundProbeAppeared(owner);}
void YMCNativeGlassTestBackgroundProbeDisappear(UIViewController *owner){if(BackgroundProbeTestGate)BackgroundProbeWillDisappear(owner);}
void YMCNativeGlassTestBackgroundProbeWindowResigned(UIWindow *window){if(BackgroundProbeTestGate)BackgroundProbeWindowResigned(window);}
void YMCNativeGlassTestBackgroundProbeSceneDeactivated(UIScene *scene){if(BackgroundProbeTestGate)BackgroundProbeSceneDeactivated(scene);}
void YMCNativeGlassTestBackgroundProbeReduceMotion(BOOL reduced){
    BackgroundProbeTestReduced=reduced?1:0;
    if(reduced&&BackgroundProbeActive)BackgroundProbeEnd(@"Системные параметры запретили пробу.");
}
uint64_t YMCNativeGlassTestBackgroundProbeGeneration(void){return BackgroundProbeGeneration;}
void YMCNativeGlassTestBackgroundProbeExpire(uint64_t generation){
    if(BackgroundProbeTestGate)BackgroundProbeExpireGeneration(generation);
}
void YMCNativeGlassTestBackgroundProbeContrast(BOOL contrast){
    BackgroundProbeTestContrast=contrast?1:0;
    if(contrast&&BackgroundProbeActive)BackgroundProbeEnd(@"Системные параметры запретили пробу.");
}
NSUInteger YMCNativeGlassTestCountExplicitAX(id root){
    // Independent test-only traversal with no real accessibility tree.
    NSUInteger budget=100;CountExplicitAX(root,0,&budget,[NSSet set]);
    return 100-budget;
}
#endif
// Exact fullscreen player only. Never rearrange host controls.
static __weak UIView *PlayerMenuRoot;
static NSString *PlayerMenuLastReason;
static YMCSlotStability SlotStability;
static YMCPlayerGlassRefresh PlayerRowRefresh;
static NSTimer *PlayerMenuMonitor;
static BOOL (^PlayerMenuReady)(UIWindowScene *);
static void (^PlayerMenuOpen)(UIWindowScene *);
static void (^PlayerMenuChanged)(void);
@interface YMCPlayerMenuMount : NSObject
@property(nonatomic,weak) UIView *root;
@property(nonatomic,strong) UIButton *button;
@property(nonatomic) BOOL verified;
@end
@implementation YMCPlayerMenuMount
@end
static YMCPlayerMenuMount *PlayerMenuMount;
static BOOL PlayerMenuFrame(UIView *root,CGRect *frame){
    UIWindow *w=root.window;
    if(!root || root!=PlayerMenuRoot || !w || !w.isKeyWindow || w.windowLevel!=UIWindowLevelNormal ||
       w.windowScene.activationState!=UISceneActivationStateForegroundActive ||
       ![root isMemberOfClass:UIView.class] || root.traitCollection.userInterfaceIdiom!=UIUserInterfaceIdiomPhone ||
       !PlayerMenuReady || !PlayerMenuOpen || !PlayerMenuReady(w.windowScene))return NO;
    for(UIView *v=root;v;v=v.superview){
        if(v.hidden||v.alpha<.98||!v.userInteractionEnabled||v.accessibilityElementsHidden||
           !CGAffineTransformIsIdentity(v.transform)||!CATransform3DIsIdentity(v.layer.transform))return NO;
        CALayer *shown=v.layer.presentationLayer;
        if(shown && (shown.opacity<.98 || !CATransform3DIsIdentity(shown.transform) ||
           fabs(shown.position.x-v.layer.position.x)>1 || fabs(shown.position.y-v.layer.position.y)>1))return NO;
    }
    CGRect b=root.bounds, r=[root convertRect:b toView:w];
    BOOL full=CGRectEqualToRect(b,w.bounds)&&CGRectEqualToRect(r,w.bounds);
    BOOL version=[[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] isEqual:@"823"];
    YMCMenuRect slot;
    if(!YMCPlayerSlot(b.size.width,b.size.height,root.safeAreaInsets.top,root.safeAreaInsets.bottom,
        version,full,UIContentSizeCategoryIsAccessibilityCategory(root.traitCollection.preferredContentSizeCategory),&slot))return NO;
    *frame=CGRectMake(CGRectGetMidX(b)-slot.w/2,CGRectGetMinY(b)+slot.y,slot.w,slot.h);
    return YES;
}
// Before adding anything, reject exposed native controls and compact touch targets.
// Afterwards every probe must reach the actual button through the window.
static unsigned PlayerMenuHits(UIView *root,CGRect f,UIButton *button){
    UIWindow *w=root.window;
    unsigned hits=0;
    for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j++){
        CGPoint p=CGPointMake(CGRectGetMidX(f)+i*(f.size.width/2-2),CGRectGetMidY(f)+j*(f.size.height/2-2));
        UIView *hit=[w hitTest:[root convertPoint:p toView:w] withEvent:nil];
        if(button){if(hit==button)hits++;continue;}
        if(!hit || (hit!=root && ![hit isDescendantOfView:root]))return 0;
        for(UIView *v=hit;v&&v!=root;v=v.superview){
            if([v isKindOfClass:UIScrollView.class]){
                UIScrollView *scroll=(UIScrollView *)v;
                if(scroll.dragging||scroll.decelerating)return 0;
            }
            if([v isKindOfClass:UIControl.class]||v.bounds.size.height<90||
               (v.accessibilityTraits&UIAccessibilityTraitButton))return 0;
        }
        hits++;
    }
    return hits;
}
// A host artwork transition can add a harmless sibling above our button.
 // Do not tear down the owned control just because it is not lastObject:
 // verify the underlying slot with the button temporarily disabled, then
 // restore z-order only when the slot is genuinely free.
static BOOL PlayerMenuMountGeometry(YMCPlayerMenuMount *m,BOOL canRaise){
    UIButton *b=m.button; UIView *root=m.root; CGRect f;
    if(!b||!PlayerMenuFrame(root,&f)||fabs(CGRectGetMidX(b.frame)-CGRectGetMidX(f))>.5 || fabs(CGRectGetMidY(b.frame)-CGRectGetMidY(f))>.5 || !CGSizeEqualToSize(b.frame.size,f.size)||
       b.superview!=root||b.window!=root.window||b.hidden||b.alpha<=.98||b.accessibilityElementsHidden||!b.enabled||!b.userInteractionEnabled)return NO;
    b.userInteractionEnabled=NO;
    unsigned underlying=PlayerMenuHits(root,b.frame,nil);
    b.userInteractionEnabled=YES;
    if(underlying!=9)return NO;
    unsigned hits=PlayerMenuHits(root,b.frame,b);
    if(hits!=9&&canRaise){
        [root bringSubviewToFront:b];
        hits=PlayerMenuHits(root,b.frame,b);
    }
    return YMCSlotReady(b.superview==root,b.window==root.window,!b.hidden&&b.alpha>.98&&!b.accessibilityElementsHidden,b.enabled&&b.userInteractionEnabled,hits);
}
UIView *YMCNativeGlassPlayerMenuButton(UIWindowScene *scene){
    if(!NSThread.isMainThread||!scene)return nil;
    YMCPlayerMenuMount *m=PlayerMenuMount;
    UIButton *b=m.button;
    // Visibility is published only on reconciliation, never changed by an
    // unrelated status redraw in the overlay. Taps still revalidate.
    return m.verified && m.root==PlayerMenuRoot && b.superview==m.root &&
        b.window.windowScene==scene && !b.hidden && b.enabled && b.userInteractionEnabled ? b : nil;
}
static void PlayerMenuUnmount(BOOL reject){
    SlotStability.observing=false;
    YMCPlayerMenuMount *m=PlayerMenuMount;if(!m)return;
    PlayerMenuMount=nil;
    if(reject)PlayerMenuLastReason=@"slot-hit-or-layout-rejected";
    m.button.userInteractionEnabled=NO;
    [m.button removeFromSuperview];
    if(m.verified && PlayerMenuChanged)PlayerMenuChanged();
}
static void PlayerMenuReconcile(UIView *root){
    if(!root || root!=PlayerMenuRoot)return;
    YMCNativeCoverReconcile(root);
    if(PlayerMenuMount){
        if(PlayerMenuMount.verified&&!PlayerMenuMountGeometry(PlayerMenuMount,YES))PlayerMenuUnmount(YES);
        return;
    }
    CGRect frame;
    BOOL valid=PlayerMenuFrame(root,&frame);
    BOOL clear=valid && PlayerMenuHits(root,frame,nil)==9;
    if(!YMCSlotClearForMount(&SlotStability,CACurrentMediaTime(),clear)){
        PlayerMenuLastReason=!valid?@"slot-unsupported-or-inactive":(!clear?@"slot-occupied":@"slot-stabilizing");
        return;
    }
    UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
    button.frame=frame;
    button.accessibilityIdentifier=@"ymc.player.fixed";
    button.accessibilityLabel=@"Открыть настройки YMcensure";
    button.isAccessibilityElement=YES;
    button.accessibilityTraits=UIAccessibilityTraitButton;
    button.backgroundColor=[UIColor colorWithWhite:.065 alpha:1];
    button.clipsToBounds=YES;button.layer.cornerRadius=frame.size.height/2;
    button.layer.borderWidth=1;button.layer.borderColor=[UIColor colorWithWhite:1 alpha:.55].CGColor;
    [button setTitle:@"YMC" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    YMCPlaybackWash *wash=[[YMCPlaybackWash alloc]initWithFrame:button.bounds];
    wash.owner=button;wash.badge=YES;wash.userInteractionEnabled=NO;wash.accessibilityElementsHidden=YES;
    [button insertSubview:wash atIndex:0];
    __weak UIButton *weakButton=button;
    [button addAction:[UIAction actionWithHandler:^(__unused UIAction *action){
        UIButton *a=weakButton;UIWindowScene *scene=a.window.windowScene;
        if(a && YMCNativeGlassPlayerMenuButton(scene)==a && PlayerMenuOpen){
            if(!PlayerMenuMountGeometry(PlayerMenuMount,YES)){PlayerMenuUnmount(YES);return;}
            PlayerMenuOpen(scene);
        }
    }] forControlEvents:UIControlEventPrimaryActionTriggered];
    YMCPlayerMenuMount *m=[YMCPlayerMenuMount new];m.root=root;m.button=button;
    PlayerMenuMount=m;PlayerMenuLastReason=@"slot-checking";
    [root addSubview:button];
    dispatch_async(dispatch_get_main_queue(),^{
        if(PlayerMenuMount!=m)return;
        if(!PlayerMenuMountGeometry(m,YES)){PlayerMenuUnmount(YES);return;}
        m.verified=YES; PlayerMenuLastReason=@"slot-verified-9";
        if(PlayerMenuChanged)PlayerMenuChanged();
    });
}
static void PlayerMenuStopMonitor(void){
    PlayerRowRefresh.scanning=false;
    if(PlayerMenuRoot)RestorePlayerRowForRoot(PlayerMenuRoot);
    YMCNativeCoverStop();
    [PlayerMenuMonitor invalidate];PlayerMenuMonitor=nil;
}
static void PlayerMenuStartMonitor(void){
    if(PlayerMenuMonitor||!PlayerMenuRoot.window||!PlayerMenuRoot.window.isKeyWindow||
       PlayerMenuRoot.window.windowScene.activationState!=UISceneActivationStateForegroundActive)return;
    PlayerMenuMonitor=[NSTimer timerWithTimeInterval:.4 repeats:YES block:^(NSTimer *timer){
        UIView *root=PlayerMenuRoot;
        if(!root.window||!root.window.isKeyWindow||root.window.windowScene.activationState!=UISceneActivationStateForegroundActive){
            PlayerMenuUnmount(NO);PlayerMenuStopMonitor();return;
        }
        PlayerMenuReconcile(root);
        BOOL eligible=NativeGlassAllowed()&&!UIAccessibilityDarkerSystemColorsEnabled()&&ActivePlayerRootForView(root)==root;
        if(!eligible)RestorePlayerRowForRoot(root);
        if(YMCPlayerGlassRefreshDue(&PlayerRowRefresh,CACurrentMediaTime(),eligible))RefreshPlayerRow(root);
    }];
    PlayerMenuMonitor.tolerance=.05;
    [NSRunLoop.mainRunLoop addTimer:PlayerMenuMonitor forMode:NSRunLoopCommonModes];
}
static void PlayerMenuAppeared(UIView *root){
    if(PlayerMenuRoot!=root){
        DeactivatePlayerRoot(PlayerMenuRoot);
        PlayerMenuUnmount(NO);PlayerMenuStopMonitor();PlayerMenuRoot=root;
    }
    PlayerMenuStartMonitor();
}
static void PlayerMenuDisappeared(UIView *root){
    if(root!=PlayerMenuRoot)return;
    PlayerMenuRoot=nil;PlayerMenuLastReason=@"player-disappeared";PlayerMenuUnmount(NO);PlayerMenuStopMonitor();
}
void YMCNativeGlassSetPlayerMenuHandlers(BOOL (^ready)(UIWindowScene *),void (^open)(UIWindowScene *),void (^changed)(void)){
    PlayerMenuReady=[ready copy];PlayerMenuOpen=[open copy];PlayerMenuChanged=[changed copy];
}
void YMCNativeGlassRefreshPlayerMenu(void){
    UIView *root=PlayerMenuRoot;if(root&&NSThread.isMainThread){PlayerMenuStartMonitor();PlayerMenuReconcile(root);}
}

// Manual 15-second diagnostic only. Reads the selected app's own visible
// normal window; never labels/values, track names, lyrics, media or credentials.
static NSMutableOrderedSet<NSString *> *PlayerMenuSnapshots;
static uint64_t PlayerMenuSnapshotGeneration;
static NSString *PlayerMenuDiagnosticClass(id x){
    if(!x)return @"none";
    NSString *name=NSStringFromClass([x class]);
    if(name.length>120)return @"long-class";
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.$"] invertedSet];
    return [name rangeOfCharacterFromSet:invalid].location==NSNotFound?name:@"other-class";
}
static NSString *PlayerMenuDiagnosticID(NSString *identifier){
    if(!identifier.length||identifier.length>100)return nil;
    if(![identifier hasPrefix:@"setting_buttons_component_"]&&![identifier hasPrefix:@"big_player_component_"]&&![identifier hasPrefix:@"main_player_header_"]&&![identifier isEqualToString:@"ymc_fixed_player_menu_button"])return nil;
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"] invertedSet];
    return [identifier rangeOfCharacterFromSet:invalid].location==NSNotFound?identifier:nil;
}
static UIWindow *PlayerMenuDiagnosticWindow(void){
    NSMutableArray<UIWindow *> *normal=[NSMutableArray new];UIWindow *key=nil;
    for(UIScene *scene in UIApplication.sharedApplication.connectedScenes){
        if(![scene isKindOfClass:UIWindowScene.class]||scene.activationState!=UISceneActivationStateForegroundActive||!PlayerMenuReady||!PlayerMenuReady((UIWindowScene *)scene))continue;
        for(UIWindow *w in ((UIWindowScene *)scene).windows){
            if(w.hidden||w.alpha<.05||fabs(w.windowLevel-UIWindowLevelNormal)>1||!w.rootViewController)continue;
            [normal addObject:w];if(w.isKeyWindow)key=w;
        }
    }
    return key?:((normal.count==1)?normal.firstObject:nil);
}
static NSString *PlayerMenuDiagnosticFrame(UIView *v,UIWindow *w){
    CGRect f=[v convertRect:v.bounds toView:w];CGFloat W=w.bounds.size.width,H=w.bounds.size.height;
    if(W<=0||H<=0||CGRectIsEmpty(f))return @"empty";
    return [NSString stringWithFormat:@"%.0f,%.0f %.0fx%.0f%%",100*f.origin.x/W,100*f.origin.y/H,100*f.size.width/W,100*f.size.height/H];
}
static void PlayerMenuDiagnosticControllers(UIViewController *vc,UIWindow *w,NSUInteger depth,NSUInteger *budget,NSMutableOrderedSet<NSString *> *lines){
    if(!vc||!*budget||depth>8)return;--*budget;
    UIView *v=vc.viewIfLoaded;
    if(v&&v.window==w&&!v.hidden&&v.alpha>.05){
        CGRect f=[v convertRect:v.bounds toView:w];
        if(f.size.width>=.65*w.bounds.size.width&&f.size.height>=.55*w.bounds.size.height&&CGRectIntersectsRect(f,w.bounds)&&lines.count<12)
            [lines addObject:[NSString stringWithFormat:@"%@ [%@]",PlayerMenuDiagnosticClass(vc),PlayerMenuDiagnosticFrame(v,w)]];
    }
    for(UIViewController *child in vc.childViewControllers){if(!*budget)break;PlayerMenuDiagnosticControllers(child,w,depth+1,budget,lines);}
    if(vc.presentedViewController&&*budget)PlayerMenuDiagnosticControllers(vc.presentedViewController,w,depth+1,budget,lines);
}
static void PlayerMenuDiagnosticViews(UIView *v,UIWindow *w,NSUInteger depth,NSUInteger *budget,NSMutableOrderedSet<NSString *> *known,NSMutableOrderedSet<NSString *> *lower,NSUInteger *hosting){
    if(!v||!*budget||depth>20||v.hidden||v.alpha<.05)return;--*budget;
    NSString *name=PlayerMenuDiagnosticClass(v);if([name containsString:@"Hosting"]&&*hosting<999)(*hosting)++;
    NSString *ident=PlayerMenuDiagnosticID(v.accessibilityIdentifier);
    CGRect f=[v convertRect:v.bounds toView:w];CGFloat W=w.bounds.size.width,H=w.bounds.size.height;
    BOOL visible=v.window==w&&!CGRectIsEmpty(f)&&CGRectIntersectsRect(f,w.bounds);
    if(visible){
        if(ident&&known.count<18){
            UIView *parent=v.superview;
            NSString *kind=[parent isKindOfClass:UIStackView.class]?[NSString stringWithFormat:@" stack=%lu axis=%ld dist=%ld",(unsigned long)((UIStackView *)parent).arrangedSubviews.count,(long)((UIStackView *)parent).axis,(long)((UIStackView *)parent).distribution]:@"";
            [known addObject:[NSString stringWithFormat:@"%@ %@ parent=%@%@ [%@]",ident,name,PlayerMenuDiagnosticClass(parent),kind,PlayerMenuDiagnosticFrame(v,w)]];
        }else if(!ident&&lower.count<12&&W>0&&H>0&&CGRectGetMidY(f)/H>.62&&CGRectGetMidY(f)/H<.90&&f.size.width>=20&&f.size.width<W*.45&&f.size.height>=20&&f.size.height<H*.2&&([v isKindOfClass:UIControl.class]||v.gestureRecognizers.count||(v.isAccessibilityElement&&(v.accessibilityTraits&UIAccessibilityTraitButton)))){
            [lower addObject:[NSString stringWithFormat:@"%@ parent=%@ [%@]",name,PlayerMenuDiagnosticClass(v.superview),PlayerMenuDiagnosticFrame(v,w)]];
        }
    }
    for(UIView *child in v.subviews.copy){if(!*budget)break;PlayerMenuDiagnosticViews(child,w,depth+1,budget,known,lower,hosting);}
}
static void PlayerMenuDiagnosticCapture(void){
    if(!YMCNativeGlassDiagnosticsRunning()||!PlayerMenuSnapshots||PlayerMenuSnapshots.count>=4)return;
    UIWindow *w=PlayerMenuDiagnosticWindow();
    NSDictionary *np=MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo;
    id rate=np[MPNowPlayingInfoPropertyPlaybackRate];NSString *speed=[rate isKindOfClass:NSNumber.class]?([rate doubleValue]>0?@"positive":@"zero"):@"missing";
    NSMutableString *line=[NSMutableString stringWithFormat:@"root=%@ mount=%@ reason=%@; NowPlaying=%@ artwork=%@ rate=%@\n",PlayerMenuDiagnosticClass(PlayerMenuRoot),PlayerMenuMount.verified?@"yes":@"no",PlayerMenuLastReason?:@"no-recognized-player-layout",np.count?@"yes":@"no",[np[MPMediaItemPropertyArtwork] isKindOfClass:MPMediaItemArtwork.class]?@"yes":@"no",speed];
    NSString *badge=@"none", *rim=@"none";
    for(YMCPlaybackWash *wash in Washes.allObjects){
        NSString *state= !wash.eligible ? @"inactive" : !wash.painted ? @"neutral" : wash.flowing ? @"moving" : @"still";
        if(wash.badge)badge=state;
        if(wash.rim)rim=state;
    }
    [line appendFormat:@"slot=%@ badge=%@ miniRim=%@\n",PlayerMenuMountGeometry(PlayerMenuMount,NO)?@"hit-9":@"fallback",badge,rim];
    if(!w){[line appendString:@"normal app window unavailable\n"];[PlayerMenuSnapshots addObject:line];return;}
    NSMutableOrderedSet<NSString *> *controllers=[NSMutableOrderedSet new],*known=[NSMutableOrderedSet new],*lower=[NSMutableOrderedSet new];
    NSUInteger cv=32,vb=700,hosting=0;
    PlayerMenuDiagnosticControllers(w.rootViewController,w,0,&cv,controllers);
    PlayerMenuDiagnosticViews(w,w,0,&vb,known,lower,&hosting);
    [line appendFormat:@"controllers: %@\nviews=%lu hosting=%lu budget-exhausted=%@\nknown IDs:\n%@\nlower controls (types only):\n%@\n",[controllers.array componentsJoinedByString:@" | "],(unsigned long)(700-vb),(unsigned long)hosting,vb?@"no":@"yes",[known.array componentsJoinedByString:@"\n"],[lower.array componentsJoinedByString:@"\n"]];
    [PlayerMenuSnapshots addObject:line];
}
static void PlayerMenuDiagnosticStart(void){
    PlayerMenuSnapshots=[NSMutableOrderedSet new];uint64_t token=++PlayerMenuSnapshotGeneration;
    for(NSNumber *delay in @[@2,@5,@9,@13])dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(delay.doubleValue*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if(token==PlayerMenuSnapshotGeneration&&YMCNativeGlassDiagnosticsRunning())PlayerMenuDiagnosticCapture();
    });
}
static NSString *PlayerMenuDiagnosticReport(void){
    if(!PlayerMenuSnapshots.count)return @"\nNative row snapshots: нет данных, подождите 15 секунд.\n";
    return [@"\nNative row snapshots (без названий, текстов и изображений):\n" stringByAppendingString:[PlayerMenuSnapshots.array componentsJoinedByString:@"\n---\n"]];
}

static void Schedule(UIView *root) {
    if(!root.window)return;
    RememberRoot(root);
    if(!NativeGlassAllowed()&&root!=PlayerMenuRoot)return;
    YMCGlassScan *s=objc_getAssociatedObject(root,&kScanState);
    if(!s){s=[YMCGlassScan new];objc_setAssociatedObject(root,&kScanState,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
    if(s.pending)return;s.pending=YES;__weak UIView *weakRoot=root;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        s.pending=NO;UIView *v=weakRoot;if(v.window)YMCNativeGlassStyleTree(v);
    });
}
static void HookController(NSString *name) {
    Class cls=NSClassFromString(name);if(!cls||![cls isSubclassOfClass:UIViewController.class])return;
    SEL layout=@selector(viewDidLayoutSubviews);Method m=class_getInstanceMethod(cls,layout);if(!m)return;
    IMP old=method_getImplementation(m);
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *vc){((void(*)(id,SEL))old)(vc,layout);if([vc isMemberOfClass:cls]&&vc.isViewLoaded){NoteScope(name);if(IsPlayerScopeName(name))RememberPlayerRoot(vc.view);if(IsBackgroundProbeControllerName(name)&&BackgroundProbeLifecycleInstalled)BackgroundProbeDidLayout(vc);Schedule(vc.view);}});
    if(!class_addMethod(cls,layout,hook,method_getTypeEncoding(m)))class_replaceMethod(cls,layout,hook,method_getTypeEncoding(m));
    SEL appear=@selector(viewDidAppear:);Method am=class_getInstanceMethod(cls,appear);if(!am)return;
    IMP previous=method_getImplementation(am);
    IMP a=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *vc,BOOL animated){
        ((void(*)(id,SEL,BOOL))previous)(vc,appear,animated);
        if([vc isMemberOfClass:cls]){
            NoteScope(name);
            if(IsPlayerScopeName(name)){ActivatePlayerRoot(vc.view);if(IsBackgroundProbeControllerName(name))PlayerMenuAppeared(vc.view);}
            if(IsBackgroundProbeControllerName(name)&&BackgroundProbeLifecycleInstalled)BackgroundProbeAppeared(vc);
            Schedule(vc.view);__weak UIViewController *weak=vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{if(weak.viewIfLoaded.window)Schedule(weak.view);});
        }
    });
    if(!class_addMethod(cls,appear,a,method_getTypeEncoding(am)))class_replaceMethod(cls,appear,a,method_getTypeEncoding(am));
    // Share the existing scoped appearance lifecycle. The dock uses the
    // exact known player root; the experimental backdrop still needs opt-in.
    BOOL playerScope=IsPlayerScopeName(name);
    BOOL probeScope=IsBackgroundProbeControllerName(name)&&YMCNativeGlassDiagnosticsAvailable();
    if(playerScope||probeScope){
        SEL leave=@selector(viewWillDisappear:);Method lm=class_getInstanceMethod(cls,leave);
        if(lm){
            IMP before=method_getImplementation(lm);
            IMP cleanup=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *vc,BOOL animated){
                if([vc isMemberOfClass:cls]){
                    if(playerScope){DeactivatePlayerRoot(vc.viewIfLoaded);PlayerMenuDisappeared(vc.viewIfLoaded);}
                    if(probeScope)BackgroundProbeWillDisappear(vc);
                }
                ((void(*)(id,SEL,BOOL))before)(vc,leave,animated);
            });
            if(!class_addMethod(cls,leave,cleanup,method_getTypeEncoding(lm)))class_replaceMethod(cls,leave,cleanup,method_getTypeEncoding(lm));
            if(probeScope)BackgroundProbeLifecycleInstalled=YES;
        }
    }
    NoteInstalled(name);
    if(Log)Log([@"native glass scope: " stringByAppendingString:name]);
}
static void HookView(NSString *name){
    Class cls=NSClassFromString(name);if(!cls||![cls isSubclassOfClass:UIView.class])return;
    SEL layout=@selector(layoutSubviews);Method m=class_getInstanceMethod(cls,layout);if(!m)return;
    IMP old=method_getImplementation(m);
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIView *v){((void(*)(id,SEL))old)(v,layout);if([v isMemberOfClass:cls]){NoteScope(name);Schedule(v);}});
    if(!class_addMethod(cls,layout,hook,method_getTypeEncoding(m)))class_replaceMethod(cls,layout,hook,method_getTypeEncoding(m));
    NoteInstalled(name);
    if(Log)Log([@"native glass scope: " stringByAppendingString:name]);
}
void YMCNativeGlassInstall(void (^logger)(NSString *)){
    if(Installed)return;Installed=YES;Log=[logger copy];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){ RefreshNativeGlass(); }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityDarkerSystemColorsStatusDidChangeNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *event) {
            RefreshNativeGlass();
        }];
    if(@available(iOS 26.0,*)){
        NSNotificationCenter *menuNC=NSNotificationCenter.defaultCenter;
        [menuNC addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
            if(PlayerMenuRoot.window==event.object)YMCNativeGlassRefreshPlayerMenu();
        }];
        [menuNC addObserverForName:UIWindowDidResignKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
            if(PlayerMenuRoot.window==event.object){PlayerMenuUnmount(NO);PlayerMenuStopMonitor();}
        }];
        [menuNC addObserverForName:UISceneWillDeactivateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
            if(PlayerMenuRoot.window.windowScene==event.object){PlayerMenuUnmount(NO);PlayerMenuStopMonitor();}
        }];
        [menuNC addObserverForName:UISceneDidActivateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
            if(PlayerMenuRoot.window.windowScene==event.object)YMCNativeGlassRefreshPlayerMenu();
        }];
        HookController(@"MusicPlayerLandingMaple.PlayerViewController");
        if(BackgroundProbeLifecycleInstalled){
            NSNotificationCenter *nc=NSNotificationCenter.defaultCenter;
            for(NSNotificationName name in @[UIAccessibilityReduceMotionStatusDidChangeNotification,UIAccessibilityDarkerSystemColorsStatusDidChangeNotification])
                [nc addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
                    if(BackgroundProbeActive&&!BackgroundProbeAllowed())BackgroundProbeEnd(@"Системные параметры запретили пробу.");
                }];
            [nc addObserverForName:UIWindowDidResignKeyNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
                BackgroundProbeWindowResigned(event.object);
            }];
            [nc addObserverForName:UISceneWillDeactivateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){
                BackgroundProbeSceneDeactivated(event.object);
            }];
        }
        HookController(@"MusicWaveScreenMaple.WaveScreenViewController");
        HookController(@"MusicWaveScreenMaple.WaveScreenNavigationBarViewController");
        HookController(@"MusicLegacyMaple.YPPlayerDetailsViewController");
        HookController(@"MusicLegacyMaple.YPGenerativePlayerViewController");
        HookView(@"MusicCommonUI.HitTestButton");
        HookView(@"MusicLegacyMaple.MiniPlayerCapsuleView");
        HookView(@"MusicLegacyMaple.MiniPlayerView");
    }
}
