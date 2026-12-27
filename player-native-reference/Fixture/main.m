#import <UIKit/UIKit.h>
#import <math.h>
#import "../Sources/YMCPlayerView.h"
// Standalone test harness. No audio, network, player library or launch into other apps.
static UIView *FindView(UIView *v, NSString *ident) {
    if([v.accessibilityIdentifier isEqualToString:ident])return v;
    for(UIView *sub in v.subviews){UIView *r=FindView(sub,ident);if(r)return r;}return nil;
}
static UIControl *FindControl(UIView *v, NSString *ident) {
    if([v isKindOfClass:UIControl.class] && [v.accessibilityIdentifier isEqualToString:ident])return (UIControl *)v;
    for(UIView *sub in v.subviews){UIControl *c=FindControl(sub,ident);if(c)return c;} return nil;
}
static UIImage *Cover(void) {
    UIGraphicsImageRenderer *r=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(420,420)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *c){
        UIColor *ink=[UIColor colorWithRed:.055 green:.070 blue:.14 alpha:1];
        [ink setFill]; UIRectFill(CGRectMake(0,0,420,420));
        CGContextRef g=c.CGContext; CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB();
        CGFloat colors[]={.15,.12,.25,1, .95,.46,.32,1, .98,.76,.53,1};
        CGFloat stops[]={0,.56,1}; CGGradientRef grad=CGGradientCreateWithColorComponents(cs,colors,stops,3);
        CGContextSaveGState(g); CGContextAddEllipseInRect(g,CGRectMake(48,33,326,326)); CGContextClip(g);
        CGContextDrawLinearGradient(g,grad,CGPointMake(230,0),CGPointMake(200,340),kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation); CGContextRestoreGState(g);
        CGGradientRelease(grad);CGColorSpaceRelease(cs);
        for(NSInteger n=0;n<19;n++){CGFloat y=207+n*6; [ink setFill]; UIRectFill(CGRectMake(10,y,400,.7+n*.16));}
        [@"01 / TEST PRESSING" drawAtPoint:CGPointMake(29,374) withAttributes:@{NSFontAttributeName:[UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium],NSForegroundColorAttributeName:[UIColor colorWithWhite:.86 alpha:1]}];
    }];
}
@interface FixtureVC : UIViewController <YMCPlayerDelegate>
@end
@implementation FixtureVC {
    YMCPlayerView *_player; YMCPlayerState *_model; NSUInteger _actions, _seeks; YMCPlayerAction _last; double _seek; BOOL _hold;
}
- (void)loadView {
    _player=[[YMCPlayerView alloc]initWithFrame:UIScreen.mainScreen.bounds]; self.view=_player; _player.delegate=self;
    _model=[YMCPlayerState new]; _model.itemID=@"sample-1"; _model.title=@"После заката"; _model.artist=@"YMC Studio • демо";
    _model.artwork=Cover(); _model.duration=214; _model.elapsed=68; _model.playing=YES; _model.seekable=YES;
    _model.lyrics=@"Гаснет окно.\n\nНад водой медленно загорается свет.\n\nУтро ближе, чем кажется.";
    _model.availableActions=[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(YMCPlayerActionCollapse,YMCPlayerActionShuffle+1)];
    [_player render:_model animated:NO];
}
- (void)playerView:(YMCPlayerView *)view requestAction:(YMCPlayerAction)action forItemID:(NSString *)itemID {
    if(![_model.itemID isEqualToString:itemID])return;
    _actions++; _last=action;
    if(_hold)return;
    switch(action) {
        case YMCPlayerActionPlayPause: _model.playing=!_model.playing; break;
        case YMCPlayerActionLyrics: _model.lyricsVisible=!_model.lyricsVisible; break;
        case YMCPlayerActionRepeat: _model.repeat=(_model.repeat+1)%3; break;
        case YMCPlayerActionShuffle: _model.shuffle=!_model.shuffle; break;
        default: break; // Fixture only records navigation; no fake menu or other engine.
    } [_player render:_model animated:YES];
}
- (void)playerView:(YMCPlayerView *)view requestSeek:(NSTimeInterval)seconds forItemID:(NSString *)itemID { if(![_model.itemID isEqualToString:itemID])return; _seeks++; _seek=seconds; if(_hold)return; _model.elapsed=seconds; [view render:_model animated:NO]; }
- (UIButton *)button:(YMCPlayerAction)a { return (UIButton *)FindControl(_player,[NSString stringWithFormat:@"ymc.action.%ld",(long)a]); }
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated]; NSArray *args=NSProcessInfo.processInfo.arguments;
    if ([args containsObject:@"-acceptance"]){ dispatch_async(dispatch_get_main_queue(),^{ [self checkContract]; }); }
    else {
        if ([args containsObject:@"-lyrics"]){ _model.lyricsVisible=YES; [_player render:_model animated:NO]; }
        NSString *token=[[NSUserDefaults standardUserDefaults] stringForKey:@"ready"];
        if(token.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
            NSString *f=[NSString stringWithFormat:@"ready-%@.txt",token.lastPathComponent];
            [@"READY" writeToFile:[dir stringByAppendingPathComponent:f] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        });
    }
}
- (void)checkContract {
    NSMutableArray *errors=[NSMutableArray array];
    #define CHECK(x, msg) do { if(!(x)) [errors addObject:(msg)]; } while(0)
    [_player layoutIfNeeded]; _hold=YES;
    BOOL ax=[NSProcessInfo.processInfo.arguments containsObject:@"-ax"];
    if(ax) CHECK([self.traitCollection.preferredContentSizeCategory isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge],@"Missing XXXL fixture trait");
    UITextView *lines=(UITextView *)FindView(_player,@"ymc.content.lyrics");
    UIImageView *art=(UIImageView *)FindView(_player,@"ymc.content.artwork");
    CHECK(art && art.image && !art.superview.hidden && lines && lines.hidden,@"Artwork entry mode invalid");
    for(NSInteger i=YMCPlayerActionCollapse; i<=YMCPlayerActionShuffle; ++i) {
        UIButton *b=[self button:(YMCPlayerAction)i]; NSUInteger before=_actions;
        CHECK(b && b.enabled,@"Missing/enabled control"); CHECK(b.bounds.size.width>=43.9 && b.bounds.size.height>=43.9,@"Target smaller than 44 points");
        [b sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_actions==before+1 && _last==i,@"Wrong/duplicate action");
    }
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Пауза"],@"Action mutated playback without snapshot");
    _hold=NO; [[self button:YMCPlayerActionPlayPause] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Воспроизвести"],@"Host state not applied");
    [[self button:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([self button:YMCPlayerActionLyrics].selected,@"Lyrics mode did not follow host snapshot");
    CHECK(!lines.hidden && art.superview.hidden && [lines.text isEqualToString:_model.lyrics],@"Visible stage did not switch or lost text");
    UISlider *slider=(UISlider *)FindControl(_player,@"ymc.transport.seek"); NSUInteger n=_seeks;
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.5f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n,@"Seek emitted during drag");[slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n+1 && fabs(_seek-107)<.001,@"Seek not committed at lift");
    n=_seeks; _hold=YES; slider.value=.25f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n+1 && fabs(_seek-53.5)<.001 && fabs(slider.value-.5f)<.001,@"Non-touch seek mutated state or duplicated request");
    _hold=NO; n=_seeks; [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.8f; [slider sendActionsForControlEvents:UIControlEventTouchCancel]; CHECK(_seeks==n,@"Cancelled drag committed");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.9f; _model.itemID=@"sample-2"; _model.lyrics=nil; _model.artwork=nil; [_player render:_model animated:NO];
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n,@"Old seek reached next item");
    CHECK(art.image==nil && !lines.hidden && [lines.text isEqualToString:@"Для этого трека текст не добавлен"],@"Stale artwork or text visible for next track");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; NSUInteger ownerN=_seeks; _player.delegate=nil; _player.delegate=self;
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==ownerN,@"Stale drag crossed delegate ownership");
    _model.seekable=NO; _model.availableActions=[NSIndexSet indexSetWithIndex:YMCPlayerActionCollapse]; [_player render:_model animated:NO];
    CHECK(!slider.enabled && ![self button:YMCPlayerActionPlayPause].enabled,@"Transport ignores capabilities");
    _player.delegate=nil; CHECK(![self button:YMCPlayerActionCollapse].enabled,@"Control enabled without owner");
    NSString *result=errors.count?[NSString stringWithFormat:@"FAIL: %@",[errors componentsJoinedByString:@"; "]]:@"PASS native host ownership, action routing, hit sizes, mode, seek and item cancellation";
    NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
    NSString *token=[[NSUserDefaults standardUserDefaults] stringForKey:@"receipt"];
    NSString *f=[NSString stringWithFormat:@"acceptance-%@.txt",token.lastPathComponent?:@"manual"];
    [result writeToFile:[dir stringByAppendingPathComponent:f] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    #undef CHECK
}
@end
@interface App : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation App
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds]; UIViewController *container=[UIViewController new]; FixtureVC *fixture=[FixtureVC new];
    self.window.rootViewController=container; [container addChildViewController:fixture];
    BOOL ax=[NSProcessInfo.processInfo.arguments containsObject:@"-ax"];
    UITraitCollection *traits=[UITraitCollection traitCollectionWithPreferredContentSizeCategory:ax?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge];
    [container setOverrideTraitCollection:traits forChildViewController:fixture]; fixture.view.frame=container.view.bounds; fixture.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [container.view addSubview:fixture.view];[fixture didMoveToParentViewController:container];
    self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char *argv[]){ @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(App.class)); } }
