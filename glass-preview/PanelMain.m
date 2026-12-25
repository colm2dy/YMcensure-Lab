// Simulator-only fixture. Includes the actual settings implementation so private
// views can be exercised without adding a production API or installing hooks.
#import <TargetConditionals.h>
#if !TARGET_OS_SIMULATOR
#error Panel preview must never be built into a device IPA
#endif
#import "../ios-tweak/YMCUI.m"

// No live service, authentication, audio, history or database implementation is
// linked. Unexpected calls into an action/backend stub fail the test.
static void Forbidden(NSString *name) {
    NSLog(@"Unexpected backend operation: %@", name);
    abort();
}
#define FORBID() Forbidden([NSString stringWithUTF8String:__func__])
NSString *const YMCExtrasChanged = @"YMCPanelFixtureExtrasChanged";
void YMCLogExt(NSString *text) { NSLog(@"[panel fixture] %@",text); }
NSInteger YMCProvisionDaysLeft(void) { return 12; }
NSString *YMCAppVersion(void) { return @"DEMO"; }
BOOL YMCAppVersionVerified(void) { return NO; }
BOOL YMCBlockAnalytics(void) { return YES; }
NSInteger YMCBlockedCount(void) { return 0; }
NSInteger YMCImportedLyricsCount(void) { return 0; }
NSString *YMCNowPlayingShareText(void) { FORBID(); return nil; }
void YMCShowHistory(UIViewController *p) { FORBID(); }
void YMCSetBlockAnalytics(BOOL on) { FORBID(); }
void YMCExportLikes(BOOL json,UIViewController *p,void(^done)(NSString *)) { FORBID(); }
NSDictionary *YMCDiagnostics(void) { FORBID(); return nil; }
NSString *YMCAnyReplacementURL(void) { FORBID(); return nil; }
NSInteger YMCHeadStatus(NSString *url) { FORBID(); return 0; }
NSString *YMCCensorReportText(void) { FORBID(); return nil; }
NSString *YMCSeenIdForNowPlaying(void) { FORBID(); return nil; }
NSString *YMCReplacementURL(NSString *tid) { FORBID(); return nil; }
NSString *YMCLyricsSource(void) { FORBID(); return nil; }
BOOL YMCSetLyricsSource(NSString *s) { FORBID(); return NO; }
NSDictionary *YMCUserLyrics(NSString *tid) { FORBID(); return nil; }
NSDictionary *YMCSourceLyrics(NSString *tid) { FORBID(); return nil; }
BOOL YMCSetUserLyrics(NSString *tid,NSString *t) { FORBID(); return NO; }
NSInteger YMCImportLyricsDatabaseData(NSData *data) { FORBID(); return -1; }
NSString *YMCListURL(void) { FORBID(); return nil; }
void YMCSetListURL(NSString *s) { FORBID(); }
NSString *YMCExtraListURL(void) { FORBID(); return nil; }
void YMCSetExtraListURL(NSString *s) { FORBID(); }
BOOL YMCUserSubSet(NSString *tid,NSString *url) { FORBID(); return NO; }
void YMCUserSubsClear(void) { FORBID(); }
NSInteger YMCUserSubsCount(void) { FORBID(); return 0; }

