// Synthetic simulator-only cooperating test host. All real menu code and
// renderer are reused, not recreated. Never compile device bundles.
#import "PanelSupport.inc"
#import "../Player/YMCPlayerView.h"
#import <QuartzCore/QuartzCore.h>
#import "LyricsStyle.h"
#import "LyricsController.inc"

// The old fixture normally links native-host style code. For THIS target,
// all such operations are unavailable and even accidental calls abort.
BOOL YMCNativeGlassEnabled(void){return NO;}
void YMCSetNativeGlassEnabled(BOOL enabled){(void)enabled;FORBID();}
BOOL YMCNativeGlassDiagnosticsAvailable(void){return NO;}
BOOL YMCNativeGlassDiagnosticsBegin(void){FORBID();return NO;}
BOOL YMCNativeGlassDiagnosticsRunning(void){return NO;}
NSString *YMCNativeGlassDiagnosticsReport(void){FORBID();return nil;}
BOOL YMCNativeGlassBackgroundProbeBegin(UIWindowScene *scene){(void)scene;FORBID();return NO;}
BOOL YMCNativeGlassBackgroundProbeRunning(void){return NO;}
void YMCNativeGlassBackgroundProbeStop(void){FORBID();}
NSString *YMCNativeGlassBackgroundProbeReport(void){FORBID();return nil;}

