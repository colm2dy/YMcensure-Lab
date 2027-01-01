#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>
#import "../ios-tweak/YMCNativeGlass.h"
#import "../ios-tweak/YMCNativeCover.h"

static Class PlayerClass, MiniClass;
static void Later(double seconds,dispatch_block_t b){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(seconds*NSEC_PER_SEC)),dispatch_get_main_queue(),b);}
static void Receipt(NSString *text){
    NSURL *url=[[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"maple-fixture-result"];
    [text writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSLog(@"%@",text);
}
static void Require(BOOL ok,NSString *reason){if(!ok){Receipt([@"FAIL: " stringByAppendingString:reason]);abort();}}
static Class FixtureClass(Class superclass,const char *name){
    Class cls=objc_allocateClassPair(superclass,name,0);Require(cls!=Nil,@"allocate fixture class");
    objc_registerClassPair(cls);Require(NSClassFromString([NSString stringWithUTF8String:name])==cls,@"exact fixture class lookup");return cls;
}
static UIImage *ArtworkVariant(BOOL alternate){
    UIGraphicsImageRendererFormat *f=[UIGraphicsImageRendererFormat defaultFormat];f.opaque=YES;f.scale=1;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(128,128) format:f];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        UIColor *a=[UIColor colorWithRed:.48 green:.07 blue:.85 alpha:1],*b=[UIColor colorWithRed:.89 green:.62 blue:1 alpha:1];
        CGContextSetFillColorWithColor(ctx.CGContext,(alternate?b:a).CGColor);CGContextFillRect(ctx.CGContext,CGRectMake(0,0,128,128));
        CGContextSetFillColorWithColor(ctx.CGContext,(alternate?a:b).CGColor);CGContextFillRect(ctx.CGContext,CGRectMake(0,0,64,128));
        CGContextFillEllipseInRect(ctx.CGContext,CGRectMake(68,18,44,44));
    }];
}
static UIImage *Artwork(void){return ArtworkVariant(NO);}
static NSDictionary *CoverMetadata(UIImage *art,double rate){
    MPMediaItemArtwork *metadata=[[MPMediaItemArtwork alloc]initWithBoundsSize:art.size requestHandler:^UIImage *(CGSize size){return art;}];
    return @{MPMediaItemPropertyArtwork:metadata,MPNowPlayingInfoPropertyPlaybackRate:@(rate)};
}
@interface MapleFixture : UIViewController
@property(nonatomic,strong) NSArray<UIButton *> *nativeButtons;
@property(nonatomic,strong) NSArray<UIView *> *carouselCapsules;
@property(nonatomic,strong) NSArray<UIView *> *carouselBackplates;
@property(nonatomic,strong) UIView *cover;
@property(nonatomic) NSUInteger nativeTaps;
@end
@implementation MapleFixture
- (void)nativeTap:(id)sender{self.nativeTaps++;}
- (void)loadView{
    self.view=[UIView new];self.view.backgroundColor=[UIColor colorWithRed:.10 green:.05 blue:.18 alpha:1];
    self.cover=[UIView new];self.cover.layer.cornerRadius=14;self.cover.layer.masksToBounds=YES;
    self.cover.layer.contentsGravity=kCAGravityResizeAspectFill;[self.view addSubview:self.cover];
    NSArray *titles=@[@"Prev",@"Play",@"Next",@"Repeat",@"Text",@"Save"];
    NSMutableArray *buttons=[NSMutableArray new];
    for(NSString *title in titles){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];[b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];b.backgroundColor=[UIColor colorWithWhite:1 alpha:.12];b.layer.cornerRadius=20;[b addTarget:self action:@selector(nativeTap:) forControlEvents:UIControlEventPrimaryActionTriggered];[self.view addSubview:b];[buttons addObject:b];}
    self.nativeButtons=buttons;
    // A clipped carousel contains center plus retained neighboring capsules;
    // a temporarily material-less reuse slot must not gain a mod backplate.
    NSMutableArray *capsules=[NSMutableArray new],*backplates=[NSMutableArray new];
    for(NSUInteger i=0;i<3;i++){
        UIView *capsule=[MiniClass new];
        UIView *backplate=i==2?[UIView new]:[[UIVisualEffectView alloc]initWithEffect:[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]];
        backplate.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;backplate.frame=capsule.bounds;backplate.userInteractionEnabled=NO;
        [capsule addSubview:backplate];[self.view addSubview:capsule];
        [capsules addObject:capsule];[backplates addObject:backplate];
    }
    self.carouselCapsules=capsules;self.carouselBackplates=backplates;
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height;
    double xs[]={.30,.50,.70,.14,.50,.86};for(NSUInteger i=0;i<6;i++){
        CGFloat width=i==1?60:56, height=i==1?60:44, y=(i<3?.734:.833)*h;
        self.nativeButtons[i].frame=CGRectMake(xs[i]*w-width/2,y-height/2,width,height);
    }
    CGFloat cw=w-56;
    for(NSUInteger i=0;i<3;i++)self.carouselCapsules[i].frame=CGRectMake(28+((NSInteger)i-1)*(cw+8),h*.91,cw,44);
    CGFloat side=MIN(w*.76,h*.42);self.cover.frame=CGRectMake((w-side)/2,h*.14,side,side);
}
@end
@interface MapleFixtureScene : UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) MapleFixture *player;
@property(nonatomic) NSUInteger opened;
@property(nonatomic) BOOL fallback;
@property(nonatomic) NSUInteger placementChanges;
@property(nonatomic,strong) UIButton *blocker;
@end
@implementation MapleFixtureScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options{
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];self.fallback=YES;
    __weak MapleFixtureScene *weak=self;
    YMCNativeGlassSetPlayerMenuHandlers(^BOOL(UIWindowScene *s){return s&&s==weak.window.windowScene;},^(UIWindowScene *s){Require(s==weak.window.windowScene,@"menu scene mismatch");weak.opened++;},^{MapleFixtureScene *s=weak;BOOL next=YMCNativeGlassPlayerMenuButton(s.window.windowScene)==nil;if(next!=s.fallback)s.placementChanges++;s.fallback=next;});
    YMCNativeGlassInstall(^(NSString *m){NSLog(@"fixture: %@",m);});
    YMCSetNativeGlassEnabled(YES);
    self.player=[PlayerClass new];self.window.rootViewController=self.player;[self.window makeKeyAndVisible];
    UIImage *art=Artwork();self.player.cover.layer.contents=(__bridge id)art.CGImage;
    NSDictionary *meta=CoverMetadata(art,1);
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo=meta;
    YMCNativeCoverTestMetadata(meta);YMCSetNativeCoverEnabled(YES);YMCNativeCoverTestReduceMotion(NO);
    Later(2,^{YMCNativeGlassRefreshPlayerMenu();Later(1,^{[self checkCover];});});
}
- (UIButton *)mounted{return (UIButton *)YMCNativeGlassPlayerMenuButton(self.window.windowScene);}
- (void)checkCover{
    CALayer *host=self.player.cover.layer;id original=host.contents;CGRect bounds=host.bounds;
    Require(YMCNativeCoverTestMountedOn(host),[NSString stringWithFormat:@"cover not mounted · %@",YMCNativeCoverDiagnostics()]);
    Require(host.contents==original&&CGRectEqualToRect(host.bounds,bounds),@"host image or layout altered");
    UIView *decoy=[[UIView alloc]initWithFrame:self.player.cover.frame];decoy.userInteractionEnabled=NO;
    decoy.layer.contents=original;decoy.layer.contentsGravity=kCAGravityResizeAspectFill;
    [self.player.view insertSubview:decoy belowSubview:self.player.cover];
    Later(1.3,^{
        Require(!YMCNativeCoverTestMountedOn(host),@"ambiguous matching artwork should remain unchanged");
        [decoy removeFromSuperview];
        Later(2.0,^{
            Require(YMCNativeCoverTestMountedOn(host),@"unique artwork should recover automatically");
            UIImage *next=ArtworkVariant(YES);YMCNativeCoverTestMetadata(CoverMetadata(next,1));
            Later(1.1,^{
                Require(!YMCNativeCoverTestMountedOn(host),@"old cover must not animate for a new track");
                host.contents=(__bridge id)next.CGImage;
                Later(2.0,^{
                    Require(YMCNativeCoverTestMountedOn(host),@"new current track cover should mount automatically");
                    YMCNativeCoverTestMetadata(CoverMetadata(next,0));
                    Later(.8,^{
                        Require(!YMCNativeCoverTestMountedOn(host),@"paused cover must return to native still image");
                        YMCNativeCoverTestMetadata(CoverMetadata(next,1));
                        Later(1.1,^{
                            Require(YMCNativeCoverTestMountedOn(host),@"resume should automatically remount");
                            YMCNativeCoverTestReduceMotion(YES);
                            Later(.8,^{
                                Require(!YMCNativeCoverTestMountedOn(host),@"reduce motion must remove cover animation");
                                YMCNativeCoverTestReduceMotion(NO);
                                Later(1.1,^{
                                    Require(YMCNativeCoverTestMountedOn(host),@"reduce motion off should recover");
                                    [self checkMounted];
                                });
                            });
                        });
                    });
                });
            });
        });
    });
}
- (void)checkNativeMiniCarousel{
    for(NSUInteger pass=0;pass<3;pass++){
        YMCNativeGlassStyleTree(self.player.view);
        for(NSUInteger i=0;i<3;i++){
            UIView *capsule=self.player.carouselCapsules[i],*backplate=self.player.carouselBackplates[i];
            Require(capsule.subviews.count==1&&capsule.subviews.firstObject==backplate,@"duplicate or replaced mini-player backplate");
            Require(capsule.layer.mask==nil&&capsule.layer.borderWidth==0,@"mini-player custom rim");
            Require(i==2||[((UIVisualEffectView *)backplate).effect isKindOfClass:UIGlassEffect.class],@"native mini-player glass replaced");
        }
    }
}
- (void)checkMounted{
    UIButton *b=[self mounted];Require(b!=nil,@"native fixed button did not mount in synthetic fullscreen fixture");Require(!self.fallback,@"floating fallback should hide only after verification");Require(b.superview==self.player.view,@"button not in actual fixture root");
    Require(fabs(CGRectGetMidX(b.frame)-CGRectGetMidX(self.player.view.bounds))<.5,@"not centered");
    [b sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];Require(self.opened==1,@"actual UIKit primary action did not open menu callback");
    for(UIButton *n in self.player.nativeButtons){CGPoint p=[n convertPoint:CGPointMake(n.bounds.size.width/2,n.bounds.size.height/2) toView:self.window];UIView *hit=[self.window hitTest:p withEvent:nil];Require(hit==n||[hit isDescendantOfView:n],@"native neighbor hit intercepted");[n sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];}
    Require(self.player.nativeTaps==6,@"neighbor native actions changed");
    [self checkNativeMiniCarousel];
    NSUInteger changes=self.placementChanges;
    // Simulate transient host artwork/background siblings and track updates:
    // neither a noninteracting sibling nor a transparent full-root canvas
    // should cause a visible move to the old floating control.
    UIView *artwork=[[UIView alloc]initWithFrame:self.player.view.bounds];artwork.userInteractionEnabled=NO;[self.player.view addSubview:artwork];
    Later(.6,^{
        Require([self mounted]==b&&!self.fallback&&self.placementChanges==changes,@"harmless host sibling caused placement flicker");
        [artwork removeFromSuperview];
        UIView *canvas=[[UIView alloc]initWithFrame:self.player.view.bounds];canvas.backgroundColor=UIColor.clearColor;
        [self.player.view addSubview:canvas];
        Later(.6,^{
            Require([self mounted]==b&&!self.fallback&&self.placementChanges==changes,@"safe canvas replacement caused placement flicker");
            [canvas removeFromSuperview];
            for(UIButton *n in self.player.nativeButtons){
                CGPoint point=[n convertPoint:CGPointMake(n.bounds.size.width/2,n.bounds.size.height/2) toView:self.window];
                UIView *hit=[self.window hitTest:point withEvent:nil];
                Require(hit==n||[hit isDescendantOfView:n],@"native neighbor lost hit after replacement canvas");
            }
            [b sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];Require(self.opened==2,@"button action failed after artwork update");
            self.blocker=[UIButton buttonWithType:UIButtonTypeSystem];self.blocker.frame=b.frame;[self.blocker setTitle:@"occupied" forState:UIControlStateNormal];
            // Detect an occupied slot *under* the existing button, not just
            // a view added above it. The original host action wins.
            [self.player.view insertSubview:self.blocker belowSubview:b];
            Later(.8,^{
                Require([self mounted]==nil&&self.fallback,@"fallback missing for occupied underlying slot");
                [self.blocker removeFromSuperview];
                Later(1.6,^{[self checkRestored];}); // no manual layout/reload
            });
        });
    });
}
- (void)checkRestored{
    UIButton *b=[self mounted];Require(b!=nil&&!self.fallback,@"button failed to restore once slot cleared");
    UIViewController *outside=[UIViewController new];outside.view.backgroundColor=UIColor.systemBackgroundColor;outside.modalPresentationStyle=UIModalPresentationFullScreen;
    [self.player presentViewController:outside animated:NO completion:^{Later(.7,^{Require([self mounted]==nil&&self.fallback,@"floating fallback missing outside player");Require(!YMCNativeCoverTestMountedOn(self.player.cover.layer),@"cover remained outside player");[outside dismissViewControllerAnimated:NO completion:^{Later(1.3,^{Require([self mounted]!=nil&&!self.fallback,@"fixed button did not return after reopening");Require(YMCNativeCoverTestMountedOn(self.player.cover.layer),@"cover did not return after reopening");[self checkNativeMiniCarousel];Receipt(@"PASS real UIKit fixture: center, primary action, six neighbor hits/actions, native mini carousel no duplicate rim, stable host sibling/canvas changes, blocked underlying slot, autonomous remount, leave/reopen; automatic native cover unique match, unchanged image/layout, ambiguous and stale rejection, pause/resume, reduce motion, leave/reopen (synthetic screen only)");});}];});}];
}
@end
@interface MapleFixtureApp : UIResponder<UIApplicationDelegate>@end
@implementation MapleFixtureApp
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options{UISceneConfiguration *c=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];c.delegateClass=MapleFixtureScene.class;return c;}
@end
int main(int argc,char **argv){@autoreleasepool{PlayerClass=FixtureClass(MapleFixture.class,"MusicPlayerLandingMaple.PlayerViewController");MiniClass=FixtureClass(UIView.class,"MusicLegacyMaple.MiniPlayerCapsuleView");return UIApplicationMain(argc,argv,nil,NSStringFromClass(MapleFixtureApp.class));}}
