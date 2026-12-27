#import <UIKit/UIKit.h>
#import <math.h>
#import "../Sources/YMCPlayerView.h"
// Standalone test harness. No audio, network, player library or launch into other apps.
static UIView *FindView(UIView *v, NSString *ident) {
    if([v.accessibilityIdentifier isEqualToString:ident])return v;
    for(UIView *sub in v.subviews){UIView *r=FindView(sub,ident);if(r)return r;}return nil;
}
static BOOL Inside(UIView *possible,UIView *ancestor){for(UIView *v=possible;v;v=v.superview)if(v==ancestor)return YES;return NO;}
static UIControl *FindControl(UIView *v, NSString *ident) {
    if([v isKindOfClass:UIControl.class] && [v.accessibilityIdentifier isEqualToString:ident])return (UIControl *)v;
    for(UIView *sub in v.subviews){UIControl *c=FindControl(sub,ident);if(c)return c;} return nil;
}
static UIImage *Cover(void) {
    NSString *path=[[NSBundle mainBundle] pathForResource:@"cover" ofType:@"png"];
    return [UIImage imageWithContentsOfFile:path];
}
@interface FixtureVC : UIViewController <YMCPlayerDelegate>
@end
@implementation FixtureVC {
    YMCPlayerView *_player; YMCPlayerState *_model; NSUInteger _actions, _seeks, _volumeChanges; YMCPlayerAction _last; double _seek; BOOL _hold;
}
- (void)loadView {
    _player=[[YMCPlayerView alloc]initWithFrame:UIScreen.mainScreen.bounds]; self.view=_player; _player.delegate=self;
    _model=[YMCPlayerState new]; _model.itemID=@"sample-1"; _model.title=@"После заката"; _model.artist=@"YMC Studio • демо";
    _model.artwork=Cover(); _model.duration=214; _model.elapsed=104; _model.playing=YES; _model.seekable=YES;
    _model.lyrics=@"Гаснет вечер.\nНад водой медленно загорается новый свет.\nУтро ближе, чем кажется.";
    BOOL coreOnly=[NSProcessInfo.processInfo.arguments containsObject:@"-coreOnly"];
    _model.availableActions=[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(YMCPlayerActionCollapse,coreOnly?YMCPlayerActionShuffle+1:YMCPlayerActionOutput+1)];
    _model.volumeAvailable=!coreOnly;_model.volume=.28;_model.favorite=YES;_model.outputDisplayName=coreOnly?nil:@"Системный выход";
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
        case YMCPlayerActionFavorite:_model.favorite=!_model.favorite;break;
        default: break; // Fixture only records navigation; no fake menu or other engine.
    } [_player render:_model animated:YES];
}
- (void)playerView:(YMCPlayerView *)view requestSeek:(NSTimeInterval)seconds forItemID:(NSString *)itemID { if(![_model.itemID isEqualToString:itemID])return; _seeks++; _seek=seconds; if(_hold)return; _model.elapsed=seconds; [view render:_model animated:NO]; }
- (void)playerView:(YMCPlayerView *)view requestVolume:(float)value forItemID:(NSString *)itemID {if(![_model.itemID isEqualToString:itemID]||!_model.volumeAvailable)return;_volumeChanges++;if(_hold)return;_model.volume=value;[view render:_model animated:NO];}
- (UIButton *)button:(YMCPlayerAction)a { return (UIButton *)FindControl(_player,[NSString stringWithFormat:@"ymc.action.%ld",(long)a]); }
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated]; NSArray *args=NSProcessInfo.processInfo.arguments;
    if ([args containsObject:@"-acceptance"]){ dispatch_async(dispatch_get_main_queue(),^{ [self checkContract]; }); }
    else {
        if ([args containsObject:@"-lyrics"]){ _model.lyricsVisible=YES; _model.activeLyricsRange=[_model.lyrics rangeOfString:@"Над водой медленно загорается новый свет."];[_player render:_model animated:NO]; }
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
    UISlider *volume=(UISlider *)FindControl(_player,@"ymc.transport.volume");
    CHECK(volume&&volume.enabled,@"Declared real host volume absent");
    NSUInteger vn=_volumeChanges;[volume sendActionsForControlEvents:UIControlEventTouchDown];volume.value=.6;[volume sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_volumeChanges==vn,@"Volume emitted during drag");[volume sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(_volumeChanges==vn+1&&fabs(volume.value-.28)<.001,@"Volume committed speculatively or wrong route");
    CGRect cover=[art convertRect:art.bounds toView:_player];
    CGRect sliderFrame=[FindControl(_player,@"ymc.transport.seek") convertRect:FindControl(_player,@"ymc.transport.seek").bounds toView:_player];
    CGRect titleFrame=[FindView(_player,@"ymc.track.title") convertRect:FindView(_player,@"ymc.track.title").bounds toView:_player];
    BOOL portrait=_player.bounds.size.height>_player.bounds.size.width;
    if(portrait)CHECK(CGRectGetMaxY(cover)<CGRectGetMinY(titleFrame)&&CGRectGetMaxY(titleFrame)<=CGRectGetMinY(sliderFrame),@"Artwork/metadata/timeline overlap");
    if(!ax&&portrait&&_player.bounds.size.height>=800)CHECK(cover.size.width>=.83*_player.bounds.size.width,@"Artwork narrower than intended");
    for(NSInteger i=YMCPlayerActionCollapse; i<=YMCPlayerActionOutput; ++i) {
        UIButton *b=[self button:(YMCPlayerAction)i]; NSUInteger before=_actions;
        CHECK(b && b.enabled,@"Missing/enabled control"); CHECK(b.bounds.size.width>=43.9 && b.bounds.size.height>=43.9,@"Target smaller than 44 points");
        if(i!=YMCPlayerActionCollapse&&i!=YMCPlayerActionYMC){
            UIImage *glyph=[b imageForState:UIControlStateNormal];
            CHECK(glyph&&glyph.renderingMode==UIImageRenderingModeAlwaysTemplate&&glyph.size.width>15&&glyph.size.height>15,@"Rounded action template unavailable");
        }
        if(!ax&&portrait&&_player.bounds.size.height>=800){
            CGPoint center=[b convertPoint:CGPointMake(CGRectGetMidX(b.bounds),CGRectGetMidY(b.bounds)) toView:_player];
            CHECK(Inside([_player hitTest:center withEvent:nil],b),@"Control center not reachable in resting layout");
        }
        [b sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_actions==before+1 && _last==i,@"Wrong/duplicate action");
    }
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Пауза"],@"Action mutated playback without snapshot");
    UIImage *pauseGlyph=[[self button:YMCPlayerActionPlayPause] imageForState:UIControlStateNormal];
    _hold=NO; [[self button:YMCPlayerActionPlayPause] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(![pauseGlyph isEqual:[[self button:YMCPlayerActionPlayPause] imageForState:UIControlStateNormal]],@"Play/pause glyph did not follow host snapshot");
    UIButton *repeatButton=[self button:YMCPlayerActionRepeat];UIImage *normalRepeat=[repeatButton imageForState:UIControlStateNormal];
    [repeatButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([normalRepeat isEqual:[repeatButton imageForState:UIControlStateNormal]]&&repeatButton.selected,@"Repeat All should keep normal glyph and mark selection");
    [repeatButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(![normalRepeat isEqual:[repeatButton imageForState:UIControlStateNormal]]&&repeatButton.selected,@"Repeat One glyph or selection missing");
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Воспроизвести"],@"Host state not applied");
    [[self button:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([self button:YMCPlayerActionLyrics].selected,@"Lyrics mode did not follow host snapshot");
    CHECK(!lines.hidden && art.superview.hidden && [lines.text isEqualToString:_model.lyrics],@"Visible stage did not switch or lost text");
    [_player layoutIfNeeded];UIImageView *thumb=(UIImageView *)FindView(_player,@"ymc.content.compactArtwork");
    CHECK(thumb.image&&fabs(thumb.bounds.size.width-72)<.5&&!thumb.superview.superview.hidden,@"Compact lyric artwork missing");
    CGRect after=[FindControl(_player,@"ymc.transport.seek") convertRect:FindControl(_player,@"ymc.transport.seek").bounds toView:_player];
    CHECK(fabs(CGRectGetMidY(after)-CGRectGetMidY(sliderFrame))<2,@"Lyrics moved shared timeline");
    CHECK([lines.attributedText attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL]!=nil,@"Lyrics typography missing");
    _model.activeLyricsRange=NSMakeRange(0,6);[_player render:_model animated:NO];
    UIColor *current=[lines.attributedText attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
    UIColor *later=[lines.attributedText attribute:NSForegroundColorAttributeName atIndex:8 effectiveRange:NULL];
    CHECK(current && later && ![current isEqual:later],@"Explicit host lyric range not reflected");
    CHECK([lines.accessibilityValue isEqualToString:_model.lyrics],@"Dim lyrics lost accessibility text");
    _model.activeLyricsRange=NSMakeRange(NSNotFound,0);[_player render:_model animated:NO];
    UISlider *slider=(UISlider *)FindControl(_player,@"ymc.transport.seek"); NSUInteger n=_seeks;
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.5f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n,@"Seek emitted during drag");[slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n+1 && fabs(_seek-107)<.001,@"Seek not committed at lift");
    n=_seeks; _hold=YES; slider.value=.25f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n+1 && fabs(_seek-53.5)<.001 && fabs(slider.value-.5f)<.001,@"Non-touch seek mutated state or duplicated request");
    _hold=NO; n=_seeks; [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.8f; [slider sendActionsForControlEvents:UIControlEventTouchCancel]; CHECK(_seeks==n,@"Cancelled drag committed");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.9f;[volume sendActionsForControlEvents:UIControlEventTouchDown];volume.value=.9;vn=_volumeChanges;_model.itemID=@"sample-2"; _model.lyrics=nil; _model.artwork=nil; [_player render:_model animated:NO];
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n,@"Old seek reached next item");
    [volume sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(_volumeChanges==vn,@"Old volume drag reached next item");
    CHECK(art.image==nil && thumb.image==nil && !lines.hidden && [lines.text isEqualToString:@"Для этого трека текст не добавлен"],@"Stale artwork or text visible for next track");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; NSUInteger ownerN=_seeks; _player.delegate=nil; _player.delegate=self;
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==ownerN,@"Stale drag crossed delegate ownership");
    _model.seekable=NO; _model.volumeAvailable=NO;_model.availableActions=[NSIndexSet indexSetWithIndex:YMCPlayerActionCollapse]; [_player render:_model animated:NO];
    CHECK(!slider.enabled && ![self button:YMCPlayerActionPlayPause].enabled,@"Transport ignores capabilities");
    CHECK(FindControl(_player,@"ymc.transport.volume")==nil&&![self button:YMCPlayerActionFavorite]&&![self button:YMCPlayerActionMore]&&![self button:YMCPlayerActionOutput],@"Optional actions visible without host capabilities");
    _player.delegate=nil; CHECK(![self button:YMCPlayerActionCollapse].enabled,@"Control enabled without owner");
    NSString *result=errors.count?[NSString stringWithFormat:@"FAIL: %@",[errors componentsJoinedByString:@"; "]]:@"PASS native host ownership, action routing, hit targets, layout, mode, lyric authority, seek and item cancellation";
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