static void Require(BOOL condition,NSString *message) {
    if(!condition){NSLog(@"FAIL synthetic YMC menu: %@",message);abort();}
}
static UIView *FindView(UIView *v,NSString *identifier) {
    if([v.accessibilityIdentifier isEqualToString:identifier])return v;
    for(UIView *child in v.subviews){UIView *r=FindView(child,identifier);if(r)return r;}
    return nil;
}
static BOOL HasText(UIView *v,NSString *text) {
    if([v isKindOfClass:UILabel.class]&&[((UILabel *)v).text isEqualToString:text])return YES;
    if([v isKindOfClass:UIButton.class]&&[((UIButton *)v).currentTitle isEqualToString:text])return YES;
    for(UIView *child in v.subviews)if(HasText(child,text))return YES;
    return NO;
}
static void SettleSheet(void) {
    // Same guarded completion as the original PanelMain unanimated fixture.
    [gRoot.view setNeedsLayout];[gRoot.view layoutIfNeeded];
    Redraw();[gSheet layoutIfNeeded];[gScroll layoutIfNeeded];[gStack layoutIfNeeded];
    if(gSheetTransitionPending){
        Require(![UIView areAnimationsEnabled],@"unexpected animation");
        Require(FinishSheetTransition(gSheetTransitionGeneration,gSheetOpen,YES),
                @"could not settle sheet transition");
    }
}
static UIImage *SyntheticCover(void) {
    // Original tiny geometric swatch. No recordings, albums or remote artwork.
    return [[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(96,96)]
        imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        [[UIColor colorWithRed:.23 green:.45 blue:.56 alpha:1] setFill];UIRectFill(CGRectMake(0,0,96,96));
        [[UIColor colorWithRed:.72 green:.35 blue:.47 alpha:1] setFill];
        UIRectFill(CGRectMake(17,21,62,54));
        [[UIColor colorWithRed:.14 green:.16 blue:.19 alpha:1] setFill];
        UIRectFill(CGRectMake(39,36,20,27));
        (void)ctx;
    }];
}
@interface ProbeRenderer : NSObject<YMCPlayerAppearanceRenderer>
@property(nonatomic,copy) BOOL (^apply)(YMCPlayerAppearance);
@end
@implementation ProbeRenderer
- (BOOL)ymcApplyPlayerAppearance:(YMCPlayerAppearance)mode {return self.apply?self.apply(mode):NO;}
@end
static NSString *ArgumentValue(NSString *key) {
    NSArray *args=NSProcessInfo.processInfo.arguments;
    NSUInteger idx=[args indexOfObject:key];
    return idx!=NSNotFound&&idx+1<args.count?args[idx+1]:nil;
}
static void WriteReceipt(NSString *name,NSString *result) {
    Require(name.length>0&&name.length<150&&[name.lastPathComponent isEqualToString:name],@"invalid receipt filename");
    NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
    NSError *error=nil;
    Require([[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error],@"receipt dir failed");
    NSString *path=[dir stringByAppendingPathComponent:name];
    Require(![[NSFileManager defaultManager] fileExistsAtPath:path],@"old receipt present");
    Require([result writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:&error],@"receipt write failed");
    NSLog(@"%@",result);
}
static NSString *RunToken(void) {
    NSString *token=ArgumentValue(@"--token");
    NSCharacterSet *allowed=[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-"];
    Require(token.length>=12&&token.length<=80&&[token rangeOfCharacterFromSet:allowed.invertedSet].location==NSNotFound,@"fresh token required");
    return token;
}
@interface SyntheticMenuScene : UIResponder<UIWindowSceneDelegate,YMCPlayerDelegate,YMCPlayerAppearanceRenderer>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) YMCPlayerView *player;
@property(nonatomic,strong) YMCPlayerState *state;
@property(nonatomic,strong) FixtureLyricsVC *lyricsController;
@property(nonatomic,strong) CADisplayLink *captureLink;
@property(nonatomic,copy) NSString *captureMode,*captureToken;
@property(nonatomic) CGRect lastCaptureRect;
@property(nonatomic) NSUInteger readyFrames;
@property(nonatomic) NSUInteger menuRequests,appearanceApplications,lyricsRequests;
@property(nonatomic) BOOL rejectNext,detachDuringApply;
@property(nonatomic) BOOL tested;
- (void)runChecks;
- (void)prepareCapture;
- (void)checkLyrics:(NSUInteger)active;
- (UIButton *)actualControl:(YMCPlayerAction)action;
@end
@implementation SyntheticMenuScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    (void)session;(void)options;
    Require([scene isKindOfClass:UIWindowScene.class],@"expected window scene");
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];
    UIViewController *host=[UIViewController new];host.view.backgroundColor=UIColor.blackColor;
    self.player=[[YMCPlayerView alloc]initWithFrame:host.view.bounds];
    self.player.delegate=self;self.player.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [host.view addSubview:self.player];
    self.window.rootViewController=host;[self.window makeKeyAndVisible];
    self.state=[YMCPlayerState new];
    self.state.itemID=@"sample-1";
    self.state.title=@"SYNTHETIC TEST HOST";self.state.artist=@"No audio · local UI only";
    self.state.artwork=SyntheticCover();self.state.duration=120;self.state.elapsed=30;
    NSMutableIndexSet *actions=[NSMutableIndexSet indexSetWithIndex:YMCPlayerActionYMC];
    [actions addIndex:YMCPlayerActionLyrics];self.state.availableActions=actions;
    self.state.chromeStyle=YMCPlayerChromeStyleArtwork;
    [self.player render:self.state animated:NO];
    // The V9 synthetic content controller is explicitly owned/mounted by this host,
    // not created or styled by the renderer. The original V9 controller is reused.
    self.lyricsController=[FixtureLyricsVC new];
    [host addChildViewController:self.lyricsController];
    UIView *slot=self.player.hostLyricsContainer,*content=self.lyricsController.view;
    content.frame=slot.bounds;content.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [slot addSubview:content];[self.lyricsController didMoveToParentViewController:host];
    Require([self.player markHostLyricsContentReady:content forItemID:self.state.itemID owner:self generation:self.player.hostLyricsBindingGeneration],@"host lyrics bind failed");
    // Exactly the actual own menu builder, as in the existing preview.
    // No startup function, runtime hook, player interception or service.
    NSUInteger existingWindows=((UIWindowScene *)scene).windows.count;
    Require(!YMCOpenSettingsInScene((UIWindowScene *)scene)&&gWindow==nil&&((UIWindowScene *)scene).windows.count==existingWindows,
            @"endpoint created an overlay without host setup");
    gSafeMode=NO;BuildUI((UIWindowScene *)scene);
    Require(gSheet&&gStack&&gSheetCloseButton,@"real settings sheet did not build");
}
- (void)playerView:(YMCPlayerView *)view requestAction:(YMCPlayerAction)action forItemID:(NSString *)itemID {
    Require(view==self.player&&[itemID isEqualToString:self.state.itemID],@"unsupported/stale renderer action");
    if(action==YMCPlayerActionYMC){
        self.menuRequests++;
        Require(YMCOpenSettingsInScene(self.window.windowScene),@"public own menu entry rejected valid exact scene");
    }else if(action==YMCPlayerActionLyrics){
        self.lyricsRequests++;
        YMCPlayerState *next=[self.state copy];next.lyricsVisible=!next.lyricsVisible;
        [self.player render:next animated:NO];self.state=next;
    }else FORBID();
}
- (void)playerView:(YMCPlayerView *)view requestSeek:(NSTimeInterval)seconds forItemID:(NSString *)itemID {
    (void)view;(void)seconds;(void)itemID;FORBID();
}
- (BOOL)ymcApplyPlayerAppearance:(YMCPlayerAppearance)appearance {
    if(!NSThread.isMainThread||self.player.window!=self.window)return NO;
    if(self.rejectNext){self.rejectNext=NO;return NO;}
    YMCPlayerState *next=[self.state copy];
    next.chromeStyle=appearance==YMCPlayerAppearanceOLED?YMCPlayerChromeStyleOLED:YMCPlayerChromeStyleArtwork;
    [self.player render:next animated:NO];
    if(self.player.appliedChromeStyle!=next.chromeStyle)return NO;
    self.state=next;self.appearanceApplications++;
    if(self.detachDuringApply){self.detachDuringApply=NO;YMCUnregisterPlayerAppearanceRenderer(self);}
    return YES;
}
- (UIButton *)actualControl:(YMCPlayerAction)action {
    UIView *v=FindView(self.player,[NSString stringWithFormat:@"ymc.action.%ld",(long)action]);
    Require([v isKindOfClass:UIButton.class],@"real renderer control missing");
    UIButton *button=(UIButton *)v;
    [self.window.rootViewController.view layoutIfNeeded];
    Require(button.enabled&&button.window==self.window&&button.isAccessibilityElement&&CGRectGetWidth(button.bounds)>=44&&CGRectGetHeight(button.bounds)>=44,@"renderer action not enabled/accessible");
    CGPoint local=CGPointMake(CGRectGetMidX(button.bounds),CGRectGetMidY(button.bounds));
    CGPoint hostPoint=[button convertPoint:local toView:self.window];
    UIView *hit=[self.window hitTest:hostPoint withEvent:nil];
    Require(hit==button||[hit isDescendantOfView:button],@"native button center not hittable");
    // UIKit documents UIView conversion within one window; cross-window
    // geometry must go through the explicit UIWindow conversion API.
    CGPoint overlayPoint=[self.window convertPoint:hostPoint toWindow:gWindow];
    Require(![gWindow hitTest:overlayPoint withEvent:nil],@"existing overlay blocks native action center");
    return button;
}
- (void)openByActualThirdButton {
    UIButton *button=[self actualControl:YMCPlayerActionYMC];
    NSUInteger before=self.menuRequests;
    uint64_t generation=gSheetTransitionGeneration,serial=gDialogPresentationSerial;
    UIWindow *originalWindow=gWindow;NSUInteger windows=self.window.windowScene.windows.count;
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    SettleSheet();
    Require(self.menuRequests==before+1&&gSheetOpen&&!gSheet.hidden,@"native control did not open real menu");
    Require(gWindow==originalWindow&&self.window.windowScene.windows.count==windows&&gSheetTransitionGeneration==generation+1&&gDialogPresentationSerial==serial,
            @"opening endpoint created/replaced a window or advanced unexpected presentation state");
    Require(YMCOpenSettingsInScene(self.window.windowScene)&&gSheetTransitionGeneration==generation+1&&gDialogPresentationSerial==serial,
            @"settled repeated request was not idempotent");
    Require(gSheet.window==gWindow&&gStack.window==gWindow&&gWindow.windowScene==self.window.windowScene,
            @"settings opened in wrong scene or duplicate presentation");
    Require(gSheet.accessibilityViewIsModal&&gDlg==nil,@"expected full settings, not theme-only dialog");
    Require(HasText(gStack,@"Защита")&&HasText(gStack,@"Трек и тексты")&&HasText(gStack,@"Данные и проверка")&&
            HasText(gStack,@"История и статистика")&&HasText(gStack,@"Прозрачность панели"),@"full real settings sections missing");
    Require(gSwMain.window==gWindow&&gSwBlock.window==gWindow&&gPanelTransparencySlider.window==gWindow&&gLyricsImportButton.window==gWindow,
            @"existing real controls missing");
}
- (void)checkMode:(YMCPlayerAppearance)mode {
    BOOL oled=mode==YMCPlayerAppearanceOLED;
    Require(self.player.appliedChromeStyle==(oled?YMCPlayerChromeStyleOLED:YMCPlayerChromeStyleArtwork),@"renderer did not apply selected mode");
    UIView *field=FindView(self.player,@"ymc.chrome.coverField");
    UIView *album=FindView(self.player,@"ymc.content.artwork");
    Require([field isKindOfClass:UIImageView.class]&&field.hidden==oled,@"actual cover-derived field visibility incorrect");
    Require([album isKindOfClass:UIImageView.class]&&((UIImageView *)album).image==self.state.artwork,@"cover artwork altered");
    Require([self.state.itemID isEqualToString:@"sample-1"],@"appearance changed the item");
    if(oled){
        CGFloat white=1,alpha=0;
        Require([self.player.backgroundColor getWhite:&white alpha:&alpha]&&white==0&&alpha==1,@"OLED field not exactly black");
    }
}
- (void)enterLyrics {
    Require(!gSheetOpen&&!self.state.lyricsVisible,@"lyrics fixture expected artwork first");
    NSUInteger old=self.lyricsRequests;
    [[self actualControl:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    [self.window.rootViewController.view layoutIfNeeded];
    Require(self.lyricsRequests==old+1&&self.state.lyricsVisible,@"real lyric action failed");
    [self checkLyrics:0];
}
- (void)checkLyrics:(NSUInteger)active {
    UITextView *text=self.lyricsController.textView;
    UIView *slot=self.player.hostLyricsContainer;
    Require(self.player.isHostLyricsContentReady&&!slot.hidden&&slot.subviews.count==1&&text.superview==slot&&self.lyricsController.parentViewController==self.window.rootViewController,
            @"native content-only lyric slot not owned/visible");
    Require(self.lyricsController.activeLineIndex==active&&text.isAccessibilityElement&&
            [text.accessibilityValue containsString:text.attributedText.string],
            @"host active index or full accessible text missing");
    for(NSUInteger n=0;n<FIXTURE_LYRICS_COUNT(fixture_lyrics_sample1);n++)
        Require(FixtureLineStyleMatches(text,n,active),@"V9 centered lyric font/opacity/spacing changed");
}
- (void)checkHostWrappingProbe {
    // Host-only transient typography regression. Keep the original V9
    // controller byte-for-byte and restore the actual content afterwards.
    UITextView *text=self.lyricsController.textView;
    NSAttributedString *before=[text.attributedText copy];NSString *ax=[text.accessibilityValue copy];CGPoint offset=text.contentOffset;
    NSDictionary *style=[before attributesAtIndex:0 effectiveRange:NULL];
    UIFont *base=style[NSFontAttributeName];NSParagraphStyle *paragraph=style[NSParagraphStyleAttributeName];
    Require(paragraph.alignment==NSTextAlignmentCenter&&paragraph.lineBreakMode==NSLineBreakByWordWrapping,@"host wrapping policy changed");
    NSString *longProbe=@"Это длинная тестовая строка интерфейса, которая переносится по словам и остаётся по центру.";
    CGFloat width=CGRectGetWidth(text.bounds)-text.textContainerInset.left-text.textContainerInset.right;
    Require(width>100&&base,@"visible lyric text width unavailable");
    UITraitCollection *xxxl=[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge];
    UIFont *large=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle1] scaledFontForFont:base compatibleWithTraitCollection:xxxl];
    Require(large.pointSize>base.pointSize,@"synthetic host XXXL font did not scale");
    for(UIFont *font in @[base,large]){
        NSMutableDictionary *attrs=[style mutableCopy];attrs[NSFontAttributeName]=font;
        NSAttributedString *probe=[[NSAttributedString alloc]initWithString:longProbe attributes:attrs];
        // Host test data only, not song lyrics. Measure actual visible UITextView.
        text.attributedText=probe;text.accessibilityValue=longProbe;[text layoutIfNeeded];
        CGSize fit=[text sizeThatFits:CGSizeMake(CGRectGetWidth(text.bounds),CGFLOAT_MAX)];
        Require(fit.height-text.textContainerInset.top-text.textContainerInset.bottom>font.lineHeight*1.6&&
                [text.accessibilityValue isEqualToString:longProbe],@"long centered host probe did not wrap or expose full text");
    }
    text.attributedText=before;text.accessibilityValue=ax;[text layoutIfNeeded];[text setContentOffset:offset animated:NO];
    [self checkLyrics:self.lyricsController.activeLineIndex];
}
- (void)scrollAppearanceIntoView {
    Require(gAppearanceRow.superview==gPlayerSettingsRows&&gSwAppearance.enabled,@"registered switch not attached");
    SettleSheet();
    CGRect target=[gSwAppearance convertRect:gSwAppearance.bounds toView:gScroll];
    UIEdgeInsets inset=gScroll.adjustedContentInset;CGFloat usable=gScroll.bounds.size.height-inset.top-inset.bottom;
    CGFloat maxY=MAX(-inset.top,gScroll.contentSize.height-gScroll.bounds.size.height+inset.bottom);
    CGFloat centered=CGRectGetMidY(target)-inset.top-usable/2;
    [gScroll setContentOffset:CGPointMake(0,MIN(maxY,MAX(-inset.top,centered))) animated:NO];
    [gScroll layoutIfNeeded];
    Require(VisibleSheetFocus(gSwAppearance)&&CGRectGetWidth(gSwAppearance.bounds)>=44&&CGRectGetHeight(gSwAppearance.bounds)>=44,
            @"actual switch must be within scroll viewport");
    CGPoint p=[gSwAppearance convertPoint:CGPointMake(CGRectGetMidX(gSwAppearance.bounds),CGRectGetMidY(gSwAppearance.bounds)) toView:gWindow];
    UIView *hit=[gWindow hitTest:p withEvent:nil];
    Require(hit==gSwAppearance||[hit isDescendantOfView:gSwAppearance],@"visible switch center not hit-tested");
}
- (void)closeMenu {
    [gSheetCloseButton sendActionsForControlEvents:UIControlEventTouchUpInside];SettleSheet();
    Require(!gSheetOpen&&gSheet.hidden,@"real sheet close failed");
}
- (void)sceneDidBecomeActive:(UIScene *)scene {
    (void)scene;if(self.tested)return;self.tested=YES;
    dispatch_async(dispatch_get_main_queue(),^{
        if(ArgumentValue(@"--capture"))[self prepareCapture];else [self runChecks];
    });
}
- (void)checkClosedEndpointGuards {
    UIWindowScene *scene=self.window.windowScene;uint64_t generation=gSheetTransitionGeneration;
    Require(!YMCOpenSettingsInScene(nil)&&gSheetTransitionGeneration==generation,@"nil scene mutated panel");
    __block BOOL offMain=YES,actuallyOffMain=NO;
    dispatch_semaphore_t done=dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
        actuallyOffMain=!NSThread.isMainThread;
        offMain=YMCOpenSettingsInScene(scene);
        dispatch_semaphore_signal(done);
    });
    // dispatch_sync to a concurrent queue may execute on the caller, so
    // explicitly prove this call ran off-main and bound the wait.
    Require(dispatch_semaphore_wait(done,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0&&
            actuallyOffMain&&!offMain&&gSheetTransitionGeneration==generation,@"background menu request mutated UI");
    for(UIScene *other in UIApplication.sharedApplication.connectedScenes)
        if(other!=scene&&[other isKindOfClass:UIWindowScene.class])
            Require(!YMCOpenSettingsInScene((UIWindowScene *)other)&&gSheetTransitionGeneration==generation,@"other scene accepted");
    gWindow.hidden=YES;
    Require(!YMCOpenSettingsInScene(scene)&&gSheetTransitionGeneration==generation,@"hidden overlay accepted");
    gWindow.hidden=NO;SettleSheet();
}
- (void)checkOwnModalAndTransition {
    UIWindowScene *scene=self.window.windowScene;
    // Exercise the actual own custom modal on the actual existing sheet;
    // this is synthetic text and no underlying menu business action.
    ShowDialog(@"TEST MODAL",@"Local endpoint guard check.",nil,@[@"OK"],nil);
    Require(gDlg!=nil,@"fixture modal failed");
    uint64_t generation=gSheetTransitionGeneration,serial=gDialogPresentationSerial;
    Require(!YMCOpenSettingsInScene(scene)&&gSheetTransitionGeneration==generation&&gDialogPresentationSerial==serial,
            @"own modal request was accepted");
    DismissDialog();SettleSheet();
    // A real active close transition must reject an open request until
    // completion. Reduce Motion can make this transition synchronous;
    // enforce the negative case whenever an actual transition exists.
    [UIView setAnimationsEnabled:YES];
    [gSheetCloseButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    BOOL pending=gSheetTransitionPending;
    uint64_t closing=gSheetTransitionGeneration;
    if(pending)Require(!YMCOpenSettingsInScene(scene)&&gSheetTransitionGeneration==closing,@"transition request accepted");
    else NSLog(@"NOTE: synchronous close (transition rejection not observed on this run)");
    [UIView setAnimationsEnabled:NO];
    SettleSheet();Require(!gSheetOpen&&gSheet.hidden,@"guard close did not finish");
}
- (void)runChecks {
    NSString *token=RunToken();
    BOOL restore=[NSProcessInfo.processInfo.arguments containsObject:@"--restore"];
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    if(!restore)[defaults removeObjectForKey:YMCAppearanceDefaultsKey];
    YMCPlayerAppearance initial=restore?YMCPlayerAppearanceOLED:YMCPlayerAppearanceArtwork;
    Require(YMCPreferredPlayerAppearance()==initial,@"wrong persisted preference before renderer registration");
    [UIView setAnimationsEnabled:NO];
    [self.window.rootViewController.view setNeedsLayout];[self.window.rootViewController.view layoutIfNeeded];SettleSheet();
    Require(gAppearanceRow.superview==nil&&gSwAppearance.window==nil,@"unregistered setting exposed");
    [self checkClosedEndpointGuards];
    [self openByActualThirdButton];
    [self checkOwnModalAndTransition];
    [self openByActualThirdButton];
    Require(gAppearanceRow.superview==nil&&FindView(gStack,@"ymc.settings.playerAppearance")==nil,@"unregistered menu row exposed");
    self.rejectNext=YES;
    Require(!YMCRegisterPlayerAppearanceRenderer(self)&&gAppearanceRow.superview==nil&&YMCPreferredPlayerAppearance()==initial,@"rejected registration exposed or persisted setting");
    [self closeMenu];
    [self enterLyrics];
    [self checkHostWrappingProbe];
    [self.lyricsController showActiveLineIndex:1 animated:NO];[self checkLyrics:1];
    NSAttributedString *original=[self.lyricsController.textView.attributedText copy];
    NSString *originalAX=[self.lyricsController.textView.accessibilityValue copy];
    CGPoint originalOffset=self.lyricsController.textView.contentOffset;
    UITextView *originalView=self.lyricsController.textView;
    [self openByActualThirdButton];
    Require(YMCRegisterPlayerAppearanceRenderer(self),@"cooperating adapter registration failed");
    NSUInteger applied=self.appearanceApplications;
    Require(YMCRegisterPlayerAppearanceRenderer(self)&&self.appearanceApplications==applied,@"duplicate registration not idempotent");
    ProbeRenderer *competitor=[ProbeRenderer new];competitor.apply=^BOOL(YMCPlayerAppearance mode){(void)mode;FORBID();return NO;};
    Require(!YMCRegisterPlayerAppearanceRenderer(competitor),@"competing owner registered");
    YMCUnregisterPlayerAppearanceRenderer(competitor);
    [self scrollAppearanceIntoView];
    Require([gSwAppearance.accessibilityLabel isEqualToString:@"Чёрный фон OLED"]&&gSwAppearance.accessibilityHint.length>0&&gSwAppearance.on==restore,@"switch label/value mismatch");
    [self checkMode:initial];
    Require([gSwAppearance accessibilityActivate],@"actual switch accessibility action failed");SettleSheet();
    YMCPlayerAppearance selected=restore?YMCPlayerAppearanceArtwork:YMCPlayerAppearanceOLED;
    NSString *expected=restore?@"artwork":@"oled";
    Require(self.appearanceApplications==applied+1&&gSwAppearance.on==(!restore)&&[[defaults stringForKey:YMCAppearanceDefaultsKey] isEqualToString:expected],@"renderer or canonical persistence failed");
    [self checkMode:selected];[self checkLyrics:1];
    Require(self.lyricsController.textView==originalView&&[originalView.attributedText isEqualToAttributedString:original]&&[originalView.accessibilityValue isEqualToString:originalAX]&&fabs(originalView.contentOffset.y-originalOffset.y)<1,@"appearance changed owned lyrics, AX or scroll");
    // Detach while the real menu is open; even a delayed UIControl event
    // from the retired switch must not invoke a renderer or save anything.
    M3Switch *retired=gSwAppearance;applied=self.appearanceApplications;
    YMCUnregisterPlayerAppearanceRenderer(self);SettleSheet();
    Require(gAppearanceRow.superview==nil&&retired.window==nil&&!retired.enabled,@"unregistered row retained");
    [retired sendActionsForControlEvents:UIControlEventValueChanged];
    Require(self.appearanceApplications==applied&&YMCPreferredPlayerAppearance()==selected,@"retired action applied or persisted");
    [self closeMenu];[self openByActualThirdButton];
    Require(gAppearanceRow.superview==nil,@"reopening exposed unregistered row");
    // Temporary cooperating proxy with the real host render callback. The
    // bridge holds it weakly; releasing the last owner removes the row.
    __weak SyntheticMenuScene *weakHost=self;
    ProbeRenderer *proxy=[ProbeRenderer new];
    proxy.apply=^BOOL(YMCPlayerAppearance mode){return [weakHost ymcApplyPlayerAppearance:mode];};
    __weak ProbeRenderer *weakProxy=proxy;
    Require(YMCRegisterPlayerAppearanceRenderer(proxy),@"proxy registration failed");
    proxy=nil;SettleSheet();
    Require(!weakProxy&&gAppearanceRow.superview==nil,@"dead adapter left a visible setting");
    Require(YMCRegisterPlayerAppearanceRenderer(self),@"saved state re-registration failed");
    [self scrollAppearanceIntoView];self.rejectNext=YES;
    Require([gSwAppearance accessibilityActivate],@"refusal interaction not dispatched");SettleSheet();
    Require(gAppearanceRow.superview==nil&&YMCPreferredPlayerAppearance()==selected,@"refused application persisted or kept stale switch");
    Require(YMCRegisterPlayerAppearanceRenderer(self),@"post-refusal registration failed");
    [self scrollAppearanceIntoView];self.detachDuringApply=YES;
    Require([gSwAppearance accessibilityActivate],@"detach interaction not dispatched");SettleSheet();
    Require(gAppearanceRow.superview==nil&&YMCPreferredPlayerAppearance()==selected,@"callback detach persisted or kept stale switch");
    Require(YMCRegisterPlayerAppearanceRenderer(self),@"post-detach registration failed");
    [self scrollAppearanceIntoView];[self checkMode:selected];[self checkLyrics:1];
    Require(self.lyricsController.textView==originalView&&[originalView.attributedText isEqualToAttributedString:original]&&[originalView.accessibilityValue isEqualToString:originalAX]&&fabs(originalView.contentOffset.y-originalOffset.y)<1,@"lyric owner, text, AX or scroll changed during bridge lifecycle");
    Require([[defaults stringForKey:YMCAppearanceDefaultsKey] isEqualToString:expected],@"canonical value not retained");
    [defaults synchronize];[UIView setAnimationsEnabled:YES];
    NSString *stage=restore?@"restore":@"fresh";
    NSString *result=[NSString stringWithFormat:@"PASS synthetic test host only · original full menu via renderer third button · mode=%@ · stage=%@ token=%@ · scene-bound public entry/guards/idempotence · V9 centered lyric owner/format intact · register/reject/duplicate/compete/detach/weak owner/refusal/retired event · visible UIControl hit check · NSUserDefaults\n",expected,stage,token];
    WriteReceipt([NSString stringWithFormat:@"acceptance-%@.txt",token],result);
}
- (void)prepareCapture {
    self.captureMode=ArgumentValue(@"--capture");self.captureToken=RunToken();
    NSArray *modes=@[@"artwork",@"oledLyrics",@"menuTop",@"menuAppearance"];
    Require([modes containsObject:self.captureMode],@"unknown capture mode");
    [UIView setAnimationsEnabled:NO];
    [self.window.rootViewController.view setNeedsLayout];[self.window.rootViewController.view layoutIfNeeded];SettleSheet();
    BOOL artwork=[self.captureMode isEqualToString:@"artwork"];
    BOOL menu=[self.captureMode hasPrefix:@"menu"];
    if(!artwork)[self enterLyrics];
    [self openByActualThirdButton];Require(YMCRegisterPlayerAppearanceRenderer(self),@"capture register failed");
    [self scrollAppearanceIntoView];
    YMCPlayerAppearance desired=artwork?YMCPlayerAppearanceArtwork:YMCPlayerAppearanceOLED;
    if(gSwAppearance.on!=(desired==YMCPlayerAppearanceOLED)){
        Require([gSwAppearance accessibilityActivate],@"capture setting action failed");SettleSheet();
    }
    [self checkMode:desired];if(!artwork)[self checkLyrics:0];
    if(!menu)[self closeMenu];
    else if([self.captureMode isEqualToString:@"menuTop"]){[gScroll setContentOffset:CGPointMake(0,-gScroll.adjustedContentInset.top) animated:NO];SettleSheet();}
    else [self scrollAppearanceIntoView];
    [UIView setAnimationsEnabled:YES];
    // A model-state PASS is not screenshot readiness. Wait for a foreground,
    // attached, nonzero presentation to remain stable across display frames.
    self.captureLink=[CADisplayLink displayLinkWithTarget:self selector:@selector(captureFrame:)];
    [self.captureLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)captureFrame:(CADisplayLink *)link {
    (void)link;BOOL menu=[self.captureMode hasPrefix:@"menu"];
    BOOL artwork=[self.captureMode isEqualToString:@"artwork"];
    UIView *target=menu?([self.captureMode isEqualToString:@"menuAppearance"]?(UIView *)gSwAppearance:gSheet):
        (artwork?FindView(self.player,@"ymc.content.artwork"):self.lyricsController.textView);
    UIWindow *window=menu?gWindow:self.window;
    BOOL modeCorrect=(self.player.appliedChromeStyle==(artwork?YMCPlayerChromeStyleArtwork:YMCPlayerChromeStyleOLED))&&
        (self.state.lyricsVisible!=artwork)&&gSheetOpen==menu&&gSheet.hidden!=menu&&!gSheetTransitionPending&&
        (artwork||self.player.isHostLyricsContentReady&&!self.player.hostLyricsContainer.hidden)&&
        (![self.captureMode isEqualToString:@"menuAppearance"]||VisibleSheetFocus(gSwAppearance));
    BOOL hierarchyVisible=target!=nil;
    for(UIView *v=target;v&&hierarchyVisible;v=v.superview)
        hierarchyVisible=!v.hidden&&v.alpha>.01;
    CALayer *presentation=target.layer.presentationLayer;
    CGRect rect=[target convertRect:target.bounds toView:window];
    BOOL ready=modeCorrect&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive&&
        window.windowScene.activationState==UISceneActivationStateForegroundActive&&!window.hidden&&
        target&&target.window==window&&hierarchyVisible&&presentation&&presentation.opacity>.95&&
        CGRectGetWidth(rect)>=44&&CGRectGetHeight(rect)>=44&&CGRectIntersectsRect(window.bounds,rect);
    if(!ready||!CGRectEqualToRect(rect,self.lastCaptureRect)){self.readyFrames=0;self.lastCaptureRect=rect;return;}
    if(++self.readyFrames<5)return;
    [self.captureLink invalidate];self.captureLink=nil;
    NSString *result=[NSString stringWithFormat:@"READY mode=%@ token=%@ pid=%d frames=%lu\n",self.captureMode,self.captureToken,getpid(),(unsigned long)self.readyFrames];
    WriteReceipt([NSString stringWithFormat:@"ready-%@.txt",self.captureToken],result);
}
- (void)sceneDidDisconnect:(UIScene *)scene {(void)scene;YMCUnregisterPlayerAppearanceRenderer(self);}
@end
@interface SyntheticMenuApp : UIResponder<UIApplicationDelegate>@end
@implementation SyntheticMenuApp
- (UIInterfaceOrientationMask)application:(UIApplication *)app supportedInterfaceOrientationsForWindow:(UIWindow *)window {
    (void)app;(void)window;return UIInterfaceOrientationMaskPortrait;
}
- (UISceneConfiguration *)application:(UIApplication *)app configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    (void)app;(void)options;
    UISceneConfiguration *config=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];
    config.delegateClass=SyntheticMenuScene.class;return config;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(SyntheticMenuApp.class));}}