static BOOL Arg(NSString *s) { return [NSProcessInfo.processInfo.arguments containsObject:s]; }
static void FlushLayout(void) {
    [gRoot.view setNeedsLayout]; [gRoot.view layoutIfNeeded];
    Redraw(); [gSheet layoutIfNeeded]; [gScroll layoutIfNeeded];
    [gStack layoutIfNeeded];
}
static CGFloat MaxShadowEdgeError;
static void CheckCapsule(void) {
    NSCAssert(gPill.superview == gPillHost && !gPillHost.clipsToBounds,@"Shadow must be outside the clipped material");
    NSCAssert(gPillHost.layer.shadowPath && gPill.clipsToBounds,@"Capsule shape missing");
    NSCAssert(CGRectEqualToRect(gPill.frame,gPillHost.bounds),@"Material escapes its capsule host");
    NSCAssert(fabs(gPill.layer.cornerRadius-MIN(gPill.bounds.size.width,gPill.bounds.size.height)/2)<.5,@"Material radius differs from capsule");
    // CoreGraphics' control-point bounding box can be larger than the drawn
    // path; compare the actual curve extent within half a physical pixel,
    // not exact CGFloat equality between independent geometry calculations.
    CGPathRef path=gPillHost.layer.shadowPath;
    CGRect actual=CGPathGetPathBoundingBox(path), host=gPillHost.bounds;
    CGFloat scale=MAX(1,gPillHost.traitCollection.displayScale);
    CGFloat epsilon=.5/scale;
    CGFloat delta=MAX(MAX(fabs(CGRectGetMinX(actual)-CGRectGetMinX(host)),fabs(CGRectGetMaxX(actual)-CGRectGetMaxX(host))),
                      MAX(fabs(CGRectGetMinY(actual)-CGRectGetMinY(host)),fabs(CGRectGetMaxY(actual)-CGRectGetMaxY(host))));
    MaxShadowEdgeError=MAX(MaxShadowEdgeError,delta);
    NSLog(@"Capsule shadow geometry: path=%@ host=%@ maxEdgeError=%.9f tolerance=%.9f",NSStringFromCGRect(actual),NSStringFromCGRect(host),delta,epsilon);
    NSCAssert(!CGRectIsEmpty(actual) && isfinite(delta) && delta<=epsilon,
        @"Shadow path mismatch: path=%@ host=%@ edgeError=%.9f tolerance=%.9f",NSStringFromCGRect(actual),NSStringFromCGRect(host),delta,epsilon);
    CGFloat inset=MIN(host.size.width,host.size.height)*.05;
    NSCAssert(CGPathContainsPoint(path,NULL,CGPointMake(CGRectGetMidX(host),CGRectGetMidY(host)),false) &&
              !CGPathContainsPoint(path,NULL,CGPointMake(CGRectGetMinX(host)+inset,CGRectGetMinY(host)+inset),false),
              @"Shadow path is not a rounded capsule");
    CGRect safe=UIEdgeInsetsInsetRect(gRoot.view.bounds,gRoot.view.safeAreaInsets);
    NSCAssert(CGRectContainsRect(CGRectInset(safe,-epsilon,-epsilon),gPillHost.frame),@"Capsule outside safe viewport: %@ vs %@",NSStringFromCGRect(gPillHost.frame),NSStringFromCGRect(safe));
}
static void CheckAction(UIControl *control, UIControlEvents event, SEL action) {
    NSArray<NSString *> *names=[control actionsForTarget:[YMCActions shared] forControlEvent:event];
    NSCAssert([names containsObject:NSStringFromSelector(action)],@"Missing production action: %@",NSStringFromSelector(action));
}
static void CheckGeometry(BOOL large, BOOL landscape) {
    CGRect root=gRoot.view.bounds, sheet=gSheet.frame;
    UIEdgeInsets safe=gRoot.view.safeAreaInsets;
    NSCAssert(landscape ? root.size.width>root.size.height : root.size.height>root.size.width,@"Actual geometry does not match scenario");
    NSCAssert(gSheetOpen && gSheet.accessibilityViewIsModal && gPillHost.accessibilityElementsHidden,@"Modal state incorrect");
    NSCAssert(CGRectContainsRect(CGRectInset(root,-1,-1),sheet) && CGRectGetMinY(sheet)>=safe.top-1,@"Sheet escaped safe viewport");
    NSCAssert(gSheet.clipsToBounds && gStatusCard.clipsToBounds,@"Glass content is not clipped");
    NSCAssert(CGRectGetMinX(gScroll.frame)>=safe.left-1 && CGRectGetMaxX(gScroll.frame)<=root.size.width-safe.right+1,@"Scroll viewport overlaps horizontal safe area");
    NSCAssert(gScroll.contentSize.height>gScroll.bounds.size.height,@"Scenario did not exercise scrollable content");
    NSCAssert(gSettingsButtons.count>0 && gSettingsPairs.count==3 && gSettingsSwitchRows.count>=4,@"Missing real settings elements");
    NSCAssert(large==UIContentSizeCategoryIsAccessibilityCategory(gRoot.traitCollection.preferredContentSizeCategory),@"Actual preferred-content-size trait mismatch");
    if (large) {
        NSCAssert(gSheetTitle.font.pointSize>M3Font(@"headlineSmall").pointSize,@"Actual sheet title did not scale");
        NSCAssert(gInfoRow.axis==UILayoutConstraintAxisVertical,@"Status chips did not reflow");
        for (UIStackView *r in gSettingsSwitchRows) NSCAssert(r.axis==UILayoutConstraintAxisVertical,@"Settings switch row did not reflow");
        for (UIStackView *r in gSettingsPairs) NSCAssert(r.axis==UILayoutConstraintAxisVertical,@"Action pair did not reflow");
    }
    NSMutableArray<M3Button *> *buttons=[gSettingsButtons mutableCopy];
    [buttons addObjectsFromArray:@[gSettingsAuthor,gSettingsChannel]];
    for (UIStackView *pair in gSettingsPairs) [buttons addObjectsFromArray:(NSArray<M3Button *> *)pair.arrangedSubviews];
    for(M3Button *b in buttons) {
        NSCAssert(b.window==gWindow && b.allTargets.count>0,@"Real action missing");
        NSCAssert(b.bounds.size.height>=43.5,@"Undersized tap target");
        NSCAssert(CGRectContainsRect(CGRectInset(b.bounds,-1,-1),b.titleLabel.frame),@"Button text escapes the control");
    }
    NSArray<NSString *> *actions=@[@"copyTrack",@"findLyrics",@"ownLyrics",@"lyricsSource",@"importLyricsDatabase",@"openHistory",@"shareLog"];
    NSCAssert(gSettingsButtons.count==actions.count,@"Action inventory changed");
    for(NSUInteger i=0;i<actions.count;i++)
        CheckAction(gSettingsButtons[i],UIControlEventTouchUpInside,NSSelectorFromString(actions[i]));
    NSArray<NSArray<NSString *> *> *pairActions=@[@[@"selfTest",@"refresh"],@[@"exportLikes",@"reportCensor"],@[@"listSource",@"userSubs"]];
    for(NSUInteger i=0;i<pairActions.count;i++) {
        NSArray *items=gSettingsPairs[i].arrangedSubviews;
        NSCAssert(items.count==pairActions[i].count,@"Paired action inventory changed");
        for(NSUInteger j=0;j<items.count;j++)
            CheckAction(items[j],UIControlEventTouchUpInside,NSSelectorFromString(pairActions[i][j]));
    }
    CheckAction(gSettingsAuthor,UIControlEventTouchUpInside,@selector(openChannel));
    CheckAction(gSettingsChannel,UIControlEventTouchUpInside,@selector(openChannel));
    CheckAction(gSwMain,UIControlEventValueChanged,@selector(mainChanged:));
    CheckAction(gSwRevive,UIControlEventValueChanged,@selector(reviveChanged:));
    CheckAction(gSwMarks,UIControlEventValueChanged,@selector(marksChanged:));
    CheckAction(gSwBlock,UIControlEventValueChanged,@selector(blockChanged:));
    if(@available(iOS 26.0,*))CheckAction(gSwGlass,UIControlEventValueChanged,@selector(nativeGlassChanged:));
    CGPoint bottom=CGPointMake(0,MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height+gScroll.adjustedContentInset.bottom));
    [gScroll setContentOffset:bottom animated:NO];
    CGRect channel=[gSettingsChannel convertRect:gSettingsChannel.bounds toView:gScroll];
    CGRect visible=gScroll.bounds;
    visible.size.height-=gScroll.adjustedContentInset.bottom;
    NSCAssert(CGRectContainsRect(CGRectInset(visible,-1,-1),channel),@"Last action is not reachable");
    [gScroll setContentOffset:CGPointZero animated:NO];
    CheckCapsule();
    // Change the actual size and position, then restore it. A genuinely
    // stale path must fail even though normal subpixel rounding is allowed.
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    CGRect expanded=gPillHost.frame;
    [defaults setInteger:-1 forKey:kDockKey];
    LayoutPill(); CheckCapsule();
    NSCAssert(gPillLabel.hidden && gPillHost.frame.size.width<expanded.size.width,
              @"Docked capsule did not collapse");
    [defaults setInteger:0 forKey:kDockKey];
    LayoutPill(); CheckCapsule();
    NSCAssert(!gPillLabel.hidden && fabs(gPillHost.frame.size.width-expanded.size.width)<.5,
              @"Capsule did not restore its original width");
}
static void CheckImport(void) {
    NSCAssert(gLyricsImportButton.enabled && gLyricsImportStatus.hidden,@"Initial import UI wrong");
    uint64_t token=YMCImportBegin(&gLyricsImport);
    FlushLayout();
    NSCAssert(!gLyricsImportButton.enabled && !gLyricsImportStatus.hidden,@"Picker pending UI wrong");
    NSCAssert(YMCImportPicked(&gLyricsImport,token),@"Reading transition failed");
    FlushLayout();
    NSCAssert(!gLyricsImportButton.enabled && [gLyricsImportStatus.messageLabel.text hasPrefix:@"Импортирую"],@"Reading feedback not rendered");
    NSCAssert(YMCImportFinish(&gLyricsImport,token,NO),@"Failure transition failed");
    gLyricsImportMessage=@"Импорт не удался. Тестовый JSON не соответствует формату базы. Старая база и ручные тексты не изменены.";
    FlushLayout();
    NSCAssert(gLyricsImportButton.enabled && !gLyricsImportStatus.hidden && !gLyricsImportStatus.spinner.isAnimating,@"Retry feedback not rendered");
    NSCAssert([gLyricsImportStatus.messageLabel.text isEqualToString:gLyricsImportMessage],@"Failure message lost");
}
@interface PanelFixtureScene : UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIWindowScene *scene;
@property(nonatomic) BOOL started;
@end
@implementation PanelFixtureScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if (![scene isKindOfClass:UIWindowScene.class]) return;
    self.scene=(UIWindowScene *)scene;
    self.window=[[UIWindow alloc]initWithWindowScene:self.scene];
    UIViewController *host=[UIViewController new];
    host.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    host.view.backgroundColor=[UIColor colorWithRed:.28 green:.07 blue:.09 alpha:1];
    UILabel *label=[UILabel new]; label.text=@"ЛОКАЛЬНЫЙ UI-ТЕСТ · DEMO"; label.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; label.textColor=UIColor.whiteColor; label.translatesAutoresizingMaskIntoConstraints=NO;
    [host.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[[label.centerXAnchor constraintEqualToAnchor:host.view.centerXAnchor],[label.topAnchor constraintEqualToAnchor:host.view.safeAreaLayoutGuide.topAnchor constant:8]]];
    self.window.rootViewController=host; [self.window makeKeyAndVisible];
}
- (void)sceneDidBecomeActive:(UIScene *)scene {
    if(self.started)return; self.started=YES;
    if (@available(iOS 16.0,*)) {
        UIInterfaceOrientationMask mask=Arg(@"--landscape")?UIInterfaceOrientationMaskLandscapeRight:UIInterfaceOrientationMaskPortrait;
        [self.window.rootViewController setNeedsUpdateOfSupportedInterfaceOrientations];
        [self.scene requestGeometryUpdateWithPreferences:[[UIWindowSceneGeometryPreferencesIOS alloc]initWithInterfaceOrientations:mask] errorHandler:^(NSError *e){ NSLog(@"Orientation request: %@",e); }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,750*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self openAtAttempt:0];});
}
- (void)openAtAttempt:(NSInteger)attempt {
    CGSize size=self.window.bounds.size;
    BOOL ready=Arg(@"--landscape")?size.width>size.height:size.height>size.width;
    if(!ready&&attempt<15){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self openAtAttempt:attempt+1];});return;}
    NSCAssert(ready,@"Could not change actual simulator orientation");
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    [ud removeObjectForKey:kPosKey];[ud setInteger:0 forKey:kDockKey];[ud setBool:YES forKey:kEnabledKey];
    // Real UI, no YMCUIStart, player/native hook installation or refresh handler.
    gSafeMode=YES; BuildUI(self.scene);
    // The fixture exercises only explicit programmatic interactions below.
    gRoot.view.userInteractionEnabled=NO;
    gRoot.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    if (@available(iOS 17.0,*))
        gRoot.traitOverrides.preferredContentSizeCategory=Arg(@"--large")?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge;
    [UIView setAnimationsEnabled:NO];
    FlushLayout();
    NSCAssert([gPillHost accessibilityActivate],@"Capsule accessibility action missing");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self checkPanel];});
}
- (void)checkPanel {
    FlushLayout(); CheckGeometry(Arg(@"--large"),Arg(@"--landscape"));
    CheckImport();
    NSCAssert([gRoot accessibilityPerformEscape],@"Escape did not close actual sheet");
    NSCAssert(!gSheetOpen,@"Sheet failed to close");
    NSCAssert([gPillHost accessibilityActivate],@"Capsule failed to reopen sheet");
    FlushLayout();
    NSCAssert(!gLyricsImportStatus.hidden && [gLyricsImportStatus.messageLabel.text isEqualToString:gLyricsImportMessage],@"Import feedback lost on reopening");
    if(Arg(@"--import")){
        CGRect status=[gLyricsImportStatus convertRect:gLyricsImportStatus.bounds toView:gStack];
        CGRect inScroll=[gStack convertRect:status toView:gScroll];
        CGFloat end=MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height+gScroll.adjustedContentInset.bottom);
        [gScroll setContentOffset:CGPointMake(0,MIN(end,MAX(0,CGRectGetMinY(inScroll)-20))) animated:NO];
        NSCAssert(CGRectIntersectsRect(gScroll.bounds,[gLyricsImportStatus convertRect:gLyricsImportStatus.bounds toView:gScroll]),@"Import feedback is not reachable");
    }else if(Arg(@"--capsule")) {
        NSCAssert([gRoot accessibilityPerformEscape],@"Capsule scenario failed to close sheet");
    } else [gScroll setContentOffset:CGPointZero animated:NO];
    NSString *marker=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/panel-test-passed"];
    NSString *result=[NSString stringWithFormat:@"PASS actual settings sheet, capsule bounds/shadow, modal/escape, scroll reachability, import state/retention (synthetic); viewport=%@ category=%@ shadowEdgeError=%.9fpt",NSStringFromCGRect(gRoot.view.bounds),gRoot.traitCollection.preferredContentSizeCategory,MaxShadowEdgeError];
    NSError *error=nil;
    NSCAssert([[NSFileManager defaultManager] createDirectoryAtPath:marker.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error],@"marker directory: %@",error);
    NSCAssert([result writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:&error],@"marker write: %@",error);
}
@end
@interface PanelFixtureApp : UIResponder<UIApplicationDelegate>@end
@implementation PanelFixtureApp
- (UIInterfaceOrientationMask)application:(UIApplication *)application supportedInterfaceOrientationsForWindow:(UIWindow *)window {
    return Arg(@"--landscape")?UIInterfaceOrientationMaskLandscapeRight:UIInterfaceOrientationMaskPortrait;
}
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];
    config.delegateClass=PanelFixtureScene.class;return config;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(PanelFixtureApp.class));}}
