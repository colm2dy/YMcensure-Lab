#import "YMCNativeGlass.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *const kGlassEnabled=@"ymc_native_glass_enabled";
static const char kStyleState,kScanState;
static NSHashTable<UIView *> *Styled;
static NSHashTable<UIView *> *KnownRoots;
static NSHashTable<UIView *> *KnownPlayerRoots;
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
static BOOL IsHostContainerName(NSString *name){
    return ([name containsString:@"MusicPlayerLandingMaple"]&&[name containsString:@"PlayerNavBar"])
        || ([name containsString:@"MusicWaveScreenMaple"]&&[name containsString:@"WaveScreenNavigationBar"]);
}
static NSString *Target(UIView *view){
    NSString *identifier=view.accessibilityIdentifier;
    if([IDs() containsObject:identifier ?: @""])return identifier;
    if([PlayerSettingIDs() containsObject:identifier?:@""]&&InKnownPlayerRoot(view))return identifier;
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
static void Restore(UIView *v){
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
    if(s.backgroundEffectView&&EffectMatches(s.backgroundEffectView.effect,s.appliedEffect))s.backgroundEffectView.effect=s.oldEffect;
    [s.added removeFromSuperview];
    if(s.clearedBackground&&[v.backgroundColor isEqual:UIColor.clearColor])v.backgroundColor=s.oldBackground;
    objc_setAssociatedObject(v,&kStyleState,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static void Record(UIView *v,YMCGlassState *s,NSString *identifier,NSString *strategy){
    objc_setAssociatedObject(v,&kStyleState,s,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if(!Styled)Styled=[NSHashTable weakObjectsHashTable];[Styled addObject:v];
    if(!Logged)Logged=[NSMutableSet new];
    NSString *entry=[NSString stringWithFormat:@"%@ · %@",identifier,strategy];
    if(![Logged containsObject:entry]){[Logged addObject:entry];if(Log)Log([@"native glass: " stringByAppendingString:entry]);}
}
static UIVisualEffectView *MaterialFor(UIView *v,UIGlassEffect *glass,CGFloat radius,BOOL capsule) API_AVAILABLE(ios(26.0)){
    UIVisualEffectView *material=[[UIVisualEffectView alloc]initWithEffect:glass];
    material.frame=v.bounds;
    material.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    material.layer.cornerRadius=MAX(0,MIN(radius,MIN(v.bounds.size.width,v.bounds.size.height)/2));
    material.layer.cornerCurve=capsule?kCACornerCurveCircular:kCACornerCurveContinuous;
    material.clipsToBounds=YES;material.userInteractionEnabled=NO;material.accessibilityElementsHidden=YES;
    return material;
}
static void YMCStyleNativeControl(UIView *v){
    if(@available(iOS 26.0,*)){
        if(!NativeGlassAllowed()){Restore(v);return;}
        NSString *identifier=Target(v);
        if(!identifier||!Fits(v,identifier)){Restore(v);return;}
        if(([v isKindOfClass:UIControl.class]&&!((UIControl *)v).enabled)||AncestorLens(v)){Restore(v);return;}
        YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
        if(state){
            if(state.added){
                if(ExistingGlass(v,state.added,0)){Restore(v);return;}
                if(state.configuredButton){
                    UIButton *button=(UIButton *)v;
                    UIButtonConfiguration *current=button.configuration;
                    // Host replaced its backplate or geometry independently
                    // of our cleared colors. Retire only the overlay; don't
                    // restore stale material fields or guess the new shape.
                    if(!ConfigGeometryOwned(button,state)){Restore(v);return;}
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
                    return;
                }
            }
            if(state.backgroundEffectView&&EffectMatches(state.backgroundEffectView.effect,state.appliedEffect))return;
            // Host supplied a new appearance; never restore a stale configuration.
            Restore(v);
        }
        if(ExistingGlass(v,nil,0))return;
        if([v isKindOfClass:UIButton.class]){
            UIButton *b=(UIButton *)v;UIButtonConfiguration *configuration=b.configuration;
            if(configuration&&[configuration.background.visualEffect isKindOfClass:UIGlassEffect.class])return;
            // An explicit host image/custom background owns the backplate;
            // an inserted effect behind it would be obscured or alter it.
            if(configuration&&(configuration.background.image||configuration.background.customView))return;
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
                if(!state.configuredCapsule&&state.configuredRadius<=0)return; // avoid guessing an unknown host shape
                CGFloat half=MIN(v.bounds.size.width,v.bounds.size.height)/2;
                CGFloat radius=state.configuredCapsule?half:MIN(state.configuredRadius,half);
                state.added=MaterialFor(v,glass,radius,state.configuredCapsule);
                background.visualEffect=nil;background.backgroundColor=UIColor.clearColor;
                changed.background=background;changed.baseBackgroundColor=UIColor.clearColor;
                Record(v,state,identifier,@"clipped native configuration");b.configuration=changed;
                state.appliedEffect=b.configuration.background.visualEffect;
                state.appliedBaseColor=b.configuration.baseBackgroundColor;
                state.appliedConfigBackground=b.configuration.background.backgroundColor;
                [v insertSubview:state.added atIndex:0];return;
            }
            if([b backgroundImageForState:UIControlStateNormal])return;
        }
        UIVisualEffectView *existing=FullSizeBlur(v);
        if(existing){
            state=[YMCGlassState new];state.backgroundEffectView=existing;state.oldEffect=existing.effect;
            state.appliedEffect=NewGlass(v.backgroundColor);Record(v,state,identifier,@"existing material");existing.effect=state.appliedEffect;return;
        }
        // Never paint over a custom-drawn bitmap/layer. Only insert under a
        // real foreground UIKit button/icon/label hierarchy.
        if(v.layer.contents||!HasForeground(v,0))return;
        if([v isKindOfClass:UIVisualEffectView.class])return;
        state=[YMCGlassState new];state.oldBackground=v.backgroundColor;state.clearedBackground=v.backgroundColor!=nil;
        UIGlassEffect *glass=NewGlass(v.backgroundColor);
        UIVisualEffectView *material=MaterialFor(v,glass,MIN(v.bounds.size.width,v.bounds.size.height)/2,YES);
        state.added=material;Record(v,state,identifier,@"behind foreground");
        if(state.clearedBackground)v.backgroundColor=UIColor.clearColor;
        [v insertSubview:material atIndex:0];
    }
}
static void Scan(UIView *v,NSUInteger depth,NSUInteger *budget) {
    if(!v||depth>14||!*budget||v.hidden||v.alpha<.05)return;
    --*budget;
    YMCStyleNativeControl(v);
    YMCGlassState *state=objc_getAssociatedObject(v,&kStyleState);
    for(UIView *child in v.subviews.copy)if(child!=state.added)Scan(child,depth+1,budget);
}
void YMCNativeGlassStyleTree(UIView *root){
    if(!NSThread.isMainThread)return;
    RememberRoot(root);
    if(!NativeGlassAllowed())return;
    NSUInteger budget=900;Scan(root,0,&budget);
}
static void RefreshNativeGlass(void){
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{RefreshNativeGlass();});return;}
    if(!NativeGlassAllowed()){
        for(UIView *v in Styled.allObjects)Restore(v);
        return;
    }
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
void YMCNativeGlassTestMarkPlayerScope(UIView *root){RememberPlayerRoot(root);}
#endif
static void Schedule(UIView *root) {
    if(!root.window)return;
    RememberRoot(root);
    if(!NativeGlassAllowed())return;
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
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *vc){((void(*)(id,SEL))old)(vc,layout);if([vc isMemberOfClass:cls]&&vc.isViewLoaded){if(IsPlayerScopeName(name))RememberPlayerRoot(vc.view);Schedule(vc.view);}});
    if(!class_addMethod(cls,layout,hook,method_getTypeEncoding(m)))class_replaceMethod(cls,layout,hook,method_getTypeEncoding(m));
    SEL appear=@selector(viewDidAppear:);Method am=class_getInstanceMethod(cls,appear);if(!am)return;
    IMP previous=method_getImplementation(am);
    IMP a=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *vc,BOOL animated){
        ((void(*)(id,SEL,BOOL))previous)(vc,appear,animated);
        if([vc isMemberOfClass:cls]){
            if(IsPlayerScopeName(name))RememberPlayerRoot(vc.view);
            Schedule(vc.view);__weak UIViewController *weak=vc;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{if(weak.viewIfLoaded.window)Schedule(weak.view);});
        }
    });
    if(!class_addMethod(cls,appear,a,method_getTypeEncoding(am)))class_replaceMethod(cls,appear,a,method_getTypeEncoding(am));
    if(Log)Log([@"native glass scope: " stringByAppendingString:name]);
}
static void HookView(NSString *name){
    Class cls=NSClassFromString(name);if(!cls||![cls isSubclassOfClass:UIView.class])return;
    SEL layout=@selector(layoutSubviews);Method m=class_getInstanceMethod(cls,layout);if(!m)return;
    IMP old=method_getImplementation(m);
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIView *v){((void(*)(id,SEL))old)(v,layout);if([v isMemberOfClass:cls])Schedule(v);});
    if(!class_addMethod(cls,layout,hook,method_getTypeEncoding(m)))class_replaceMethod(cls,layout,hook,method_getTypeEncoding(m));
    if(Log)Log([@"native glass scope: " stringByAppendingString:name]);
}
void YMCNativeGlassInstall(void (^logger)(NSString *)){
    if(Installed)return;Installed=YES;Log=[logger copy];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *event){ RefreshNativeGlass(); }];
    if(@available(iOS 26.0,*)){
        HookController(@"MusicPlayerLandingMaple.PlayerViewController");
        HookController(@"MusicWaveScreenMaple.WaveScreenViewController");
        HookController(@"MusicWaveScreenMaple.WaveScreenNavigationBarViewController");
        HookController(@"MusicLegacyMaple.YPPlayerDetailsViewController");
        HookController(@"MusicLegacyMaple.YPGenerativePlayerViewController");
        HookView(@"MusicCommonUI.HitTestButton");
        HookView(@"MusicLegacyMaple.MiniPlayerCapsuleView");
        HookView(@"MusicLegacyMaple.MiniPlayerView");
    }
}
