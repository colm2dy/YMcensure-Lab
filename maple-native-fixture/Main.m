#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>
#import "../ios-tweak/YMCNativeGlass.h"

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
static UIImage *Artwork(void){
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(64,64)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){CGContextSetFillColorWithColor(ctx.CGContext,[UIColor colorWithRed:.67 green:.13 blue:.92 alpha:1].CGColor);CGContextFillRect(ctx.CGContext,CGRectMake(0,0,64,64));}];
}
@interface MapleFixture : UIViewController
@property(nonatomic,strong) NSArray<UIButton *> *nativeButtons;
@property(nonatomic,strong) UIView *mini;
@property(nonatomic) NSUInteger nativeTaps;
@end
@implementation MapleFixture
- (void)nativeTap:(id)sender{self.nativeTaps++;}
- (void)loadView{
    self.view=[UIView new];self.view.backgroundColor=[UIColor colorWithRed:.10 green:.05 blue:.18 alpha:1];
    NSArray *titles=@[@"Prev",@"Play",@"Next",@"Repeat",@"Text",@"Save"];
    NSMutableArray *buttons=[NSMutableArray new];
    for(NSString *title in titles){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];[b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];b.backgroundColor=[UIColor colorWithWhite:1 alpha:.12];b.layer.cornerRadius=20;[b addTarget:self action:@selector(nativeTap:) forControlEvents:UIControlEventPrimaryActionTriggered];[self.view addSubview:b];[buttons addObject:b];}
    self.nativeButtons=buttons;
    self.mini=[MiniClass new];UIVisualEffectView *glass=[[UIVisualEffectView alloc]initWithEffect:[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]];glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;glass.frame=self.mini.bounds;glass.userInteractionEnabled=NO;[self.mini addSubview:glass];[self.view addSubview:self.mini];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height;
    double xs[]={.30,.50,.70,.14,.50,.86};for(NSUInteger i=0;i<6;i++){
        CGFloat width=i==1?60:56, height=i==1?60:44, y=(i<3?.734:.833)*h;
        self.nativeButtons[i].frame=CGRectMake(xs[i]*w-width/2,y-height/2,width,height);
    }
    self.mini.frame=CGRectMake(28,h*.91,w-56,44);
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
    UIImage *art=Artwork();MPMediaItemArtwork *metadata=[[MPMediaItemArtwork alloc]initWithBoundsSize:art.size requestHandler:^UIImage *(CGSize size){return art;}];
    MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo=@{MPMediaItemPropertyArtwork:metadata,MPNowPlayingInfoPropertyPlaybackRate:@1.0};
    Later(2,^{YMCNativeGlassRefreshPlayerMenu();Later(1,^{[self checkMounted];});});
}
- (UIButton *)mounted{return (UIButton *)YMCNativeGlassPlayerMenuButton(self.window.windowScene);}
- (void)checkMounted{
    UIButton *b=[self mounted];Require(b!=nil,@"native fixed button did not mount in synthetic fullscreen fixture");Require(!self.fallback,@"floating fallback should hide only after verification");Require(b.superview==self.player.view,@"button not in actual fixture root");
    Require(fabs(CGRectGetMidX(b.frame)-CGRectGetMidX(self.player.view.bounds))<.5,@"not centered");
    [b sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];Require(self.opened==1,@"actual UIKit primary action did not open menu callback");
    for(UIButton *n in self.player.nativeButtons){CGPoint p=[n convertPoint:CGPointMake(n.bounds.size.width/2,n.bounds.size.height/2) toView:self.window];UIView *hit=[self.window hitTest:p withEvent:nil];Require(hit==n||[hit isDescendantOfView:n],@"native neighbor hit intercepted");[n sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];}
    Require(self.player.nativeTaps==6,@"neighbor native actions changed");
    NSUInteger rims=0; CAGradientLayer *rim=nil; for(UIView *v in self.player.mini.subviews){if([v.layer isKindOfClass:CAGradientLayer.class]&&v.layer.mask&&!v.userInteractionEnabled){rims++;rim=(CAGradientLayer *)v.layer;}}
    Require(rims==1,@"mini rim did not attach to existing glass"); if([MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo[MPMediaItemPropertyArtwork] isKindOfClass:MPMediaItemArtwork.class])Require(rim.colors.count==3,@"synthetic current artwork did not tint mini rim");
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
    [self.player presentViewController:outside animated:NO completion:^{Later(.7,^{Require([self mounted]==nil&&self.fallback,@"floating fallback missing outside player");[outside dismissViewControllerAnimated:NO completion:^{Later(1.3,^{Require([self mounted]!=nil&&!self.fallback,@"fixed button did not return after reopening");Receipt(@"PASS real UIKit fixture: center, primary action, six neighbor hits/actions, mini rim, stable host sibling/canvas changes, blocked underlying slot, autonomous remount, leave/reopen (synthetic screen only)");});}];});}];
}
@end
@interface MapleFixtureApp : UIResponder<UIApplicationDelegate>@end
@implementation MapleFixtureApp
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options{UISceneConfiguration *c=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];c.delegateClass=MapleFixtureScene.class;return c;}
@end
int main(int argc,char **argv){@autoreleasepool{PlayerClass=FixtureClass(MapleFixture.class,"MusicPlayerLandingMaple.PlayerViewController");MiniClass=FixtureClass(UIView.class,"MusicLegacyMaple.MiniPlayerCapsuleView");return UIApplicationMain(argc,argv,nil,NSStringFromClass(MapleFixtureApp.class));}}
