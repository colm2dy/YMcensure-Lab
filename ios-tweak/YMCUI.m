#import <UIKit/UIKit.h>
#import <UIKit/UIGestureRecognizerSubclass.h>
#import "YMCSheetFlick.h"
#include <float.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <objc/runtime.h>
#import "YMCUI.h"
#import "YMCHistory.h"
#import "YMCRevive.h"
#import "YMCTheme.h"
#import "YMCNativeGlass.h"
#import "YMCNativeCover.h"
#import "YMCExtras.h"
#import "YMCNowPlayingLyrics.h"
#import "YMCPlayerSubtitle.h"
#import "YMCCapsuleGeometry.h"
#import "YMCMenuPreset.h"
#import "YMCAuraPanel.h"
#import "YMCSanitizedLog.h"
#import "YMCLyricsFormat.h"
#import "YMCLRCLIBProvider.h"

static NSString *const kEnabledKey = @"ymc_enabled";
static NSString *const kReviveKey = @"ymc_revive";
static NSString *const kMarksKey = @"ymc_marks";
static NSString *const kPosKey = @"ymc_pill_pos";
static NSString *const kPanelDensityKey=@"ymc_panel_glass_density"; // previous three-step preference
static NSString *const kPanelTransparencyKey=@"ymc_panel_glass_transparency"; // exact normalized slider value
static NSString *const kDockKey = @"ymc_pill_dock";   // 0 — свободно, -1 — у левого края, 1 — у правого
static BOOL gPillExpanded, gPillDragging;
static NSTimer *gCollapseTimer;

#pragma mark - состояние

static BOOL gSafeMode;
static NSInteger gListCount;          // число записей в последнем успешном результате
static NSString *gListError;
static NSDate *gListDate;
static NSInteger gSubstituted;
static NSString *gLastTid;
static NSDate *gLastSubDate;
static NSString *gCurrentTid;         // трек, который сейчас играет из подмены (по плееру)
static void (^gRefresh)(void);
static BOOL gPlayerHooked;
static NSString *gInfoSig;
static BOOL UpdateExtrasUI(void);
static BOOL ReconcileOrphanedChoosingImport(void);
static BOOL IsConnectedOverlayScene(UIWindowScene *scene);

BOOL YMCEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kEnabledKey];
    return v ? [v boolValue] : YES;
}

BOOL YMCReviveEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kReviveKey];
    return v ? [v boolValue] : YES;
}

BOOL YMCMarksEnabled(void) {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kMarksKey];
    return v ? [v boolValue] : YES;
}

static void Redraw(void);

// Main-thread presentation state. A failure does not erase the last
// successful count/date; a successful result with zero entries is still
// a result. This does not inspect requests or verify playback.
static void ApplyListResult(NSInteger count, NSString *error) {
    if(count>=0){gListCount=count;gListError=nil;gListDate=[NSDate date];}
    else gListError=error?:@"ошибка";
    Redraw();
}

void YMCNoteList(NSInteger count, NSString *error) {
    dispatch_async(dispatch_get_main_queue(),^{ApplyListResult(count,error);});
}

void YMCNoteSubstitution(NSString *tid) {
    dispatch_async(dispatch_get_main_queue(), ^{
        gSubstituted++;
        gLastTid = tid;
        gLastSubDate = [NSDate date];
        Redraw();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 13 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ Redraw(); });
    });
}

void YMCSetRefreshHandler(void (^handler)(void)) { gRefresh = [handler copy]; }

static BOOL RecentSubstitution(void) { return gLastSubDate && -[gLastSubDate timeIntervalSinceNow] < 12; }

#pragma mark - окно и вью (Material 3)

@interface YMCWindow : UIWindow
@end
@implementation YMCWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    if (v == self || v == self.rootViewController.view) return nil; // пустое место — пропускаем к приложению
    return v;
}
@end

@interface YMCRoot : UIViewController
@property (nonatomic, copy) void (^onLayout)(void);
@property (nonatomic, copy) BOOL (^onEscape)(void);
@end
@implementation YMCRoot
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; if (self.onLayout) self.onLayout(); }
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if(previous.accessibilityContrast!=self.traitCollection.accessibilityContrast)[self.view setNeedsLayout];
}
- (BOOL)accessibilityPerformEscape { return self.onEscape ? self.onEscape() : NO; }
@end

@interface YMCPillHost : UIView
@property(nonatomic,copy) void (^onActivate)(void);
@end
@implementation YMCPillHost
- (BOOL)accessibilityActivate { if (!self.onActivate) return NO; self.onActivate(); return YES; }
@end

// UIKit owns the visual slider, thumb, gestures and touch tracking. This
// subclass only makes the Russian adjustable accessibility contract explicit
// (including a target/action event for VoiceOver increments).
@interface YMCPanelTransparencySlider : UISlider
@property(nonatomic) BOOL systemMaterialOverride;
@end
@implementation YMCPanelTransparencySlider
- (NSString *)accessibilityLabel { return @"Прозрачность панели"; }
- (NSString *)accessibilityValue {
    NSString *percent=[NSString stringWithFormat:@"%ld%%",(long)lround(M3ClampPanelTransparency(self.value)*100)];
    return self.systemMaterialOverride?[percent stringByAppendingString:@", сохранённое значение. Сейчас прозрачность задают системные настройки."]:percent;
}
- (UIAccessibilityTraits)accessibilityTraits {
    return [super accessibilityTraits]|UIAccessibilityTraitAdjustable;
}
- (void)adjustAccessibilityBy:(float)step {
    if(!self.enabled)return;
    float span=self.maximumValue-self.minimumValue;
    float next=MIN(self.maximumValue,MAX(self.minimumValue,self.value+step*span));
    // Repeated Float32 AX steps can land one rounding error short of an
    // endpoint. Snap only at the approached bound, never on a finger drag.
    if(step<0 && next-self.minimumValue<=FLT_EPSILON*span)next=self.minimumValue;
    else if(step>0 && self.maximumValue-next<=FLT_EPSILON*span)next=self.maximumValue;
    if(next==self.value)return;
    [self setValue:next animated:NO];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)accessibilityIncrement { [self adjustAccessibilityBy:.05f]; }
- (void)accessibilityDecrement { [self adjustAccessibilityBy:-.05f]; }
@end

static YMCWindow *gWindow;
static YMCRoot *gRoot;
static YMCPillHost *gPillHost;  // отдельный слой тени; стекло внутри всегда обрезано
static UIVisualEffectView *gPill;
static UIView *gDot;
static UILabel *gPillBrand;
static UIImageView *gPillStateSymbol;
static NSString *gPillStateSymbolName;
static UILabel *gPillLabel;
static M3Chip *gBadge;
static UIView *gScrim;
static UIVisualEffectView *gSheet, *gStatusCard;
// Existing close action lives above (never over) the scrolling content.
static UIView *gSheetChrome;
static UISegmentedControl *gMenuTabs;
static NSArray<NSArray<UIView *> *> *gMenuSections;
static UIButton *gSheetCloseButton;
static NSLayoutConstraint *gSheetStackTop;
static UIScrollView *gScroll;
static UIStackView *gStack;
static UILabel *gStatusTitle, *gStatusSub, *gSheetTitle;
static UILabel *gRefreshNotice;
static UILabel *gAnalyticsCountLabel, *gAnalyticsScopeLabel, *gPanelTransparencyHint, *gPanelTransparencyTitle, *gPanelTransparencyValue;
static UIStackView *gPanelTransparencyHeader;
static YMCPanelTransparencySlider *gPanelTransparencySlider;
static M3Switch *gSwMain, *gSwRevive, *gSwMarks, *gSwBlock, *gSwGlass, *gSwNowLyrics;
static UIStackView *gInfoRow;
static UIView *gInfoFill;
static NSArray<M3Button *> *gSettingsButtons;
static NSArray<M3Button *> *gAuraButtons;
static YMCAuraCoverView *gAuraEmblem;
static id gAuraObserver;
static BOOL gAuraPresented;
static NSArray<UIStackView *> *gSettingsPairs, *gSettingsSwitchRows;
static M3Button *gSettingsAuthor, *gSettingsChannel;
static M3Button *gLyricsImportButton;
static M3ImportStatusView *gLyricsImportStatus;
static YMCImportPresentation gLyricsImport;
static NSString *gLyricsImportMessage;
static BOOL gSheetOpen;
static uint64_t gSheetTransitionGeneration;
static __weak UIView *gDialogReturnFocus;
static __weak UIWindow *gDialogReturnWindow;
static uint64_t gDialogReturnGeneration;
static BOOL gSheetTransitionPending;
static UIView *gDlg; // shared accessibility/presentation ownership
static uint64_t gDialogPresentationSerial;
// Synchronous provenance of the current dialogButton handler invocation.
// Restored immediately; dismissals and delayed/retained callbacks are not actions.
static BOOL gDialogActionDispatching;
static uint64_t gDialogActionSerial;
// A later explicit presentation intent can supersede deferred search or
// verification UI even without a custom dialog (which has its own serial).
// Main only; this token does not govern either underlying operation.
static uint64_t gDeferredResultPresentationIntent;
static void SupersedeDeferredResultPresentation(void) {
    if(NSThread.isMainThread)++gDeferredResultPresentationIntent;
}
#ifdef YMC_GLASS_TESTING
// Capture only the already-authorized UI delivery in the isolated fixture.
// The real lookup stubs still forbid any backend use there.
static void (^gLyricsSearchTestDefer)(NSString *,void (^)(NSDictionary *));
static void (^gSelfTestTestDefer)(void (^)(NSString *,BOOL));
#endif
static BOOL gLogShareBusy; // one main-thread-owned diagnostic read
static BOOL gExtrasDirty, gExtrasRefreshScheduled;
static id gExtrasObserver;
#ifdef YMC_GLASS_TESTING
static NSUInteger gExtrasTestScheduled,gExtrasTestFlushed,gExtrasTestLayouts;
#endif

static BOOL OpenSheetTargetCurrent(YMCWindow *window,YMCRoot *root,uint64_t generation,uint64_t serial) {
    return window&&root&&window==gWindow&&root==gRoot&&
        generation==gSheetTransitionGeneration&&serial==gDialogPresentationSerial&&
        gSheetOpen&&!gSheetTransitionPending&&gSheet&&!gSheet.hidden&&gSheet.window==window&&
        IsConnectedOverlayScene(window.windowScene)&&window.windowScene.activationState==UISceneActivationStateForegroundActive&&
        !gDlg&&!root.presentedViewController;
}

@interface YMCActions : NSObject <UIDocumentPickerDelegate>
@property(nonatomic,weak) UIWindow *lyricsPickerPreviousWindow;
@property(nonatomic,weak) UIWindow *lyricsPickerOwnerWindow;
@property(nonatomic,weak) UIDocumentPickerViewController *lyricsPickerController;
@property(nonatomic) uint64_t lyricsPickerToken;
@property(nonatomic) uint64_t lyricsPickerCancelPendingToken;
- (void)restoreLyricsPickerWindow;
- (void)customLyricsSource;
- (void)customListSource;
+ (instancetype)shared;
- (void)dialogButton:(UIButton *)b;
- (void)pillTap;
- (void)closePanel;
@end

// One passive, simultaneous observer on this sheet (including its handle), never
// on the window or host. Capture before UIScrollView changes contentOffset: a
// single drag that merely reaches the top is deliberately not a close gesture.
@interface YMCSheetFlick : UIPanGestureRecognizer <UIGestureRecognizerDelegate>
@property(nonatomic) BOOL captured, armed;
@property(nonatomic) double peakY;
@property(nonatomic) uint64_t generation, dialogSerial;
- (void)clearCapture;
- (BOOL)captureFromView:(UIView *)view;
- (void)observeState:(UIGestureRecognizerState)state translation:(CGPoint)travel velocity:(CGPoint)speed;
@end

@implementation YMCSheetFlick
- (instancetype)init {
    if((self=[super initWithTarget:nil action:NULL])){
        [self addTarget:self action:@selector(observePan:)];
        self.delegate=self;
        self.minimumNumberOfTouches=1; self.maximumNumberOfTouches=1;
        self.allowedTouchTypes=@[@(UITouchTypeDirect)];
        self.cancelsTouchesInView=NO; self.delaysTouchesBegan=NO; self.delaysTouchesEnded=NO;
    }
    return self;
}
- (void)clearCapture { _captured=NO; _armed=NO; _peakY=0; }
- (void)reset { [super reset]; [self clearCapture]; }
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other {
    return other==gScroll.panGestureRecognizer ? NO : [super canBePreventedByGestureRecognizer:other];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return gesture==self && other==gScroll.panGestureRecognizer;
}
- (BOOL)currentWithGeneration:(uint64_t)generation serial:(uint64_t)serial {
    if(!self.view || self.view!=gSheet.contentView || gScroll.window!=gWindow ||
       gWindow.rootViewController!=gRoot || gRoot.view.window!=gWindow ||
       !OpenSheetTargetCurrent(gWindow,gRoot,generation,serial) ||
       UIAccessibilityIsVoiceOverRunning() || gPanelTransparencySlider.tracking) return NO;
    if(@available(iOS 15.0,*)){
        CGRect kb=gRoot.view.keyboardLayoutGuide.layoutFrame, safe=gRoot.view.safeAreaLayoutGuide.layoutFrame;
        if(!CGRectIsEmpty(kb) && CGRectGetMinY(kb)<CGRectGetMaxY(safe)-1) return NO;
    }
    return YES;
}
- (BOOL)captureFromView:(UIView *)view {
    // A second finger can never re-arm the first one's sequence.
    if(_captured){_armed=NO; return NO;}
    _captured=YES; _armed=NO; _peakY=0; // latch even a button, a bounce or a mid-list start
    if(![self currentWithGeneration:gSheetTransitionGeneration serial:gDialogPresentationSerial] ||
       gScroll.isDecelerating || gScroll.isDragging ||
       !YMCSheetFlickAtRest(gScroll.contentOffset.y,gScroll.adjustedContentInset.top)) return NO;
    if(!view || !([view isDescendantOfView:gScroll] || [view isDescendantOfView:gSheetChrome])) return NO;
    for(UIView *v=view;v && v!=self.view;v=v.superview){
        if([v isKindOfClass:UIControl.class] || ([v isKindOfClass:UIScrollView.class] && v!=gScroll)) return NO;
    }
    _generation=gSheetTransitionGeneration; _dialogSerial=gDialogPresentationSerial;
    _armed=YES;
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if(gesture!=self || touch.type!=UITouchTypeDirect) return NO;
    // Observe all direct fingers in this sheet, including a rejected origin.
    // Otherwise an excluded first finger (e.g. on Close) would be invisible
    // when a second finger arrives. shouldBegin still refuses disarmed pans.
    [self captureFromView:touch.view];
    return YES;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    return gesture==self && _armed && [self currentWithGeneration:_generation serial:_dialogSerial];
}
- (void)observePan:(UIPanGestureRecognizer *)pan {
    if(pan!=self)return;
    [self observeState:pan.state translation:[pan translationInView:gWindow] velocity:[pan velocityInView:gWindow]];
}
- (void)observeState:(UIGestureRecognizerState)state translation:(CGPoint)travel velocity:(CGPoint)speed {
    if(!_armed) return;
    if(state==UIGestureRecognizerStateCancelled || state==UIGestureRecognizerStateFailed ||
       ![self currentWithGeneration:_generation serial:_dialogSerial] ||
       !YMCSheetFlickAdvance(travel.x,travel.y,&_peakY)){_armed=NO; return;}
    if(state!=UIGestureRecognizerStateEnded) return;
    _armed=NO; // consume before closePanel, including synchronous Reduce Motion.
    double edge=gScroll.contentOffset.y+gScroll.adjustedContentInset.top;
    if(isfinite(edge) && edge<=1.0 && YMCSheetFlickRelease(travel.x,travel.y,speed.x,speed.y))
        [[YMCActions shared] closePanel];
}
@end


typedef NS_ENUM(NSInteger,YMCSheetStatus){
    YMCSheetStatusSafe,
    YMCSheetStatusDisabled,
    YMCSheetStatusWaiting,
    YMCSheetStatusError,
    YMCSheetStatusErrorRetained,
    YMCSheetStatusEmpty,
    YMCSheetStatusReady
};

static YMCSheetStatus StatusKind(NSString **word) {
    if(gSafeMode){*word=@"безопасный режим";return YMCSheetStatusSafe;}
    if(!YMCEnabled()){*word=@"подмена выключена";return YMCSheetStatusDisabled;}
    if(gListError){
        if(gListCount>0&&gListDate){*word=@"ошибка обновления";return YMCSheetStatusErrorRetained;}
        *word=@"ошибка списка";return YMCSheetStatusError;
    }
    if(!gListDate){*word=@"ожидание списка";return YMCSheetStatusWaiting;}
    if(gListCount==0){*word=@"список пуст";return YMCSheetStatusEmpty;}
    *word=@"список получен";return YMCSheetStatusReady;
}

// Presentation only: these two flags are existing diagnostics, not a crash
// measurement or a guarantee that the application is stable.
static NSString *CompatibilityStatusLine(BOOL group,BOOL url) {
    return group&&url?@"✓ Флаги совместимости: оба включены. Стабильность не проверялась."
                     :@"✗ Флаги совместимости: не все включены. Стабильность не проверялась.";
}

// Describe only a local list-result snapshot. An error after a successful
// result must not inherit its success label, and no raw error text is needed.
static NSString *ListDiagnosticStatusLine(NSInteger count,BOOL hadResult,BOOL hadError) {
    if(hadError){
        if(hadResult)return [NSString stringWithFormat:@"✗ Ошибка %@ списка; предыдущий результат: %ld записей. Доступность не подтверждена.",count>0?@"обновления":@"получения",(long)count];
        return @"✗ Ошибка получения списка. Успешного результата за этот запуск ещё не было.";
    }
    if(!hadResult)return @"✗ Результат получения списка за этот запуск ещё не поступил.";
    if(count==0)return @"✗ Получен пустой список: 0 записей. Можно повторить обновление.";
    return [NSString stringWithFormat:@"✓ Список замен получен: %ld записей. Это не подтверждает воспроизведение.",(long)count];
}

static NSString *SubstitutionDiagnosticLine(NSInteger count) {
    return [NSString stringWithFormat:@"Отмечено подмен за этот запуск: %ld. Счётчик не подтверждает воспроизведение.",(long)count];
}

static UIColor *KindDot(YMCSheetStatus kind) {
    switch(kind){
        case YMCSheetStatusReady:return M3(@"good");
        case YMCSheetStatusSafe:case YMCSheetStatusError:case YMCSheetStatusErrorRetained:return M3(@"error");
        case YMCSheetStatusWaiting:case YMCSheetStatusEmpty:return M3(@"warn");
        case YMCSheetStatusDisabled:return M3(@"outline");
    }
    return M3(@"outline");
}

// Compact status remains meaningful without color or animation. The existing
// status words and expanded presentation are unchanged.
static NSString *CompactPillSymbol(YMCSheetStatus kind) {
    switch(kind){
        case YMCSheetStatusReady:return @"checkmark";
        case YMCSheetStatusWaiting:return @"clock";
        case YMCSheetStatusEmpty:return @"minus";
        case YMCSheetStatusError:case YMCSheetStatusErrorRetained:return @"exclamationmark.triangle";
        case YMCSheetStatusSafe:return @"shield";
        case YMCSheetStatusDisabled:return @"power";
    }
    return @"exclamationmark.triangle";
}

static void UpdateCompactPillSymbol(YMCSheetStatus kind) {
    NSString *name=CompactPillSymbol(kind);
    if([gPillStateSymbolName isEqualToString:name])return;
    UIImageSymbolConfiguration *config=[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold];
    UIImage *image=[UIImage systemImageNamed:name withConfiguration:config];
    gPillStateSymbol.image=[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    gPillStateSymbolName=image?name:nil;
}

static void LayoutPillIndicator(YMCCapsuleSize size,BOOL collapsed) {
    CGFloat cx=size.width/2,cy=size.height/2;
    gPillStateSymbol.hidden=!collapsed;
    if(!collapsed){
        gPillBrand.hidden=YES;
        gDot.frame=CGRectMake(18,cy-5,10,10);
        gDot.layer.cornerRadius=5;
        return;
    }
    // Never enlarge the floating target or cover a host action. Fit the
    // wordmark within the original curved bounds, otherwise use one larger
    // status glyph. The host still exposes the full menu name/status to AX.
    CGFloat radius=MIN(size.width,size.height)/2;
    UIFont *font=[[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2]
        scaledFontForFont:[UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]
        compatibleWithTraitCollection:gPill.traitCollection];
    if(![gPillBrand.font isEqual:font])gPillBrand.font=font;
    CGSize brand=[gPillBrand sizeThatFits:CGSizeMake(CGFLOAT_MAX,CGFLOAT_MAX)];
    brand.width=ceil(brand.width);brand.height=ceil(brand.height);
    CGFloat badge=16,gap=2,total=brand.height+gap+badge;
    BOOL fits=brand.width>0&&brand.height>0&&radius>1&&
        hypot(MAX(brand.width,badge)/2,total/2)<=radius-1;
    gPillBrand.hidden=!fits;
    if(fits){
        CGFloat top=cy-total/2;
        gPillBrand.frame=CGRectMake(cx-brand.width/2,top,brand.width,brand.height);
        gDot.frame=CGRectMake(cx-badge/2,top+brand.height+gap,badge,badge);
    }else{
        badge=MIN(22,MAX(0,2*radius-4));
        gDot.frame=CGRectMake(cx-badge/2,cy-badge/2,badge,badge);
    }
    gDot.layer.cornerRadius=badge/2;
    gPillStateSymbol.frame=CGRectInset(gDot.bounds,badge*.15,badge*.15);
}

static void SetSheetOpen(BOOL open);

static void SetPillFrame(CGRect frame) {
    gPillHost.frame = frame;
    gPill.frame = gPillHost.bounds;
    [gPill setNeedsLayout];
    [gPill layoutIfNeeded];
    CGFloat radius = MIN(frame.size.width, frame.size.height) / 2;
    gPillHost.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:gPillHost.bounds cornerRadius:radius].CGPath;
}

static void UpdatePillPulse(YMCSheetStatus k,BOOL compact) {
    BOOL pulseAllowed = !compact && k==YMCSheetStatusReady && !UIAccessibilityIsReduceMotionEnabled() && !UIAccessibilityIsVoiceOverRunning();
    if (pulseAllowed && ![gDot.layer animationForKey:@"pulse"]) {
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        pulse.fromValue = @1; pulse.toValue = @1.55;
        pulse.duration = 1.1; pulse.autoreverses = YES; pulse.repeatCount = HUGE_VALF;
        pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [gDot.layer addAnimation:pulse forKey:@"pulse"];
    } else if (!pulseAllowed) [gDot.layer removeAnimationForKey:@"pulse"];
}

static void LayoutPill(void) {
    if (!gPill || !gRoot) return;
    if(!gPillDragging)gPillHost.hidden=gSheetOpen||gSheetTransitionPending||YMCNativeGlassPlayerMenuButton(gWindow.windowScene)!=nil;
    NSString *word; YMCSheetStatus k=StatusKind(&word);
    gDot.backgroundColor = KindDot(k);
    UpdateCompactPillSymbol(k);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSInteger dock = [ud integerForKey:kDockKey];
    BOOL collapsed = dock != 0 && !gPillExpanded;
    // Keep the frame and the presentation that the user actually grabbed.
    if(gPillDragging){UpdatePillPulse(k,gPillLabel.hidden);return;}
    NSString *full=[NSString stringWithFormat:@"YMcensure · %@",word];
    BOOL badge = !gSafeMode && YMCEnabled() && (gCurrentTid!=nil || RecentSubstitution());
    gPillHost.accessibilityValue = badge ? [word stringByAppendingString:@", оригинал"] : word;
    gPillHost.accessibilityHint = collapsed ? @"Развернуть индикатор" : @"Открыть настройки мода";
    CGRect b = gRoot.view.bounds;
    UIEdgeInsets si = gRoot.view.safeAreaInsets;
    YMCCapsuleArea area = YMCCapsuleAvailableArea(b.size.width, b.size.height, si.left, si.right, si.top, si.bottom);
    CGSize bs = badge ? [gBadge sizeThatFits:CGSizeZero] : CGSizeZero;
    UIFont *base=M3Font(@"labelLarge"), *scaled=M3SettingsFont(@"labelLarge",gPill.traitCollection);
    BOOL larger=scaled.pointSize>base.pointSize+.01, compact=collapsed, wrap=NO;
    UIFont *font=larger?scaled:base;
    if(![gPillLabel.font isEqual:font])gPillLabel.font=font;
    NSString *shown=full;
    CGFloat labelX=36,labelH=24;
    YMCCapsuleSize size={0};
    if(larger&&!collapsed){
        // Measure offscreen. Repeated redraws must not toggle the live label
        // through unsuccessful candidates, which would dirty its layout again.
        UILabel *measure=[UILabel new];measure.font=font;
        for(NSString *candidate in @[full,word]){
            measure.text=candidate;
            CGSize need=[measure sizeThatFits:CGSizeMake(CGFLOAT_MAX,CGFLOAT_MAX)];
            size=YMCCapsuleReadingSize(area,need.width,need.height,bs.width,badge);
            if(size.width>0){shown=candidate;labelH=ceil(need.height);break;}
        }
        if(!size.width){
            CGFloat maxTextH=ceil(2*font.lineHeight)+1;
            CGFloat width=floor(YMCCapsuleReadingWidth(area,MAX(44,maxTextH+8)));
            if(width>0){
                measure.text=word;measure.numberOfLines=0;measure.lineBreakMode=NSLineBreakByWordWrapping;
                CGSize need=[measure sizeThatFits:CGSizeMake(width,CGFLOAT_MAX)];
                if(ceil(need.width)<=width&&ceil(need.height)<=maxTextH){
                    // Retain the width used to measure wrapping; shrinking to
                    // the measured ink width could lay out a different line.
                    size=YMCCapsuleReadingSize(area,width,need.height,bs.width,badge);
                    if(size.width>0){shown=word;labelH=ceil(need.height);wrap=YES;}
                }
            }
        }
        if(size.width>0)labelX=YMCCapsuleReadingLeading(size.height);
        else compact=YES;
    }
    if(![gPillLabel.text isEqualToString:shown])gPillLabel.text=shown;
    if(gPillLabel.numberOfLines!=(wrap?0:1))gPillLabel.numberOfLines=wrap?0:1;
    NSLineBreakMode mode=wrap?NSLineBreakByWordWrapping:NSLineBreakByTruncatingTail;
    if(gPillLabel.lineBreakMode!=mode)gPillLabel.lineBreakMode=mode;
    if(compact||!larger){
        CGSize ls=compact?CGSizeZero:[gPillLabel sizeThatFits:CGSizeMake(300,24)];
        size=YMCCapsuleMeasure(area,ceil(ls.width),ceil(bs.width),badge,compact);
    }
    CGFloat cy=size.height/2;
    UpdatePillPulse(k,compact);
    LayoutPillIndicator(size,compact);
    gPillLabel.frame=CGRectMake(labelX,cy-labelH/2,size.labelWidth,labelH);
    gBadge.frame=CGRectMake(labelX+10+size.labelWidth,cy-12,bs.width,24);
    gPillLabel.hidden=compact;
    gBadge.hidden=compact||!size.showBadge;
    CGPoint pos = CGPointMake(12, si.top + 6);
    NSArray *saved = [ud arrayForKey:kPosKey];
    if (saved.count == 2 && [saved[0] respondsToSelector:@selector(doubleValue)] && [saved[1] respondsToSelector:@selector(doubleValue)]) {
        pos = CGPointMake([saved[0] doubleValue] * b.size.width, [saved[1] doubleValue] * b.size.height);
    }
    YMCCapsulePoint p = YMCCapsulePlace(area, size.width, size.height, pos.x, pos.y, (int)dock);
    SetPillFrame(CGRectMake(p.x, p.y, size.width, size.height));
}

static void SetPillExpanded(BOOL e);
static void CancelPillCollapse(void) {
    [gCollapseTimer invalidate];
    gCollapseTimer=nil;
}

static BOOL CanPillCollapse(BOOL voiceOver) {
    return gWindow&&IsConnectedOverlayScene(gWindow.windowScene)&&gSheet&&gSheet.hidden&&
           !gSheetOpen&&!gSheetTransitionPending&&gPillExpanded&&!gPillDragging&&
           !voiceOver&&[[NSUserDefaults standardUserDefaults] integerForKey:kDockKey]!=0;
}

static void SchedulePillCollapseForVoiceOver(BOOL voiceOver) {
    CancelPillCollapse();
    // Start the full delay only when the capsule is actually eligible.
    // While the panel is open or closing, its transition owns resumption.
    if(!CanPillCollapse(voiceOver))return;
    gCollapseTimer=[NSTimer scheduledTimerWithTimeInterval:4 repeats:NO block:^(NSTimer *timer) {
        // An invalidated timer or retired window must never collapse the
        // new owner's capsule. Check identity before touching global state.
        if(gCollapseTimer!=timer)return;
        CancelPillCollapse();
        if(CanPillCollapse(UIAccessibilityIsVoiceOverRunning()))SetPillExpanded(NO);
    }];
}

static void SchedulePillCollapse(void) {
    SchedulePillCollapseForVoiceOver(UIAccessibilityIsVoiceOverRunning());
}

static void SetPillExpanded(BOOL e) {
    gPillExpanded = e;
    if (UIAccessibilityIsReduceMotionEnabled()) LayoutPill();
    else [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
                        options:UIViewAnimationOptionBeginFromCurrentState animations:^{ LayoutPill(); } completion:nil];
    if(e)SchedulePillCollapse();
    else CancelPillCollapse();
}

static CGFloat PanelTransparencyChoice(void) {
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    id value=[ud objectForKey:kPanelTransparencyKey];
    if(value){
        CGFloat raw=[value isKindOfClass:NSNumber.class]?[value doubleValue]:NAN;
        CGFloat sanitized=M3ClampPanelTransparency(raw);
        if(!isfinite(raw)||raw!=sanitized)[ud setDouble:sanitized forKey:kPanelTransparencyKey];
        return sanitized;
    }
    // One-time migration of the old enum. Keep its key for downgrade
    // compatibility, but never consult it once the new setting is present.
    id old=[ud objectForKey:kPanelDensityKey];
    CGFloat previous=[old isKindOfClass:NSNumber.class]?[old doubleValue]:NAN;
    CGFloat migrated=(previous==0||previous==1||previous==2)?previous/2:.5;
    [ud setDouble:migrated forKey:kPanelTransparencyKey];
    return migrated;
}

#ifdef YMC_GLASS_TESTING
// Isolated fixture policy seam; never changes the phone's settings.
static NSInteger gPanelTestReduceTransparencyPolicy=-1;
#endif
static BOOL PanelTransparencySystemOverride(void) {
    BOOL reduced=UIAccessibilityIsReduceTransparencyEnabled();
#ifdef YMC_GLASS_TESTING
    if(gPanelTestReduceTransparencyPolicy>=0)reduced=gPanelTestReduceTransparencyPolicy!=0;
#endif
    return reduced||gRoot.traitCollection.accessibilityContrast==UIAccessibilityContrastHigh;
}

static void ApplyPanelTransparency(CGFloat normalized) {
    if(!gSheet||!gPanelTransparencySlider)return;
    CGFloat choice=M3ClampPanelTransparency(normalized);
    BOOL override=PanelTransparencySystemOverride();
    gPanelTransparencySlider.systemMaterialOverride=override;
    M3GlassSetPanelTransparency(gSheet,choice);
    for(UIView *item in gStack.arrangedSubviews)
        if([item isKindOfClass:UIVisualEffectView.class])M3GlassSetPanelTransparency((UIVisualEffectView *)item,choice);
    CGFloat opacity;
    if(@available(iOS 26.0,*))opacity=override?.30:M3InterpolatePanelTransparency(choice,.30,.24,.18);
    else opacity=override?.42:M3InterpolatePanelTransparency(choice,.42,.36,.30);
    UIColor *scrim=[UIColor colorWithWhite:0 alpha:opacity];
    if(![gScrim.backgroundColor isEqual:scrim])gScrim.backgroundColor=scrim;
    if(gPanelTransparencySlider.value!=(float)choice)gPanelTransparencySlider.value=(float)choice;
    // Display percent without quantizing the saved native slider value.
    NSString *percent=[NSString stringWithFormat:@"%ld%%",(long)lround(choice*100)];
    if(![gPanelTransparencyValue.text isEqualToString:percent])gPanelTransparencyValue.text=percent;
    if(gPanelTransparencyHint.hidden==override)gPanelTransparencyHint.hidden=!override;
}

static void LayoutPanelTransparency(CGFloat width,UITraitCollection *traits) {
    if(!gPanelTransparencyHeader)return;
    BOOL vertical=UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    CGFloat titleWidth=ceil([gPanelTransparencyTitle.text sizeWithAttributes:@{NSFontAttributeName:gPanelTransparencyTitle.font}].width);
    CGFloat valueWidth=ceil([@"100%" sizeWithAttributes:@{NSFontAttributeName:gPanelTransparencyValue.font}].width);
    if(titleWidth+valueWidth+gPanelTransparencyHeader.spacing>width)vertical=YES;
    gPanelTransparencyHeader.axis=vertical?UILayoutConstraintAxisVertical:UILayoutConstraintAxisHorizontal;
    gPanelTransparencyHeader.alignment=vertical?UIStackViewAlignmentFill:UIStackViewAlignmentCenter;
    gPanelTransparencyValue.textAlignment=vertical?NSTextAlignmentLeft:NSTextAlignmentRight;
}

// The menu owns only this badge and its accent controls. No host artwork,
// private view discovery, audio interception or global theme override.
static void UpdateAuraAppearance(void) {
    if (!gAuraEmblem) return;
    YMCAuraLook *look = YMCAuraLook.shared;
    BOOL custom = look.colors && look.image && look.palette.chromatic;
    UIColor *accent = custom ? YMCAuraColor(look.palette.accent) : M3(@"primary");
    gPanelTransparencySlider.tintColor = accent;
    gMenuTabs.selectedSegmentTintColor = custom ? [accent colorWithAlphaComponent:.24] :
        [UIColor colorWithWhite:1 alpha:.16];
    gAuraEmblem.hidden = !look.image;
    gAuraEmblem.image = look.image;
    gAuraEmblem.motionEnabled = look.motion;
    gAuraEmblem.presentationActive = gSheetOpen && !gSheetTransitionPending && !gDlg && !gAuraPresented;
}

static void LayoutSheet(void) {
    if (!gSheet || !gRoot) return;
    NSString *word; int k = StatusKind(&word);
    UIColor *bg=M3(@"surfaceContainerHighest"), *fg=M3(@"onSurface");
    NSString *title=@"", *sub=@"";
    NSString *lastResult=gListDate?[NSDateFormatter localizedStringFromDate:gListDate dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]:@"—";
    switch(k){
        case YMCSheetStatusSafe:
            bg=M3(@"errorContainer");fg=M3(@"onErrorContainer");
            title=@"Безопасный режим";
            sub=@"Перехват отключён на этот запуск. Предыдущий запуск мог не дойти до контрольной отметки (например, при быстром закрытии); это не подтверждает сбой. Переключатели отражают сохранённые настройки. Обычный перезапуск может их применить.";
            break;
        case YMCSheetStatusDisabled:
            title=@"Подмена выключена";
            sub=@"Переключатель «Подмена цензуры» выключен. Остальные сохранённые настройки не изменены.";
            break;
        case YMCSheetStatusWaiting:
            bg=M3(@"warnContainer");fg=M3(@"onWarnContainer");
            title=@"Ожидание списка";
            sub=@"За этот запуск результат получения списка ещё не поступил. Состояние сети и воспроизведение не проверены.";
            break;
        case YMCSheetStatusError:
        case YMCSheetStatusErrorRetained:
            bg=M3(@"errorContainer");fg=M3(@"onErrorContainer");
            title=k==YMCSheetStatusErrorRetained?@"Ошибка обновления списка":@"Ошибка получения списка";
            if(gListDate)
                sub=[NSString stringWithFormat:@"После последнего успешного результата (%ld записей · %@) получена ошибка. Доступность списка не подтверждена. Можно повторить обновление.",(long)gListCount,lastResult];
            else sub=@"Получена ошибка; успешного результата за этот запуск ещё не было. Можно повторить обновление.";
            break;
        case YMCSheetStatusEmpty:
            bg=M3(@"warnContainer");fg=M3(@"onWarnContainer");
            title=@"Получен пустой список";
            sub=[NSString stringWithFormat:@"Последний результат: 0 записей · %@. Это не состояние загрузки. Можно повторить обновление.",lastResult];
            break;
        case YMCSheetStatusReady:
            bg=M3(@"goodContainer");fg=M3(@"onGoodContainer");
            title=@"Список получен";
            sub=[NSString stringWithFormat:@"Последний результат: %ld записей · %@\nОтмечено подмен за этот запуск: %ld\nРезультат списка не подтверждает воспроизведение.",(long)gListCount,lastResult,(long)gSubstituted];
            break;
    }
    M3GlassTint(gStatusCard, bg, 0.55);
    gStatusTitle.text = title; gStatusTitle.textColor = fg;
    gStatusSub.text = sub; gStatusSub.textColor = fg;
    if (gSwMain.on != YMCEnabled()) [gSwMain setOn:YMCEnabled() animated:YES];
    if (gSwRevive.on != YMCReviveEnabled()) [gSwRevive setOn:YMCReviveEnabled() animated:YES];
    if (gSwMarks.on != YMCMarksEnabled()) [gSwMarks setOn:YMCMarksEnabled() animated:YES];

    CGFloat w = gRoot.view.bounds.size.width, H = gRoot.view.bounds.size.height;
    if (w <= 0 || H <= 0) return;
    gScrim.frame = gRoot.view.bounds;
    UIEdgeInsets si = gRoot.view.safeAreaInsets;
    // Let the scroll view stay clear of the landscape notch and keep a readable
    // column on wider screens without changing the order of the controls.
    CGFloat scrollWidth = MIN(600, MAX(1, w - si.left - si.right));
    CGFloat scrollX = si.left + MAX(0, w - si.left - si.right - scrollWidth)/2;
    CGFloat maxHeight = MAX(1, MIN(H * 0.88, H - si.top - 8));
    const CGFloat chromeHeight=52;
    // Very short resizable windows must not lose their scrolling viewport.
    // In that case this same strip scrolls at the top, like the old header.
    BOOL pinned=maxHeight>=chromeHeight+si.bottom+44;
    UIView *chromeParent=pinned?gSheet.contentView:gScroll;
    if(gSheetChrome.superview!=chromeParent)[chromeParent addSubview:gSheetChrome];
    CGFloat stackTop=pinned?12:chromeHeight+12;
    if(gSheetStackTop.constant!=stackTop)gSheetStackTop.constant=stackTop;
    gScroll.frame = CGRectMake(scrollX,gScroll.frame.origin.y,scrollWidth,gScroll.bounds.size.height);
    UITraitCollection *traits=gRoot.traitCollection;
    CGFloat contentWidth=MAX(1,scrollWidth-48), groupWidth=MAX(1,contentWidth-36);
    LayoutPanelTransparency(contentWidth,traits);
    BOOL accessibility=UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    for(M3Button *button in gSettingsButtons) [button fitSettingsWidth:groupWidth traits:traits];
    for(M3Button *button in gAuraButtons) [button fitSettingsWidth:groupWidth traits:traits];
    [gSettingsAuthor fitSettingsWidth:contentWidth traits:traits];
    [gSettingsChannel fitSettingsWidth:contentWidth traits:traits];
    for(UIStackView *pair in gSettingsPairs) M3FitSettingsPair(pair,groupWidth,traits);
    for(UIStackView *row in gSettingsSwitchRows) M3FitSettingsSwitchRow(row,accessibility);
    CGFloat chipsWidth = 0; NSUInteger count = 0;
    for (UIView *chip in gInfoRow.arrangedSubviews) {
        if (chip != gInfoFill) {
            [(M3Chip *)chip fitSettingsWidth:MAX(1,contentWidth-40) traits:traits];
            chipsWidth += chip.intrinsicContentSize.width; count++;
        }
    }
    if (count > 1) chipsWidth += (count-1)*gInfoRow.spacing;
    BOOL stackChips = accessibility || chipsWidth > MAX(0,scrollWidth-48-40);
    gInfoRow.axis = stackChips ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    gInfoRow.alignment = stackChips ? UIStackViewAlignmentFill : UIStackViewAlignmentCenter;
    gInfoFill.hidden = stackChips;
    [gScroll layoutIfNeeded];
    CGSize fit = [gStack systemLayoutSizeFittingSize:CGSizeMake(MAX(1,scrollWidth-48), 0)
                       withHorizontalFittingPriority:UILayoutPriorityRequired
                             verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    // Pin only the existing 44pt close button and decorative grabber.
    // The title and author still scroll at large Dynamic Type sizes.
    CGFloat h = MIN(chromeHeight + fit.height + 12 + 24 + si.bottom, maxHeight);
    gSheet.bounds = CGRectMake(0, 0, w, h);
    gSheet.center = CGPointMake(w / 2, gSheetOpen ? H - h / 2 : H + h / 2);
    CGFloat pinnedHeight=pinned?chromeHeight:0;
    gSheetChrome.frame = CGRectMake(pinned?scrollX:0,0,scrollWidth,chromeHeight);
    gScroll.frame = CGRectMake(scrollX,pinnedHeight,scrollWidth,MAX(0,h-pinnedHeight));
    gScroll.contentInset = UIEdgeInsetsMake(0, 0, si.bottom, 0);
}

// Only extras notifications are coalesced. UI status/import/slider and
// explicit button actions retain their existing immediate update paths.
static void ApplyMenuSection(NSInteger selected, BOOL userAction) {
    if(!gMenuTabs||!gMenuSections.count||selected<0||selected>=(NSInteger)gMenuSections.count)return;
    gMenuTabs.selectedSegmentIndex=selected;
    // Detach inactive sections rather than forcing glass cards to height zero.
    // Their controls remain owned by gMenuSections and retain state.
    for(NSArray<UIView *> *page in gMenuSections)
        for(UIView *view in page)if(view.superview==gStack){
            [gStack removeArrangedSubview:view];[view removeFromSuperview];
        }
    for(UIView *view in gMenuSections[(NSUInteger)selected]){
        [gStack addArrangedSubview:view];
        if([view isKindOfClass:UILabel.class])[gStack setCustomSpacing:6 afterView:view];
    }
    ApplyPanelTransparency(PanelTransparencyChoice());
    if(userAction){
        [gScroll setContentOffset:CGPointZero animated:NO];
        [UIView performWithoutAnimation:^{ LayoutSheet(); }];
        if(UIAccessibilityIsVoiceOverRunning())
            UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,gMenuTabs);
    }
}

static void ScheduleExtrasRefresh(void) {
    gExtrasDirty=YES;
    // Nothing affected by UpdateExtrasUI is visible when the sheet is shut.
    // Keep the dirty state; opening synchronously reads the latest values.
    if(!gSheetOpen||!gSheet||gExtrasRefreshScheduled)return;
    gExtrasRefreshScheduled=YES;
#ifdef YMC_GLASS_TESTING
    gExtrasTestScheduled++;
#endif
    // Throttle, rather than restart a debounce on every notification.
    // The pending block reads current state, never a stale event snapshot.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,120*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        gExtrasRefreshScheduled=NO;
        if(!gExtrasDirty||!gSheetOpen||!gSheet)return;
#ifdef YMC_GLASS_TESTING
        gExtrasTestFlushed++;
#endif
        if(UpdateExtrasUI()){
#ifdef YMC_GLASS_TESTING
            gExtrasTestLayouts++;
#endif
            LayoutSheet();
        }
    });
}

static void InstallExtrasObserver(void) {
    if(gExtrasObserver)return;
    gExtrasObserver=[[NSNotificationCenter defaultCenter] addObserverForName:YMCExtrasChanged object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){
        ScheduleExtrasRefresh();
    }];
}

static void Redraw(void) {
    M3ApplyImportPresentation(gLyricsImportButton,gLyricsImportStatus,gLyricsImport,gLyricsImportMessage);
    UpdateExtrasUI(); ApplyPanelTransparency(PanelTransparencyChoice()); LayoutPill(); LayoutSheet();
}

// Never ask VoiceOver to focus an offscreen settings element: doing so
// can scroll the underlying panel away from the user's current location.
static BOOL VisibleSheetFocus(UIView *view) {
    if(!view||!gWindow||view.window!=gWindow||!gSheet||!gScroll||
        !view.isAccessibilityElement||([view isKindOfClass:UIControl.class]&&!((UIControl *)view).enabled))return NO;
    BOOL inScroll=[view isDescendantOfView:gScroll];
    // Outside the scroll view, only this sheet's one known pinned close
    // action qualifies. Its inline fallback follows the normal scroll path.
    BOOL pinnedClose=view==gSheetCloseButton&&view.superview==gSheetChrome&&
        gSheetChrome.superview==gSheet.contentView;
    if(!inScroll&&!pinnedClose)return NO;
    for(UIView *v=view;v;v=v.superview){
        // accessibilityElementsHidden hides descendants, not an accessible
        // element itself (a custom control may intentionally hide its parts).
        if(v.hidden||v.alpha<.05||(v!=view&&v.accessibilityElementsHidden))return NO;
        if(v==gSheet)break;
    }
    if(inScroll){
        CGRect frame=[view convertRect:view.bounds toView:gScroll];
        CGRect viewport=UIEdgeInsetsInsetRect(gScroll.bounds,gScroll.adjustedContentInset);
        return !CGRectIsEmpty(frame)&&CGRectContainsRect(CGRectInset(viewport,-.5,-.5),frame);
    }
    CGRect frame=[view convertRect:view.bounds toView:gWindow];
    CGRect strip=[gSheetChrome convertRect:gSheetChrome.bounds toView:gWindow];
    CGRect sheet=[gSheet convertRect:gSheet.bounds toView:gWindow];
    CGRect safe=[gRoot.view convertRect:gRoot.view.safeAreaLayoutGuide.layoutFrame toView:gWindow];
    CGRect viewport=CGRectIntersection(CGRectIntersection(strip,sheet),CGRectIntersection(safe,gWindow.bounds));
    return !CGRectIsEmpty(frame)&&!CGRectIsEmpty(viewport)&&
        CGRectContainsRect(CGRectInset(viewport,-.5,-.5),frame);
}
static void RememberDialogReturnFocus(UIView *source) {
    gDialogReturnFocus=nil;gDialogReturnWindow=nil;gDialogReturnGeneration=0;
    if(!gSheetOpen||gSheetTransitionPending||gDlg||!VisibleSheetFocus(source))return;
    gDialogReturnFocus=source;gDialogReturnWindow=gWindow;gDialogReturnGeneration=gSheetTransitionGeneration;
}
static UIView *FirstVisibleSheetFocus(UIView *view,BOOL controlsOnly){
    if(!view||view.hidden||view.alpha<.05)return nil;
    if(view.isAccessibilityElement){
        if((!controlsOnly||[view isKindOfClass:UIControl.class])&&VisibleSheetFocus(view))return view;
        return nil; // do not focus internals of a single accessibility element
    }
    if(view.accessibilityElementsHidden)return nil;
    for(UIView *child in view.subviews){UIView *candidate=FirstVisibleSheetFocus(child,controlsOnly);if(candidate)return candidate;}
    return nil;
}
// Only the actual unobscured underlying surface may receive a focus reset.
// A custom dialog or native presented controller owns its own focus instead.
static UIView *UnderlyingFocusTarget(void) {
    if(!gRoot||gSheetTransitionPending||gDlg||gRoot.presentedViewController)return nil;
    if(gSheetOpen&&!gSheet.hidden&&!gSheet.accessibilityElementsHidden){
        UIView *origin=gDialogReturnFocus;
        if(gDialogReturnWindow==gWindow&&gDialogReturnGeneration==gSheetTransitionGeneration&&VisibleSheetFocus(origin))return origin;
        if(VisibleSheetFocus(gSheetTitle))return gSheetTitle;
        UIView *visible=FirstVisibleSheetFocus(gStack,YES)?:FirstVisibleSheetFocus(gStack,NO);
        if(visible)return visible;
        return VisibleSheetFocus(gSheetCloseButton)?gSheetCloseButton:nil;
    }
    if(!gSheetOpen&&gSheet.hidden){
        UIView *native=YMCNativeGlassPlayerMenuButton(gWindow.windowScene);
        if(native)return native;
        if(!gPillHost.hidden&&!gPillHost.accessibilityElementsHidden)return gPillHost;
    }
    return nil;
}

static BOOL FinishSheetTransition(uint64_t generation,BOOL open,BOOL finished) {
    // UIKit can deliver completion for an interrupted animation after another
    // transition has already begun (even one with the same target state).
    if(!gSheetTransitionPending||generation!=gSheetTransitionGeneration||gSheetOpen!=open)return NO;
    gSheetTransitionPending=NO;
    if(!finished){
        [UIView performWithoutAnimation:^{gScrim.alpha=open?1:0;LayoutSheet();}];
    }
    if(!open){
        gScrim.hidden=YES;gSheet.hidden=YES;
        gSheet.accessibilityViewIsModal=NO;
        gRefreshNotice.hidden=YES;gRefreshNotice.text=nil;
        gPillHost.accessibilityElementsHidden=gDlg!=nil;
        // Only the completion for the latest close may resume the delay.
        SchedulePillCollapse();
    }
    UpdateAuraAppearance();
    YMCNativeGlassRefreshPlayerMenu();LayoutPill();
    UIView *focus=UnderlyingFocusTarget();
    if(focus&&UIAccessibilityIsVoiceOverRunning())UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,focus);
    return YES;
}

static void SetSheetOpen(BOOL open) {
    if(!gSheet||open==gSheetOpen)return;
    CancelPillCollapse();
    uint64_t generation=++gSheetTransitionGeneration;
    gDialogReturnFocus=nil;gDialogReturnWindow=nil;gDialogReturnGeneration=0;
    gSheetTransitionPending=YES;
    gAuraEmblem.presentationActive=NO;
    BOOL reduce=UIAccessibilityIsReduceMotionEnabled();
    if(open){
        if(ReconcileOrphanedChoosingImport())
            M3ApplyImportPresentation(gLyricsImportButton,gLyricsImportStatus,gLyricsImport,gLyricsImportMessage);
        UpdateExtrasUI();
        // Stage an offscreen start only for a truly hidden sheet. Reversing a
        // close in flight must continue from the current presentation, not
        // reset its frame and scrim before BeginFromCurrentState runs.
        if(gSheet.hidden){
            gSheetOpen=NO;
            LayoutSheet();
            gScrim.alpha=0;
        }
        gScrim.hidden=NO;gSheet.hidden=NO;
        gPillHost.accessibilityElementsHidden=YES;
        gSheet.accessibilityViewIsModal=YES;
        gSheetOpen=YES;
        LayoutPill();YMCNativeGlassRefreshPlayerMenu();
        void (^show)(void)=^{gScrim.alpha=1;LayoutSheet();};
        void (^done)(BOOL)=^(BOOL finished){FinishSheetTransition(generation,YES,finished);};
        if(reduce){show();done(YES);}
        else [UIView animateWithDuration:.40 delay:0 usingSpringWithDamping:.9 initialSpringVelocity:0
            options:UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionBeginFromCurrentState animations:show completion:done];
    }else{
        gSheetOpen=NO;
        void (^hide)(void)=^{gScrim.alpha=0;LayoutSheet();};
        void (^done)(BOOL)=^(BOOL finished){FinishSheetTransition(generation,NO,finished);};
        if(reduce){hide();done(YES);}
        else [UIView animateWithDuration:.24 delay:0 options:UIViewAnimationOptionCurveEaseIn|UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionBeginFromCurrentState animations:hide completion:done];
    }
}


#pragma mark - диалог Material 3

static UITextField *gDlgField;
static void (^gDlgHandler)(NSInteger);
static UIWindow *gPrevKey;

static UITextField *FindField(UIView *v) {
    if ([v isKindOfClass:[UITextField class]]) return (UITextField *)v;
    for (UIView *s in v.subviews) { UITextField *f = FindField(s); if (f) return f; }
    return nil;
}

// The keyboard guide constrains this entire host to the usable viewport.
// Its stack lives in a scroll view so long messages and all actions remain
// available even in landscape, at accessibility sizes, or while editing.
@interface YMCDialogContentHost : UIView
@property(nonatomic,strong) UIView *card;
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) UIStackView *stack, *buttonRow;
@property(nonatomic,strong) NSArray<M3Button *> *actions;
@property(nonatomic) CGSize lastViewport;
@end

static UITextField *FocusedField(UIView *v) {
    if ([v isKindOfClass:UITextField.class] && v.isFirstResponder) return (UITextField *)v;
    for (UIView *s in v.subviews) { UITextField *f=FocusedField(s); if(f)return f; }
    return nil;
}

@implementation YMCDialogContentHost
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if(![previous.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory])
        [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if(self.bounds.size.width<=0 || self.bounds.size.height<=0){self.card.hidden=YES;return;}
    self.card.hidden=NO;
    CGFloat cardWidth=MIN(400,self.bounds.size.width);
    CGFloat padding=MIN(20,cardWidth*.1), width=MAX(1,cardWidth-2*padding);
    UITraitCollection *traits=self.traitCollection;
    NSUInteger count=self.actions.count;
    CGFloat cell=MAX(1,(width-self.buttonRow.spacing*MAX(0,(NSInteger)count-1))/MAX((NSUInteger)1,count));
    BOOL vertical=UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    for(M3Button *button in self.actions)
        if([button settingsNaturalWidthForTraits:traits]>cell)vertical=YES;
    self.buttonRow.axis=vertical?UILayoutConstraintAxisVertical:UILayoutConstraintAxisHorizontal;
    self.buttonRow.distribution=vertical?UIStackViewDistributionFill:UIStackViewDistributionFillEqually;
    for(M3Button *button in self.actions)
        [button fitSettingsWidth:vertical?width:cell traits:traits];
    for(UIView *item in self.stack.arrangedSubviews)
        if([item isKindOfClass:UILabel.class])((UILabel *)item).preferredMaxLayoutWidth=width;
    CGSize fit=[self.stack systemLayoutSizeFittingSize:CGSizeMake(width,0)
                         withHorizontalFittingPriority:UILayoutPriorityRequired
                               verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat contentHeight=ceil(MAX(0,fit.height))+2*padding;
    CGFloat height=MIN(contentHeight,self.bounds.size.height);
    self.card.frame=CGRectMake((self.bounds.size.width-cardWidth)/2,(self.bounds.size.height-height)/2,cardWidth,height);
    self.card.layer.shadowPath=[UIBezierPath bezierPathWithRoundedRect:self.card.bounds cornerRadius:self.card.layer.cornerRadius].CGPath;
    self.scroll.frame=self.card.bounds;
    self.stack.frame=CGRectMake(padding,padding,width,MAX(0,contentHeight-2*padding));
    self.scroll.contentSize=CGSizeMake(cardWidth,contentHeight);
    [self.stack layoutIfNeeded];
    BOOL resized=!CGSizeEqualToSize(self.lastViewport,self.scroll.bounds.size);
    self.lastViewport=self.scroll.bounds.size;
    if(resized) {
        CGFloat end=MAX(0,contentHeight-height);
        if(self.scroll.contentOffset.y>end)[self.scroll setContentOffset:CGPointMake(0,end) animated:NO];
        UITextField *field=FocusedField(self.stack);
        if(field)[self.scroll scrollRectToVisible:CGRectInset([field convertRect:field.bounds toView:self.scroll],0,-8) animated:NO];
    }
}
@end

// The fade can finish after a new dialog, sheet transition, or overlay
// rebuild. Only the originating window/generations may request focus.
static UIView *DismissedDialogFocusTarget(UIWindow *window,uint64_t sheetGeneration,uint64_t dialogSerial){
    if(!window||window!=gWindow||!window.windowScene||sheetGeneration!=gSheetTransitionGeneration||
        dialogSerial!=gDialogPresentationSerial)return nil;
    return UnderlyingFocusTarget();
}
static void DismissDialog(void) {
    UIView *d=gDlg;
    if(!d)return;
    __weak UIWindow *dismissalWindow=gWindow;
    uint64_t dismissalGeneration=gSheetTransitionGeneration,dismissalSerial=gDialogPresentationSerial;
    gDlg=nil;
    gDlgField=nil;
    gDlgHandler=nil;
    [d endEditing:YES];
    if(gPrevKey){[gPrevKey makeKeyWindow];gPrevKey=nil;}
    d.userInteractionEnabled=NO;
    d.accessibilityViewIsModal=NO;
    d.accessibilityElementsHidden=YES;
    gSheet.accessibilityElementsHidden=NO;
    UpdateAuraAppearance();
    gPillHost.accessibilityElementsHidden=gSheetOpen;
    void (^done)(BOOL)=^(BOOL finished){
        [d removeFromSuperview];
        dispatch_async(dispatch_get_main_queue(),^{
            UIView *focus=DismissedDialogFocusTarget(dismissalWindow,dismissalGeneration,dismissalSerial);
            if(focus&&UIAccessibilityIsVoiceOverRunning())
                UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,focus);
        });
    };
    if(UIAccessibilityIsReduceMotionEnabled()){d.alpha=0;done(YES);}
    else [UIView animateWithDuration:.2 animations:^{d.alpha=0;} completion:done];
}

static void ShowDialog(NSString *title, NSString *body, UIView *accessory, NSArray<NSString *> *buttons, void (^handler)(NSInteger)) {
    if(!gRoot)return;
    DismissDialog();
    ++gDialogPresentationSerial;
    gDlgHandler=[handler copy];
    gDlgField=accessory?FindField(accessory):nil;

    UIView *scrim=[[UIView alloc]initWithFrame:gRoot.view.bounds];
    scrim.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    scrim.backgroundColor=[UIColor colorWithWhite:0 alpha:.5];
    scrim.accessibilityViewIsModal=YES;
    YMCDialogContentHost *host=[YMCDialogContentHost new];
    host.translatesAutoresizingMaskIntoConstraints=NO;
    UIView *card=[UIView new];
    card.backgroundColor=M3(@"surfaceContainerHigh");card.layer.cornerRadius=28;
    card.layer.cornerCurve=kCACornerCurveContinuous;
    M3Elevate(card,3);
    UIScrollView *scroll=[UIScrollView new];
    scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;
    scroll.clipsToBounds=YES;scroll.layer.cornerRadius=28;scroll.layer.cornerCurve=kCACornerCurveContinuous;

    UILabel *heading=M3SettingsLabel(@"headlineSmall",@"onSurface",title);
    heading.accessibilityTraits|=UIAccessibilityTraitHeader;
    NSMutableArray *items=[NSMutableArray arrayWithObject:heading];
    if(body.length)[items addObject:M3SettingsLabel(@"bodyMedium",@"onSurfaceVariant",body)];
    if(accessory)[items addObject:accessory];
    UIStackView *btns=[UIStackView new];
    btns.axis=UILayoutConstraintAxisHorizontal;btns.spacing=4;btns.alignment=UIStackViewAlignmentFill;
    NSMutableArray<M3Button *> *actionViews=[NSMutableArray array];
    for(NSUInteger i=0;i<buttons.count;i++){
        M3Button *button=[M3Button button:buttons[i] style:M3ButtonText symbol:nil];
        button.tag=(NSInteger)i;
        [button addTarget:[YMCActions shared] action:@selector(dialogButton:) forControlEvents:UIControlEventTouchUpInside];
        [btns addArrangedSubview:button];[actionViews addObject:button];
    }
    [items addObject:btns];
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:items];
    stack.axis=UILayoutConstraintAxisVertical;stack.spacing=14;

    host.card=card;host.scroll=scroll;host.stack=stack;host.buttonRow=btns;host.actions=actionViews;
    [scroll addSubview:stack];[card addSubview:scroll];[host addSubview:card];[scrim addSubview:host];
    [gRoot.view addSubview:scrim];
    UILayoutGuide *safe=scrim.safeAreaLayoutGuide;
    // Let the host shrink when a software keyboard appears; the low-priority
    // preference keeps the same full-height safe area with no keyboard.
    NSLayoutConstraint *preferBottom=[host.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12];
    preferBottom.priority=UILayoutPriorityDefaultHigh;
    NSLayoutConstraint *aboveKeyboard=[host.bottomAnchor constraintLessThanOrEqualToAnchor:scrim.keyboardLayoutGuide.topAnchor constant:-12];
    aboveKeyboard.priority=999;
    [NSLayoutConstraint activateConstraints:@[
        [host.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [host.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [host.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [host.bottomAnchor constraintLessThanOrEqualToAnchor:safe.bottomAnchor constant:-12],
        [host.heightAnchor constraintGreaterThanOrEqualToConstant:0],
        preferBottom,aboveKeyboard,
    ]];
    gDlg=scrim;
    gSheet.accessibilityElementsHidden=YES;
    gAuraEmblem.presentationActive=NO;
    gPillHost.accessibilityElementsHidden=YES;
    [gRoot.view layoutIfNeeded];
    void (^shown)(BOOL)=^(BOOL finished){
        if(gDlg==scrim&&!gRoot.presentedViewController&&UIAccessibilityIsVoiceOverRunning())
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,heading);
    };
    if(UIAccessibilityIsReduceMotionEnabled())shown(YES);
    else {
        scrim.alpha=0;
        // The card is framed by layout as the keyboard/rotation changes;
        // fade the scrim without transforming that coordinate system.
        [UIView animateWithDuration:.25 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{scrim.alpha=1;} completion:shown];
    }
    if(gDlgField){
        for(UIWindow *w in gWindow.windowScene.windows)if(w.isKeyWindow&&w!=gWindow){gPrevKey=w;break;}
        [gWindow makeKeyWindow];
        UITextField *field=gDlgField;
        // Don't steal the next dialog's focus if this one closes early.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            if(gDlg!=scrim||gDlgField!=field||UIAccessibilityIsVoiceOverRunning())return;
            [field becomeFirstResponder];
            [host.scroll scrollRectToVisible:CGRectInset([field convertRect:field.bounds toView:host.scroll],0,-8) animated:NO];
        });
    }
}

static void Haptic(void) {
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g impactOccurred];
}

@interface YMCDialogTextField : UITextField
@end
@implementation YMCDialogTextField
- (CGSize)intrinsicContentSize {
    CGSize size=[super intrinsicContentSize];
    size.height=MAX(48,ceil(self.font.lineHeight)+16);
    return size;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if(![previous.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory]){
        self.font=M3SettingsFont(@"bodyMedium",self.traitCollection);
        [self invalidateIntrinsicContentSize];
    }
}
@end


// Explicit local manual-text decisions. The initial Paste action only
// captures validated immutable data; the second dialog owns any mutation.
// Do not use pasted content in dialog/log/report text.
static NSString *OwnLyricsValidID(NSString *raw) {
    if(![raw isKindOfClass:NSString.class])return nil;
    NSString *clean=[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return ValidLyricsID(clean)?[clean copy]:nil;
}
static void OwnLyricsInvalidID(void) {
    ShowDialog(@"Неверный ID",@"Введите числовой ID трека (до 24 цифр). Тексты не изменены.",nil,@[@"OK"],nil);
}
static void ConfirmOwnLyricsMutation(NSString *track,NSString *payload) {
    // A nil payload is used only by the explicit delete action. Save always
    // passes a nonempty validated immutable snapshot.
    BOOL deleting=payload==nil;
    NSString *body=deleting
        ?[NSString stringWithFormat:@"ID трека: %@. Удалится только добавленный вами на этом устройстве ручной текст этого ID. Импортированные и другие тексты не изменятся; текст из другого источника может остаться видимым.",track]
        :[NSString stringWithFormat:@"ID трека: %@. Длина текста: %lu символов. Текст будет сохранён локально на устройстве. Сохранение заменит ранее добавленный вами ручной текст этого ID, если он есть. Импортированная база и другие записи не изменятся.",track,(unsigned long)payload.length];
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(deleting?@"Удалить свой текст?":@"Сохранить текст?",body,nil,@[@"Отмена",deleting?@"Удалить":@"Сохранить"],^(NSInteger choice) {
        // Either button consumes the decision, including cancellation.
        // A retained handler cannot replay a cancelled or completed choice.
        if(consumed)return;
        consumed=YES;
        if(choice!=1||!gDialogActionDispatching||gDialogActionSerial!=serial||
           !window||window!=gWindow||!IsConnectedOverlayScene(window.windowScene)||
           generation!=gSheetTransitionGeneration||serial!=gDialogPresentationSerial||
           !gSheetOpen||gSheetTransitionPending||gDlg||gRoot.presentedViewController)return;
        // dialogButton has already cleared the current handler and dismissed
        // its modal. A retired or repeated button cannot invoke another save.
        BOOL ok=YMCSetUserLyrics(track,payload);
        if(deleting){
            ShowDialog(ok?@"Готово":@"Не получилось",ok?@"Ручная запись удалена, если она была. Другие источники текста не изменены.":@"Не удалось изменить локальные тексты.",nil,@[@"OK"],nil);
        }else{
            ShowDialog(ok?@"Текст сохранён":@"Не удалось сохранить",ok?@"Откройте текст трека заново. Если клиент запомнил старый ответ, переключите трек.":@"Не удалось сохранить локальный текст. Проверьте свободное место.",nil,@[@"OK"],nil);
        }
    });
    serial=gDialogPresentationSerial;
}
static void ConfirmOwnLyricsSave(NSString *rawID,NSString *clipboardText) {
    NSString *track=OwnLyricsValidID(rawID);
    if(!track){OwnLyricsInvalidID();return;}
    if([clipboardText isKindOfClass:NSString.class]&&clipboardText.length>128*1024){
        ShowDialog(@"Текст слишком большой",@"Максимум 131 072 символа. Тексты не изменены.",nil,@[@"OK"],nil);
        return;
    }
    NSString *payload=[LyricsString(clipboardText) copy];
    if(!payload){
        ShowDialog(@"Буфер пуст",@"Скопируйте обычный текст или LRC и повторите. Тексты не изменены.",nil,@[@"OK"],nil);
        return;
    }
    ConfirmOwnLyricsMutation(track,payload);
}
static void ConfirmOwnLyricsDelete(NSString *rawID) {
    NSString *track=OwnLyricsValidID(rawID);
    if(!track){OwnLyricsInvalidID();return;}
    ConfirmOwnLyricsMutation(track,nil);
}

// Own-reference fields use the same local-only canonical ID and validation
// rules as YMCUserSubSet. Do not query the host or resolve the address here.
static NSString *OwnSubEffectiveID(NSString *raw) {
    if(![raw isKindOfClass:NSString.class])return nil;
    NSString *clean=[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSRange colon=[clean rangeOfString:@":"];
    if(colon.location!=NSNotFound)clean=[clean substringToIndex:colon.location];
    if(!clean.length||[clean rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location!=NSNotFound)return nil;
    return [clean copy];
}
static NSString *OwnSubValidReference(NSString *raw) {
    if(![raw isKindOfClass:NSString.class])return nil;
    NSString *clean=[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return ([clean hasPrefix:@"https://"]&&[NSURL URLWithString:clean]!=nil)?[clean copy]:nil;
}
static BOOL OwnSubActionCurrent(YMCWindow *window,uint64_t generation,uint64_t serial) {
    // Reuse the dialogButton's synchronous action token. A retained closure
    // or a cancelled, dismissed, replaced, or reopened dialog is not a choice.
    return gDialogActionDispatching&&gDialogActionSerial==serial&&
        window&&window==gWindow&&IsConnectedOverlayScene(window.windowScene)&&
        generation==gSheetTransitionGeneration&&serial==gDialogPresentationSerial&&
        gSheetOpen&&!gSheetTransitionPending&&!gDlg&&!gRoot.presentedViewController;
}
static void FinishOwnSubSave(NSString *track,NSString *reference,BOOL replacing) {
    if(YMCUserSubSet(track,reference)){
        Redraw();
        NSString *body=[NSString stringWithFormat:@"ID трека: %@. Локальная подмена сохранена. Другие записи не изменены. Воспроизведение не проверялось.",track];
        ShowDialog(replacing?@"Заменено":@"Добавлено",body,nil,@[@"OK"],nil);
    }else{
        ShowDialog(@"Не получилось",@"Не удалось сохранить свою подмену. Проверьте ID и HTTPS-адрес.",nil,@[@"OK"],nil);
    }
}
static void BeginOwnSubSave(NSString *rawID,NSString *rawReference) {
    NSString *track=OwnSubEffectiveID(rawID);
    if(!track){
        ShowDialog(@"Неверный ID",@"Введите числовой ID трека. Свои подмены не изменены.",nil,@[@"OK"],nil);
        return;
    }
    NSString *reference=OwnSubValidReference(rawReference);
    if(!reference){
        ShowDialog(@"Неверная ссылка",@"Проверьте HTTPS-адрес. Свои подмены не изменены.",nil,@[@"OK"],nil);
        return;
    }
    // This accessor reads the local ymc_user_subs preferences only. Keep
    // reference strings in an immutable snapshot, not dialog or log text.
    id saved=YMCUserSubURL(track);
    if(saved&&![saved isKindOfClass:NSString.class]){
        ShowDialog(@"Подмена недоступна",@"Сохранённая локальная запись имеет неизвестный формат. Ничего не изменено.",nil,@[@"OK"],nil);
        return;
    }
    NSString *prior=[saved copy];
    if(!prior){FinishOwnSubSave(track,reference,NO);return;}
    if([prior isEqualToString:reference]){
        ShowDialog(@"Уже сохранено",@"Для этого ID уже сохранена та же ссылка. Ничего не изменено.",nil,@[@"OK"],nil);
        return;
    }
    NSString *body=[NSString stringWithFormat:@"ID трека: %@. Для этого ID уже сохранена ручная подмена. Подтверждение заменит прежнюю локальную ссылку новой; другие записи не изменятся.",track];
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(@"Заменить свою подмену?",body,nil,@[@"Отмена",@"Заменить"],^(NSInteger choice){
        if(consumed)return;
        consumed=YES;
        if(choice!=1||!OwnSubActionCurrent(window,generation,serial))return;
        // Refuse to overwrite a locally changed/deleted mapping while the
        // confirmation was open; no external lookup and no playback check.
        id current=YMCUserSubURL(track);
        if(![current isKindOfClass:NSString.class]||![prior isEqualToString:current]){
            ShowDialog(@"Подмена изменилась",@"Локальная запись изменилась, пока был открыт диалог. Ничего не заменено. Откройте «Свои подмены» и повторите.",nil,@[@"OK"],nil);
            return;
        }
        FinishOwnSubSave(track,reference,YES);
    });
    serial=gDialogPresentationSerial;
}
static void ConfirmOwnSubsClear(void) {
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(@"Очистить свои подмены?",@"Все добавленные вручную подмены будут удалены. Основной список не изменится.",nil,@[@"Отмена",@"Очистить"],^(NSInteger choice){
        if(consumed)return;
        consumed=YES;
        if(choice!=1||!OwnSubActionCurrent(window,generation,serial))return;
        YMCUserSubsClear();Redraw();
    });
    serial=gDialogPresentationSerial;
}

// This second dialog belongs only to the opt-in diagnostic IPA. Use a
// one-shot current dialog action, not an old/replayed callback.
#ifdef YMC_GLASS_TESTING
// Isolated panel fixture only: allow the real dialog and capture its explicit
// copy action without reading/writing a pasteboard or enabling host hooks.
static BOOL gBackgroundProbeDialogTestGate;
static void (^gBackgroundProbeDialogTestCopy)(NSString *);
#endif
static BOOL BackgroundProbeDialogAvailable(void) {
#ifdef YMC_GLASS_TESTING
    if(gBackgroundProbeDialogTestCopy)return gBackgroundProbeDialogTestGate;
#endif
    return YMCNativeGlassDiagnosticsAvailable();
}
static void CopyBackgroundProbeReport(void) {
    // Re-read the current coarse, fixed report on the explicit copy action:
    // the 30-second probe may have completed since the dialog was opened.
    NSString *report=YMCNativeGlassBackgroundProbeReport();
#ifdef YMC_GLASS_TESTING
    if(gBackgroundProbeDialogTestCopy){gBackgroundProbeDialogTestCopy(report);return;}
#endif
    UIPasteboard.generalPasteboard.string=report;
}
static void ShowBackgroundProbeDialogResult(BOOL resultOnly) {
    if(!BackgroundProbeDialogAvailable())return;
    BOOL running=YMCNativeGlassBackgroundProbeRunning();
    NSString *report=YMCNativeGlassBackgroundProbeReport();
    NSString *body=resultOnly?report:[NSString stringWithFormat:@"%@\n\nТолько на 30 секунд: после включения заново откройте полноэкранный плеер. Проба меняет лишь нижний цветовой слой из имеющегося цвета фона, если его контейнер подходит. Не меняет кнопки, обложку, тексты или воспроизведение. Если слой закрыт интерфейсом, эффекта не будет. Сравните вид до и после. Проба снимается при закрытии плеера, смене активного окна или по таймеру. «Копировать отчёт A/B» копирует только результат этой пробы, не общую диагностику.",report];
    NSArray<NSString *> *buttons=resultOnly?@[@"Закрыть",@"Копировать отчёт A/B"]:@[@"Закрыть",running?@"Выключить":@"Включить",@"Копировать отчёт A/B"];
    NSInteger copyIndex=resultOnly?1:2;
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(@"Проба фона A/B",body,nil,buttons,^(NSInteger i){
        if(consumed)return;consumed=YES;
        if(!OwnSubActionCurrent(window,generation,serial)||!BackgroundProbeDialogAvailable())return;
        if(i==copyIndex){CopyBackgroundProbeReport();return;}
        if(resultOnly||i!=1)return;
        if(running)YMCNativeGlassBackgroundProbeStop();
        else if(YMCNativeGlassBackgroundProbeBegin(window.windowScene)){SetSheetOpen(NO);return;}
        ShowBackgroundProbeDialogResult(YES);
    });
    serial=gDialogPresentationSerial;
}
static void ShowBackgroundProbeDialog(void) { ShowBackgroundProbeDialogResult(NO); }

static NSNumber *MenuPresetNumber(id value) {
    return [value isKindOfClass:NSNumber.class]&&CFGetTypeID((__bridge CFTypeRef)value)!=CFBooleanGetTypeID()?value:nil;
}
static BOOL DecodeMenuPreset(NSString *text,YMCMenuPreset *out) {
    if(![text isKindOfClass:NSString.class]||!text.length||text.length>2048||!out)return NO;
    NSData *bytes=[text dataUsingEncoding:NSUTF8StringEncoding];
    if(!bytes||bytes.length>4096)return NO;
    id raw=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
    if(![raw isKindOfClass:NSDictionary.class]||[raw count]!=4)return NO;
    NSDictionary *d=raw;
    if(![MenuPresetNumber(d[@"version"]) isEqual:@1])return NO;
    NSNumber *t=MenuPresetNumber(d[@"transparency"]),*dock=MenuPresetNumber(d[@"dock"]);
    if(!t||!dock||![(@[@(-1),@0,@1]) containsObject:dock])return NO;
    YMCMenuPreset p=YMCMenuPresetDefault();p.transparency=t.doubleValue;p.dock=dock.intValue;
    id pos=d[@"position"];
    if(pos!=NSNull.null){
        if(![pos isKindOfClass:NSArray.class]||[pos count]!=2)return NO;
        NSNumber *x=MenuPresetNumber(pos[0]),*y=MenuPresetNumber(pos[1]);if(!x||!y)return NO;
        p.hasPosition=true;p.x=x.doubleValue;p.y=y.doubleValue;
    }
    if(!YMCMenuPresetValid(p))return NO;*out=p;return YES;
}
static NSString *EncodeMenuPreset(void) {
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    YMCMenuPreset p=YMCMenuPresetDefault();p.transparency=PanelTransparencyChoice();
    NSInteger dock=[ud integerForKey:kDockKey];p.dock=dock>=-1&&dock<=1?(int)dock:0;
    id saved=[ud objectForKey:kPosKey];
    if([saved isKindOfClass:NSArray.class]&&[saved count]==2){
        NSNumber *x=MenuPresetNumber(saved[0]),*y=MenuPresetNumber(saved[1]);
        if(x&&y){p.x=x.doubleValue;p.y=y.doubleValue;p.hasPosition=true;if(!YMCMenuPresetValid(p))p.hasPosition=false;}
    }
    id position=p.hasPosition?(id)@[@(p.x),@(p.y)]:(id)NSNull.null;
    NSDictionary *json=@{@"version":@1,@"transparency":@(p.transparency),@"dock":@(p.dock),@"position":position};
    NSData *data=[NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
    return data?[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]:nil;
}
static void ApplyMenuPreset(YMCMenuPreset p) {
    if(!YMCMenuPresetValid(p))return;
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    [ud setDouble:p.transparency forKey:kPanelTransparencyKey];
    [ud setInteger:p.dock forKey:kDockKey];
    if(p.hasPosition)[ud setObject:@[@(p.x),@(p.y)] forKey:kPosKey];
    else [ud removeObjectForKey:kPosKey];
    CancelPillCollapse();gPillExpanded=NO;ApplyPanelTransparency(p.transparency);Redraw();
}

@implementation YMCActions
+ (instancetype)shared { static YMCActions *a; static dispatch_once_t o; dispatch_once(&o, ^{ a = [YMCActions new]; }); return a; }
- (void)togglePanel { SetSheetOpen(!gSheetOpen); }
- (void)closePanel { SetSheetOpen(NO); }
- (void)menuSectionChanged:(UISegmentedControl *)sender {
    if(sender!=gMenuTabs||!gSheetOpen||gDlg)return;
    SupersedeDeferredResultPresentation();ApplyMenuSection(sender.selectedSegmentIndex,YES);
}
- (void)copyAppearance:(UIButton *)sender {
    if(!gSheetOpen||gDlg||sender.window!=gWindow||!VisibleSheetFocus(sender))return;
    SupersedeDeferredResultPresentation();RememberDialogReturnFocus(sender);
    NSString *code=EncodeMenuPreset();
    if(!code){ShowDialog(@"Не удалось сохранить",@"Код не создан.",nil,@[@"OK"],nil);return;}
    UIPasteboard.generalPasteboard.string=code;
    ShowDialog(@"Код оформления скопирован",@"Сохрани его в заметках. На другом устройстве нажми «Восстановить вид». В коде только прозрачность и положение капсулы.",nil,@[@"OK"],nil);
}
- (void)restoreAppearance:(UIButton *)sender {
    if(!gSheetOpen||gDlg||sender.window!=gWindow||!VisibleSheetFocus(sender))return;SupersedeDeferredResultPresentation();RememberDialogReturnFocus(sender);
    YMCMenuPreset p;
    if(!DecodeMenuPreset(UIPasteboard.generalPasteboard.string,&p)){
        ShowDialog(@"Код не распознан",@"Скопируй код оформления YMcensure. Другие данные не принимаются.",nil,@[@"OK"],nil);return;
    }
    ShowDialog(@"Восстановить оформление?",@"Изменятся только прозрачность меню и положение капсулы. База, треки и остальные настройки останутся прежними.",nil,@[@"Отмена",@"Восстановить"],^(NSInteger choice){if(choice==1)ApplyMenuPreset(p);});
}
- (void)resetAppearance:(UIButton *)sender {
    if(!gSheetOpen||gDlg||sender.window!=gWindow||!VisibleSheetFocus(sender))return;SupersedeDeferredResultPresentation();RememberDialogReturnFocus(sender);
    ShowDialog(@"Сбросить оформление?",@"Прозрачность станет 50%, капсула вернётся в исходное положение. Остальные настройки не изменятся.",nil,@[@"Отмена",@"Сбросить"],^(NSInteger choice){if(choice==1)ApplyMenuPreset(YMCMenuPresetDefault());});
}
- (void)mainChanged:(M3Switch *)s {
    [[NSUserDefaults standardUserDefaults] setBool:s.on forKey:kEnabledKey];
    YMCLogExt(s.on ? @"подмена включена пользователем" : @"подмена выключена пользователем");
    Redraw();
}
- (void)reviveChanged:(M3Switch *)s {
    [[NSUserDefaults standardUserDefaults] setBool:s.on forKey:kReviveKey];
    YMCLogExt(s.on ? @"возврат удалённых включён" : @"возврат удалённых выключен");
}
- (void)marksChanged:(M3Switch *)s {
    [[NSUserDefaults standardUserDefaults] setBool:s.on forKey:kMarksKey];
    YMCLogExt(s.on ? @"метки ✓ включены" : @"метки ✓ выключены");
}
- (void)panelTransparencyChanged:(UISlider *)slider {
    if(slider!=gPanelTransparencySlider)return;
    CGFloat value=M3ClampPanelTransparency(slider.value);
    [NSUserDefaults.standardUserDefaults setDouble:value forKey:kPanelTransparencyKey];
    // Increase/decrease color fills only; don't redraw or fit the sheet for
    // every continuous native control movement.
    ApplyPanelTransparency(value);
}
- (void)nowLyricsChanged:(M3Switch *)s {
    // The row discloses metadata-only LRCLIB before the first opt-in.
    // Preserve every explicit Off/Custom/Auto decision across updates.
    if(s.on&&[YMCLyricsPreset() isEqual:@"unset"])YMCSetLyricsPreset(@"auto");
    YMCSetNowLyricsEnabled(s.on);s.on=YMCNowLyricsEnabled();
    YMCNativeGlassRefreshPlayerMenu();
}
- (void)nativeCoverChanged:(M3Switch *)s { YMCSetNativeCoverEnabled(s.on); YMCNativeGlassRefreshPlayerMenu(); }
- (void)nativeGlassChanged:(M3Switch *)s { YMCSetNativeGlassEnabled(s.on); YMCLogExt(s.on ? @"стекло штатных кнопок включено" : @"стекло штатных кнопок выключено"); }
- (void)nativeGlassDiagnostics:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    if(!YMCNativeGlassDiagnosticsAvailable())return;
    NSString *report=YMCNativeGlassDiagnosticsReport();
    if(report.length)report=[report stringByAppendingFormat:@"\n\n%@ · режим %@ · перехват API %@\n%@\n%@",
        YMCNowLyricsDiagnostics(),YMCLyricsPreset(),YMCEnabled()?@"вкл.":@"выкл.",
        YMCPlayerSubtitleDiagnostics(),YMCNativeCoverDiagnostics()];
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    if(report.length){
        ShowDialog(@"Диагностика плеера",report,nil,@[@"Закрыть",@"Копировать",@"Повторить",@"Фон A/B"],^(NSInteger i){
            if(consumed)return;consumed=YES;
            if(!OwnSubActionCurrent(window,generation,serial)||!YMCNativeGlassDiagnosticsAvailable())return;
            if(i==1){UIPasteboard.generalPasteboard.string=report;return;}
            if(i==2&&YMCNativeGlassDiagnosticsBegin())SetSheetOpen(NO);
            if(i==3)ShowBackgroundProbeDialog();
        });
    }else ShowDialog(@"Диагностика плеера",
        @"Нажмите «Начать» и в течение 15 секунд откройте полноэкранный плеер. Затем вернитесь сюда. Отчёт покажет состояние кнопки, обложки и строки артиста, режим источника, загрузку текста и наличие времени воспроизведения. Названия треков, тексты и изображения не собираются. Отчёт не отправляется автоматически. «Копировать» сохраняет его в буфер обмена. «Фон A/B» — отдельная визуальная проверка.",
        nil,@[@"Отмена",@"Начать",@"Фон A/B"],^(NSInteger i){
            if(consumed)return;consumed=YES;
            if(!OwnSubActionCurrent(window,generation,serial)||!YMCNativeGlassDiagnosticsAvailable())return;
            if(i==1&&YMCNativeGlassDiagnosticsBegin())SetSheetOpen(NO);
            if(i==2)ShowBackgroundProbeDialog();
        });
    serial=gDialogPresentationSerial;
}
- (void)openHistory { SupersedeDeferredResultPresentation(); YMCShowHistory(gRoot); }
- (void)openChannel {
    SupersedeDeferredResultPresentation();
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://t.me/censuregram"] options:@{} completionHandler:nil];
}
- (void)refresh {
    // This void handler has no request identity or completion contract.
    // Present only a receipt of this local action, not a fabricated load state.
    UILabel *notice=gRefreshNotice;
    uint64_t generation=gSheetTransitionGeneration;
    void (^handler)(void)=gRefresh;
    if(handler)handler();
    YMCLogExt(@"ручное обновление списка");
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g impactOccurred];
    if(!notice||notice!=gRefreshNotice||generation!=gSheetTransitionGeneration||
       !gSheetOpen||gSheet.hidden||notice.window!=gWindow)return;
    notice.text=handler?@"Команда обновления передана. Последний результат — в карточке состояния."
                       :@"Обновление недоступно в этом запуске.";
    notice.hidden=NO;
    [UIView performWithoutAnimation:^{LayoutSheet();}];
    if(UnderlyingFocusTarget()&&UIAccessibilityIsVoiceOverRunning())
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,notice.text);
}
- (void)shareLog {
    if(!NSThread.isMainThread||gLogShareBusy||
       !OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial))return;
    gLogShareBusy=YES;
    SupersedeDeferredResultPresentation();
    __weak YMCWindow *window=gWindow;
    __weak YMCRoot *root=gRoot;
    uint64_t generation=gSheetTransitionGeneration,serial=gDialogPresentationSerial;
    NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
    NSURL *url=dir.length?[NSURL fileURLWithPath:[dir stringByAppendingPathComponent:@"YMcensure.log"]]:nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        @autoreleasepool {
            NSString *report=nil;
            @try { report=YMCLogReportForLocalFile(url); }
            @catch(NSException *exception) { report=nil; }
            dispatch_async(dispatch_get_main_queue(),^{
                gLogShareBusy=NO;
                if(!OpenSheetTargetCurrent(window,root,generation,serial))return;
                if(!report.length){
                    ShowDialog(@"Отчёт недоступен",@"Не удалось безопасно прочитать журнал (лимит 4 МиБ). Исходный журнал остался на устройстве.",nil,@[@"Закрыть"],nil);
                    return;
                }
                // Share only the generated counts, never a URL, original data,
                // or an error containing the path. The system asks the user
                // where to share; nothing is sent automatically.
                UIActivityViewController *vc=[[UIActivityViewController alloc]initWithActivityItems:@[report] applicationActivities:nil];
                vc.popoverPresentationController.sourceView=gSheet;
                [gRoot presentViewController:vc animated:YES completion:nil];
            });
        }
    });
}
- (void)dialogButton:(UIButton *)b {
    // An old scrim can remain during its fade. Never let a late action on
    // that view dismiss a replacement dialog or invoke its handler.
    if(!gDlg || ![b isDescendantOfView:gDlg])return;
    void (^h)(NSInteger) = gDlgHandler; gDlgHandler = nil;
    uint64_t serial=gDialogPresentationSerial;
    DismissDialog();
    if(h){
        BOOL priorDispatching=gDialogActionDispatching;
        uint64_t priorSerial=gDialogActionSerial;
        gDialogActionDispatching=YES;gDialogActionSerial=serial;
        @try { h(b.tag); }
        @finally { gDialogActionDispatching=priorDispatching;gDialogActionSerial=priorSerial; }
    }
}
- (void)blockChanged:(M3Switch *)s { YMCSetBlockAnalytics(s.on); Redraw(); }
- (void)copyTrack:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    NSString *text = YMCNowPlayingShareText();
    if (!text.length) {
        ShowDialog(@"Нет трека", @"Включите песню, чтобы скопировать название и ссылку.", nil, @[@"OK"], nil);
        return;
    }
    UIPasteboard.generalPasteboard.string = text;
    Haptic();
    ShowDialog(@"Трек скопирован", text, nil, @[@"OK"], nil);
}
- (void)selfTest:(UIButton *)sender {
    if(!NSThread.isMainThread||sender.window!=gWindow||![sender isDescendantOfView:gSheet]||
       !OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial))return;
    __weak UIButton *origin=sender;
    __weak YMCWindow *window=gWindow;
    __weak YMCRoot *root=gRoot;
    uint64_t generation=gSheetTransitionGeneration,serial=gDialogPresentationSerial;
    uint64_t intent=++gDeferredResultPresentationIntent;
    Haptic();
    __block BOOL delivered=NO;
    void (^deliver)(NSString *,BOOL)=^(NSString *body,BOOL ok){
        if(!NSThread.isMainThread||delivered)return;
        delivered=YES;
        // The verification itself is unchanged. Do not announce or present
        // its result if the owning sheet or a newer modal intent won.
        if(intent!=gDeferredResultPresentationIntent||
           !OpenSheetTargetCurrent(window,root,generation,serial))return;
        UINotificationFeedbackGenerator *ng = [UINotificationFeedbackGenerator new];
        [ng prepare]; [ng notificationOccurred:ok ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeWarning];
        RememberDialogReturnFocus(origin);
        ShowDialog(@"Проверка работы", body, nil, @[@"Отчёт", @"Закрыть"], ^(NSInteger i) {
            if (i == 0) [[YMCActions shared] shareLog];
        });
    };
#ifdef YMC_GLASS_TESTING
    if(gSelfTestTestDefer){gSelfTestTestDefer(deliver);return;}
#endif
    NSInteger lc = gListCount, subs = gSubstituted;
    BOOL hadListResult=gListDate!=nil,hadListError=gListError!=nil,ph=gPlayerHooked;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *dg = YMCDiagnostics();
        NSMutableArray *L = [NSMutableArray array];
        [L addObject:ListDiagnosticStatusLine(lc,hadListResult,hadListError)];
        NSString *sample = YMCAnyReplacementURL();
        if (sample) {
            NSInteger st = YMCHeadStatus(sample);
            [L addObject:(st >= 200 && st < 400) ? @"✓ Источник оригиналов отвечает"
                                                 : [NSString stringWithFormat:@"✗ Источник оригиналов не отвечает (код %ld)", (long)st]];
        }
        NSInteger api = [dg[@"apiSeen"] integerValue], fi = [dg[@"fileInfoSeen"] integerValue];
        [L addObject:api > 0 ? [NSString stringWithFormat:@"✓ Запросы к API идут через мод: %ld", (long)api]
                             : @"! Пока не было запросов к API. Откройте любую страницу в приложении"];
        if (subs > 0) [L addObject:SubstitutionDiagnosticLine(subs)];
        else if (fi > 0) [L addObject:[NSString stringWithFormat:@"! Запросов звука: %ld, подмен пока нет. Включите трек из списка", (long)fi]];
        else [L addObject:@"! Запросов звука ещё не было. Включите любой трек"];
        [L addObject:ph ? @"✓ Перехват плеера включён" : @"✗ Перехват плеера не включился"];
        [L addObject:[dg[@"keychain"] boolValue] ? @"✓ Вход в аккаунт: связка ключей исправлена" : @"✗ Исправление связки ключей не включилось"];
        [L addObject:CompatibilityStatusLine([dg[@"group"] boolValue],[dg[@"url"] boolValue])];
        NSInteger days = YMCProvisionDaysLeft();
        if (days != NSIntegerMax) [L addObject:days >= 0 ? [NSString stringWithFormat:@"%@ Подпись приложения: осталось %ld дн.", days <= 2 ? @"!" : @"✓", (long)days]
                                                      : @"✗ Подпись приложения истекла, переподпишите его"];
        [L addObject:YMCAppVersionVerified() ? [NSString stringWithFormat:@"✓ Версия приложения %@ проверена", YMCAppVersion()]
                                             : [NSString stringWithFormat:@"! Версия приложения %@ не проверена, что-то может не работать", YMCAppVersion()]];
        BOOL ok = ![[L componentsJoinedByString:@"\n"] containsString:@"✗"];
        dispatch_async(dispatch_get_main_queue(), ^{deliver([L componentsJoinedByString:@"\n"],ok);});
    });
}
- (void)exportLikes:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    ShowDialog(@"«Мне нравится» в файл", @"Мод соберёт ваши лайки с названиями и ссылками на треки. Выберите формат файла.", nil, @[@"CSV", @"JSON", @"Отмена"], ^(NSInteger i) {
        if (i > 1) return;
        YMCExportLikes(i == 1, gRoot, ^(NSString *msg) {
            if (msg) ShowDialog(@"Экспорт не получился", msg, nil, @[@"OK"], nil);
        });
    });
}
- (void)reportCensor:(UIButton *)sender {
    SupersedeDeferredResultPresentation();
    RememberDialogReturnFocus(sender);
    NSString *text = YMCCensorReportText();
    if (!text) {
        ShowDialog(@"Сообщить о цензуре", @"Сначала включите трек, о котором хотите сообщить: название берётся из плеера.", nil, @[@"OK"], nil);
        return;
    }
    NSString *tid = YMCSeenIdForNowPlaying();
    if (tid && YMCReplacementURL(tid)) {
        ShowDialog(@"Трек уже в базе", @"Для этого трека оригинал есть в базе, сообщать не нужно. Если слышите запикивание, проверьте, что подмена включена.", nil, @[@"OK"], nil);
        return;
    }
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[text] applicationActivities:nil];
    vc.popoverPresentationController.sourceView = gRoot.view;
    vc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(gRoot.view.bounds), CGRectGetMidY(gRoot.view.bounds), 1, 1);
    [gRoot presentViewController:vc animated:YES completion:nil];
}

static UITextField *Field(NSString *text, NSString *caption, NSString *placeholder, UIKeyboardType kb) {
    UITextField *tf = [YMCDialogTextField new];
    tf.text = text;
    tf.accessibilityLabel=caption;
    tf.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder attributes:@{NSForegroundColorAttributeName: M3(@"onSurfaceVariant")}];
    tf.font = M3SettingsFont(@"bodyMedium",gRoot.traitCollection); tf.adjustsFontForContentSizeCategory=YES; tf.textColor = M3(@"onSurface");
    tf.backgroundColor = M3(@"surfaceContainerHighest");
    tf.layer.cornerRadius = 12;
    tf.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, 10)]; tf.leftViewMode = UITextFieldViewModeAlways;
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone; tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.keyboardType = kb; tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    [tf.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
    [tf setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return tf;
}

static UIStackView *FieldStack(NSArray<UITextField *> *fields) {
    NSMutableArray *rows=[NSMutableArray new];
    for(UITextField *field in fields){
        UILabel *caption=M3SettingsLabel(@"labelLarge",@"onSurfaceVariant",field.accessibilityLabel?:@"");
        caption.isAccessibilityElement=NO; // the field has the identical stable label
        UIStackView *row=[[UIStackView alloc]initWithArrangedSubviews:@[caption,field]];
        row.axis=UILayoutConstraintAxisVertical;row.spacing=4;
        [rows addObject:row];
    }
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:rows];
    s.axis = UILayoutConstraintAxisVertical; s.spacing = 12;
    return s;
}

- (void)openAura:(UIButton *)sender {
    if (!NSThread.isMainThread || sender.window != gWindow || ![sender isDescendantOfView:gStack] ||
        !OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial) ||
        ![gAuraButtons containsObject:sender] || gAuraPresented) return;
    SupersedeDeferredResultPresentation();
    RememberDialogReturnFocus(sender);
    __weak YMCWindow *window = gWindow;
    __weak YMCRoot *root = gRoot;
    __weak UIButton *origin = sender;
    uint64_t generation = gSheetTransitionGeneration;
    if ([sender.accessibilityIdentifier isEqualToString:@"ymc.menu.soundcloud"]) {
        UITextField *query = Field(@"", @"Запрос для SoundCloud", @"Название или исполнитель", UIKeyboardTypeDefault);
        __block uint64_t serial = 0;
        __block BOOL used = NO;
        ShowDialog(@"Поиск в SoundCloud",
            @"Откроется сайт или приложение SoundCloud. Меню передаст введённый запрос. Название текущего трека не подставляется.",
            FieldStack(@[query]), @[@"Отмена", @"Искать"], ^(NSInteger choice) {
                if (used) return;
                used = YES;
                if (choice != 1 || !gDialogActionDispatching || gDialogActionSerial != serial ||
                    !OpenSheetTargetCurrent(window,root,generation,serial)) return;
                NSString *term = [query.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                NSData *utf8 = term.length <= YMCAuraQueryLimit ? [term dataUsingEncoding:NSUTF8StringEncoding] : nil;
                char link[YMCAuraURLCapacity];
                if (!YMCAuraSearchURL(utf8.bytes, utf8.length, link, sizeof(link))) {
                    ShowDialog(@"Проверь запрос", @"Введи короткий запрос в одну строку.", nil, @[@"OK"], nil);
                    return;
                }
                NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:link]];
                [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
                    if (!success && OpenSheetTargetCurrent(window,root,generation,serial) && origin.window == window)
                        ShowDialog(@"SoundCloud недоступен", @"Не удалось открыть ссылку.", nil, @[@"OK"], nil);
                }];
            });
        serial = gDialogPresentationSerial;
        return;
    }
    gAuraPresented = YES;
    gAuraEmblem.presentationActive = NO;
    void (^done)(void) = ^{
        if (!window || window != gWindow || root != gRoot) return;
        gAuraPresented = NO;
        UpdateAuraAppearance();
        if (generation == gSheetTransitionGeneration && gSheetOpen && !gDlg &&
            UIAccessibilityIsVoiceOverRunning() && VisibleSheetFocus(origin))
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, origin);
    };
    YMCOpenCoverSettings(gRoot, done);
}

- (void)lyricsSource:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    NSString *preset=YMCLyricsPreset();
    NSString *current=[preset isEqual:@"auto"]?@"Авто · LRCLIB":([preset isEqual:@"custom"]?@"Свой источник":@"Только Яндекс и локальные");
    ShowDialog(@"Источник текстов",[NSString stringWithFormat:@"Сейчас: %@. Авто использует LRCLIB для синхронных текстов, если штатных нет. Сервис получает название, исполнителя, альбом и длительность; видит IP. Аккаунт, токены и аудио не передаются. Свои тексты и импорт сохраняются.",current],nil,@[@"Закрыть",@"Авто · LRCLIB",@"Только Яндекс",@"Свой URL"],^(NSInteger i){
        if(i==1||i==2){
            YMCSetLyricsPreset(i==1?@"auto":@"off");
            ShowDialog(@"Сохранено",i==1?@"Автоматический источник LRCLIB включён. Ничего вводить не нужно.":@"Внешний источник выключен; локальные и штатные тексты сохранены.",nil,@[@"OK"],nil);
        }else if(i==3)[self customLyricsSource];
    });
}
- (void)customLyricsSource {
    UITextField *source = Field(YMCLyricsCustomURL(), @"HTTPS-источник", @"https://.../{id}.json", UIKeyboardTypeURL);
    ShowDialog(@"Источник текстов", @"Укажите HTTPS-источник, которым вам разрешено пользоваться. Используйте {id} для ID трека или {title}, {artist}, {duration_ms} для поиска по названию, исполнителю и длительности. Сервер видит запрос и IP-адрес, с которого он пришёл. Чтобы отключить источник, оставьте поле пустым.", FieldStack(@[source]), @[@"Отмена", @"Сохранить"], ^(NSInteger i) {
        if(i!=1)return;
        if(!YMCSetLyricsSource(source.text)){
            ShowDialog(@"Неверный адрес",@"HTTPS: один {id} или все три поля {title}, {artist}, {duration_ms}. Например https://example.com/lyrics?title={title}&artist={artist}&duration={duration_ms}.",nil,@[@"OK"],nil);return;
        }
        ShowDialog(@"Сохранено",YMCLyricsSource().length?@"Источник используется после локальной базы и Яндекса. Если штатная кнопка скрыта, нажмите «Найти текст».":@"Внешний источник выключен.",nil,@[@"OK"],nil);
    });
}

- (void)importLyricsDatabase:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    if(YMCImportBusy(gLyricsImport))return;
    NSInteger count=YMCImportedLyricsCount();
    NSString *status=count>=0?[NSString stringWithFormat:@"Сейчас записей: %ld. ",(long)count]:@"Текущая импортированная база недоступна. ";
    NSString *message=[status stringByAppendingString:@"Выберите JSON (версия 1, до 10 000 треков и 25 МБ). Новая база заменит только предыдущий импорт; тексты, добавленные вручную, сохранятся. Используйте данные, на которые у вас есть права."];
    ShowDialog(@"Импорт базы текстов",message,nil,@[@"Отмена",@"Выбрать"],^(NSInteger i){
        if(i!=1||gRoot.presentedViewController||YMCImportBusy(gLyricsImport))return;
        uint64_t token=YMCImportBegin(&gLyricsImport);
        if(!token)return;
        self.lyricsPickerToken=token;self.lyricsPickerCancelPendingToken=0;gLyricsImportMessage=nil;
        self.lyricsPickerOwnerWindow=gWindow;
        Redraw();
        for(UIWindow *w in gWindow.windowScene.windows)if(w.isKeyWindow&&w!=gWindow){self.lyricsPickerPreviousWindow=w;break;}
        [gWindow makeKeyWindow];
        UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
        picker.allowsMultipleSelection=NO;picker.delegate=self;
        self.lyricsPickerController=picker;
        [gRoot presentViewController:picker animated:YES completion:nil];
    });
}

- (void)restoreLyricsPickerWindow {
    UIWindow *previous=self.lyricsPickerPreviousWindow;
    UIWindow *owner=self.lyricsPickerOwnerWindow;
    self.lyricsPickerPreviousWindow=nil;self.lyricsPickerOwnerWindow=nil;
    // Restore only the actual owner that made the overlay key, and only
    // while that owner is still current/key in the same connected scene.
    // Never steal focus from another window or resurrect a detached scene.
    UIWindowScene *scene=owner.windowScene;
    if(owner&&owner==gWindow&&owner.isKeyWindow&&previous.windowScene==scene&&IsConnectedOverlayScene(scene))
        [previous makeKeyWindow];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    if(controller!=self.lyricsPickerController)return;
    uint64_t token=self.lyricsPickerToken;
    if(gLyricsImport.phase!=YMCImportChoosing||gLyricsImport.generation!=token)return;
    // UIKit has accepted cancellation. Keep ownership of the short
    // dismissal/key-restoration interval even though the picker ref is nil.
    self.lyricsPickerCancelPendingToken=token;
    self.lyricsPickerController=nil;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(self.lyricsPickerCancelPendingToken!=token)return;
        self.lyricsPickerCancelPendingToken=0;
        if(!YMCImportCancel(&gLyricsImport,token))return;
        self.lyricsPickerToken=0;
        [self restoreLyricsPickerWindow];gLyricsImportMessage=nil;Redraw();
    });
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if(controller!=self.lyricsPickerController)return;
    NSURL *url=urls.firstObject;
    if(!url){[self documentPickerWasCancelled:controller];return;}
    uint64_t token=self.lyricsPickerToken;
    self.lyricsPickerController=nil;
    if(!YMCImportPicked(&gLyricsImport,token))return;
    Redraw();
    // Restore the host's key window after the picker closes, independently of
    // potentially slow file coordination. The busy guard stays until completion.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(gLyricsImport.generation==token)[self restoreLyricsPickerWindow];
    });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        BOOL scoped=[url startAccessingSecurityScopedResource];__block NSInteger count=-1;
        __block NSString *failure=@"Не удалось открыть выбранный файл.";
        @try {
            NSFileCoordinator *coordinator=[[NSFileCoordinator alloc]initWithFilePresenter:nil];
            [coordinator coordinateReadingItemAtURL:url options:0 error:nil byAccessor:^(NSURL *file){
                NSNumber *size=nil,*regular=nil;
                if(!file.isFileURL||![file getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil]||!regular.boolValue){
                    failure=@"Выберите обычный локальный JSON-файл.";return;
                }
                if(![file getResourceValue:&size forKey:NSURLFileSizeKey error:nil]||!size){failure=@"Не удалось узнать размер файла.";return;}
                if(size.unsignedLongLongValue>25ULL*1024*1024){failure=@"Файл больше 25 МБ.";return;}
                NSData *data=[NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
                if(!data.length){failure=@"Файл пуст или недоступен для чтения.";return;}
                if(data.length>25ULL*1024*1024){failure=@"Файл больше 25 МБ.";return;}
                count=YMCImportLyricsDatabaseData(data);
                if(count<0)failure=@"JSON не соответствует формату базы или не удалось сохранить файл.";
            }];
        } @catch(NSException *exception) {
            count=-1;failure=@"Не удалось обработать выбранный файл.";
        } @finally {if(scoped)[url stopAccessingSecurityScopedResource];}
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            if(!YMCImportFinish(&gLyricsImport,token,count>=0))return;
            [self restoreLyricsPickerWindow];
            gLyricsImportMessage=count>=0?[NSString stringWithFormat:@"База импортирована · %ld записей. Переключите трек или обновите страницу.",(long)count]:
                [NSString stringWithFormat:@"Импорт не удался. %@ Старая база и ручные тексты не изменены.",failure];
            Redraw();
            // Do not steal focus or replace a dialog if the user moved on.
            UIView *focus=UnderlyingFocusTarget();
            if(focus&&gSheetOpen&&UIAccessibilityIsVoiceOverRunning())
                UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,gLyricsImportMessage);
        });
    });
}

- (void)closeLyricsPreview { [gRoot dismissViewControllerAnimated:YES completion:nil]; }

- (void)showLyricsEntry:(NSDictionary *)entry track:(NSString *)track {
    NSString *body = [entry[@"plain"] length] ? entry[@"plain"] : entry[@"synced"];
    UIViewController *vc = [UIViewController new];
    vc.title = @"Текст трека";
    vc.view.backgroundColor = M3(@"surface");
    UITextView *view = [UITextView new];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    view.editable = NO; view.selectable = YES;
    view.font = M3Font(@"bodyLarge"); view.textColor = M3(@"onSurface");
    view.backgroundColor = UIColor.clearColor;
    view.text = body;
    view.textContainerInset = UIEdgeInsetsMake(16, 16, 16, 16);
    [vc.view addSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [view.leadingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.leadingAnchor],
        [view.trailingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor],
        [view.topAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.topAnchor],
        [view.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor]
    ]];
    vc.navigationItem.prompt = ValidLyricsID(track)?[NSString stringWithFormat:@"ID %@",track]:@"Текущий трек";
    vc.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closeLyricsPreview)];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [gRoot presentViewController:nav animated:YES completion:nil];
}

- (void)findLyrics:(UIButton *)sender {
    if(!NSThread.isMainThread)return;
    RememberDialogReturnFocus(sender);
    NSDictionary *now=YMCNowLyricsOriginalInfo();
    NSString *title=[now[MPMediaItemPropertyTitle] isKindOfClass:NSString.class]?now[MPMediaItemPropertyTitle]:nil;
    NSString *artist=[now[MPMediaItemPropertyArtist] isKindOfClass:NSString.class]?now[MPMediaItemPropertyArtist]:nil;
    NSString *album=[now[MPMediaItemPropertyAlbumTitle] isKindOfClass:NSString.class]?now[MPMediaItemPropertyAlbumTitle]:nil;
    double seconds=[now[MPMediaItemPropertyPlaybackDuration] isKindOfClass:NSNumber.class]?[now[MPMediaItemPropertyPlaybackDuration] doubleValue]:0;
    BOOL automatic=title.length&&artist.length&&isfinite(seconds)&&seconds>=1&&seconds<=86400;
#ifdef YMC_GLASS_TESTING
    if(gLyricsSearchTestDefer)automatic=NO; // preserve existing isolated deferred-dialog fixture
#endif
    if(automatic){
        if(!gSheetOpen||gDlg||sender.window!=gWindow)return;
        NSInteger duration=(NSInteger)llround(seconds*1000);
        __weak YMCWindow *window=gWindow;__weak YMCRoot *root=gRoot;
        uint64_t generation=gSheetTransitionGeneration,serial=gDialogPresentationSerial,intent=++gDeferredResultPresentationIntent;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            NSString *track=YMCSeenIdForMetadata(title,artist,duration);
            NSDictionary *entry=track?YMCUserLyrics(track):nil;
            if(!entry&&YMCLRCLIBEnabled())entry=YMCLRCLIBLookup(title,artist,album,duration);
            if(!entry&&track&&!YMCLRCLIBEnabled())entry=YMCSourceLyrics(track);
            dispatch_async(dispatch_get_main_queue(),^{
                NSDictionary *current=YMCNowLyricsOriginalInfo();
                if(intent!=gDeferredResultPresentationIntent||!OpenSheetTargetCurrent(window,root,generation,serial)||
                    ![current[MPMediaItemPropertyTitle] isEqual:title]||![current[MPMediaItemPropertyArtist] isEqual:artist]||
                    ![current[MPMediaItemPropertyPlaybackDuration] isEqual:now[MPMediaItemPropertyPlaybackDuration]]||
                    !((![current[MPMediaItemPropertyAlbumTitle] isKindOfClass:NSString.class]&&!album)||[current[MPMediaItemPropertyAlbumTitle] isEqual:album]))return;
                if(entry)[self showLyricsEntry:entry track:track];
                else ShowDialog(@"Текст не найден",@"Для этой версии не найден синхронный текст. Проверьте автоматический источник в настройках.",nil,@[@"OK"],nil);
            });
        });
        return;
    }
    UITextField *identifier = Field(YMCSeenIdForNowPlaying() ?: gCurrentTid, @"ID трека", @"ID трека из ссылки", UIKeyboardTypeNumberPad);
    __weak YMCWindow *window=gWindow;
    __weak YMCRoot *root=gRoot;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(@"Найти текст", @"Проверяет ручной текст, импортированную базу и подключённый источник. Работает даже если штатная кнопка скрыта.", FieldStack(@[identifier]), @[@"Отмена", @"Найти"], ^(NSInteger i) {
        if(!NSThread.isMainThread||consumed)return;
        consumed=YES;
        if(i!=1||!gDialogActionDispatching||gDialogActionSerial!=serial||
           !OpenSheetTargetCurrent(window,root,generation,serial))return;
        NSString *track = [[identifier.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] copy];
        uint64_t resultSerial=serial,intent=++gDeferredResultPresentationIntent;
        __block BOOL delivered=NO;
        void (^deliver)(NSDictionary *)=^(NSDictionary *entry){
            if(!NSThread.isMainThread||delivered)return;
            delivered=YES;
            // Never replace a subsequent dialog, even if it has since closed,
            // or present on a retired/dismissed sheet. The source lookup itself
            // is unchanged; this is ownership of its one deferred UI result.
            if(intent!=gDeferredResultPresentationIntent||
               !OpenSheetTargetCurrent(window,root,generation,resultSerial))return;
            if (entry) [self showLyricsEntry:entry track:track];
            else ShowDialog(@"Текст не найден", YMCLyricsSource().length ? @"Проверьте ID и доступность подключённой базы." : @"Импортируйте свою базу, подключите источник или добавьте текст вручную.", nil, @[@"OK"], nil);
        };
#ifdef YMC_GLASS_TESTING
        if(gLyricsSearchTestDefer){gLyricsSearchTestDefer(track,deliver);return;}
#endif
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSDictionary *entry = YMCUserLyrics(track) ?: YMCSourceLyrics(track);
            dispatch_async(dispatch_get_main_queue(), ^{deliver(entry);});
        });
    });
    serial=gDialogPresentationSerial;
}

- (void)ownLyrics:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    NSString *tid = YMCSeenIdForNowPlaying();
    if (!tid.length) tid = gCurrentTid;
    UITextField *identifier = Field(tid, @"ID трека", @"ID трека из ссылки", UIKeyboardTypeNumberPad);
    ShowDialog(@"Свои тексты", @"Вставьте из буфера обмена обычный текст или LRC для точного ID. Затем проверьте ID и подтвердите сохранение.", FieldStack(@[identifier]), @[@"Отмена", @"Удалить", @"Вставить"], ^(NSInteger i) {
        if(i!=1&&i!=2)return;
        // Refuse an invalid ID before opening a second dialog or accessing
        // the pasteboard. Cancel never reads the pasteboard or writes text.
        NSString *track=OwnLyricsValidID(identifier.text);
        if(!track){OwnLyricsInvalidID();return;}
        if(i==1){ConfirmOwnLyricsDelete(track);return;}
        ConfirmOwnLyricsSave(track,UIPasteboard.generalPasteboard.string);
    });
}

- (void)listSource:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    BOOL standard=[YMCListURL() isEqual:YMCDefaultListURL()]&&!YMCExtraListURL().length;
    ShowDialog(@"Источники списка",standard?@"Стандартный источник проекта уже выбран автоматически. Ручной адрес не нужен.":@"Сейчас используется собственный список. Можно вернуться к стандартному источнику проекта; это отменит только собственные URL списка.",nil,@[@"Закрыть",@"Стандартный",@"Свой список"],^(NSInteger i){
        if(i==1){YMCSetListURL(nil);YMCSetExtraListURL(nil);if(gRefresh)gRefresh();}
        else if(i==2)[self customListSource];
    });
}
- (void)customListSource {
    UITextField *main = Field(YMCListURL(), @"Основной список", @"https://…", UIKeyboardTypeURL);
    UITextField *extra = Field(YMCExtraListURL(), @"Дополнительный список (необязательно)", @"https://…", UIKeyboardTypeURL);
    ShowDialog(@"Источники списка", @"Основной заменяет стандартный. Дополнительный добавляется к нему: удобно для своей базы замен в таком же формате.", FieldStack(@[main, extra]), @[@"Отмена", @"Сбросить", @"Сохранить"], ^(NSInteger i) {
        if (i == 1) { YMCSetListURL(nil); YMCSetExtraListURL(nil); if (gRefresh) gRefresh(); return; }
        if (i != 2) return;
        NSString *m = [main.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *e = [extra.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if ((m.length && ![m hasPrefix:@"https://"]) || (e.length && ![e hasPrefix:@"https://"])) {
            ShowDialog(@"Неверный адрес", @"Адреса должны начинаться с https://", nil, @[@"OK"], nil);
            return;
        }
        YMCSetListURL(m); YMCSetExtraListURL(e);
        if (gRefresh) gRefresh();
    });
}
- (void)userSubs:(UIButton *)sender {
    RememberDialogReturnFocus(sender);
    NSString *tid = YMCSeenIdForNowPlaying();
    UITextField *idf = Field(tid ?: @"", @"ID трека", @"Число из ссылки на трек", UIKeyboardTypeNumberPad);
    UITextField *urlf = Field(@"", @"Ссылка на оригинал", @"https://…/файл.mp3", UIKeyboardTypeURL);
    NSString *body = [NSString stringWithFormat:@"Своих подмен: %ld. Для играющего трека ID подставлен сам. Используйте свой файл, который вы вправе использовать (прямая HTTPS-ссылка на mp3, m4a или flac). Если ID уже сохранён, потребуется подтверждение замены.%@",
                      (long)YMCUserSubsCount(), tid ? @"" : @" Включите трек, чтобы ID подставился."];
    __weak YMCWindow *window=gWindow;
    uint64_t generation=gSheetTransitionGeneration;
    __block uint64_t serial=0;
    __block BOOL consumed=NO;
    ShowDialog(@"Свои подмены",body,FieldStack(@[idf,urlf]),@[@"Закрыть",@"Очистить",@"Добавить"],^(NSInteger choice){
        if(consumed)return;
        consumed=YES;
        if(!OwnSubActionCurrent(window,generation,serial))return;
        if(choice==1){ConfirmOwnSubsClear();return;}
        if(choice==2)BeginOwnSubSave(idf.text,urlf.text);
    });
    serial=gDialogPresentationSerial;
}
- (void)pillTap {
    // спрятанную у края плашку первое нажатие выдвигает, второе открывает панель
    if ([[NSUserDefaults standardUserDefaults] integerForKey:kDockKey] != 0 && !gPillExpanded) {
        Haptic();
        SetPillExpanded(YES);
        return;
    }
    SetSheetOpen(!gSheetOpen);
}
- (void)pan:(UIPanGestureRecognizer *)g {
    static CGPoint net; // recognizer translation is consumed incrementally below
    if(g.view!=gPill)return; // late gesture callbacks from a retired overlay
    if (g.state == UIGestureRecognizerStateBegan) {
        net=CGPointZero;
        gPillDragging = YES;
        CancelPillCollapse();
    }
    if (g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
        gPillDragging = NO;
        LayoutPill();
        if (gPillExpanded) SchedulePillCollapse();
        return;
    }
    CGRect bounds = gRoot.view.bounds;
    UIEdgeInsets si = gRoot.view.safeAreaInsets;
    YMCCapsuleArea area = YMCCapsuleAvailableArea(bounds.size.width, bounds.size.height, si.left, si.right, si.top, si.bottom);
    CGPoint t = [g translationInView:gRoot.view];
    net.x+=t.x; net.y+=t.y;
    [g setTranslation:CGPointZero inView:gRoot.view];
    CGRect f = gPillHost.frame;
    YMCCapsulePoint p = YMCCapsulePlace(area, f.size.width, f.size.height, f.origin.x+t.x, f.origin.y+t.y, 0);
    f.origin = CGPointMake(p.x,p.y);
    SetPillFrame(f);
    if (g.state == UIGestureRecognizerStateEnded) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        NSInteger dock = YMCCapsuleDockAfterDrag(area, f.size.width, f.origin.x,
            (int)[ud integerForKey:kDockKey],net.x,net.y);
        [ud setInteger:dock forKey:kDockKey];
        if (bounds.size.width > 0 && bounds.size.height > 0)
            [ud setObject:@[@(f.origin.x / bounds.size.width), @(f.origin.y / bounds.size.height)] forKey:kPosKey];
        gPillDragging = NO;
        gPillExpanded = NO;
        CancelPillCollapse();
        if (UIAccessibilityIsReduceMotionEnabled()) LayoutPill();
        else [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{ LayoutPill(); } completion:nil];
        if (dock != 0) Haptic();
    }
}
@end

// строка настройки: заголовок, пояснение и переключатель справа
static UIStackView *SwitchRow(NSString *headline, NSString *supporting, M3Switch *sw) {
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[M3SettingsLabel(@"bodyLarge", @"onSurface", headline), M3SettingsLabel(@"bodyMedium", @"onSurfaceVariant", supporting)]];
    text.axis = UILayoutConstraintAxisVertical; text.spacing = 2;
    [sw setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [sw setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[text, sw]];
    row.axis = UILayoutConstraintAxisHorizontal; row.alignment = UIStackViewAlignmentCenter; row.spacing = 16;
    row.layoutMargins = UIEdgeInsetsMake(10, 0, 10, 0); row.layoutMarginsRelativeArrangement = YES;
    [sw.widthAnchor constraintEqualToConstant:52].active = YES;
    [sw.heightAnchor constraintEqualToConstant:44].active = YES;
    sw.accessibilityLabel = headline;
    sw.accessibilityHint = supporting;
    text.accessibilityElementsHidden = YES;
    [text addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:sw action:@selector(toggleFromLabel)]];
    return row;
}

static UIView *CardWith(UIView *content, UIEdgeInsets in, CGFloat radius) {
    UIView *card = [UIView new];
    card.layer.cornerRadius = radius;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:content];
    [NSLayoutConstraint activateConstraints:@[
        [content.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:in.left],
        [content.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-in.right],
        [content.topAnchor constraintEqualToAnchor:card.topAnchor constant:in.top],
        [content.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-in.bottom],
    ]];
    return card;
}


static UIView *HairlineDivider(void) {
    UIView *d = [UIView new];
    d.backgroundColor = M3(@"outlineVariant");
    [d.heightAnchor constraintEqualToConstant:1].active = YES;
    return d;
}

// Группа строк в одной стеклянной карточке — секция современных настроек, а не ряд виджетов на голом фоне.
static UIView *GlassGroup(NSArray<UIView *> *rows) {
    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:rows];
    inner.axis = UILayoutConstraintAxisVertical; inner.spacing = 10;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    UIVisualEffectView *card = M3GlassGroup(26);
    [card.contentView addSubview:inner];
    UIEdgeInsets in = UIEdgeInsetsMake(14, 18, 14, 18);
    [NSLayoutConstraint activateConstraints:@[
        [inner.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:in.left],
        [inner.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-in.right],
        [inner.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:in.top],
        [inner.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-in.bottom],
    ]];
    return card;
}

static UIStackView *Pair(UIView *a, UIView *b) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:@[a, b]];
    s.axis = UILayoutConstraintAxisHorizontal; s.distribution = UIStackViewDistributionFillEqually; s.spacing = 8;
    return s;
}

static UIStackView *ChipRow(NSArray<NSString *> *titles, NSArray<NSNumber *> *tags, SEL action, NSMutableArray<M3Chip *> *out) {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal; row.distribution = UIStackViewDistributionFillEqually; row.spacing = 6;
    for (NSUInteger i = 0; i < titles.count; i++) {
        M3Chip *c = [M3Chip chip:titles[i] style:M3ChipFilter];
        c.noCheck = YES;
        c.tag = tags[i].integerValue;
        c.userInteractionEnabled = YES;
        [c addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:[YMCActions shared] action:action]];
        [c.heightAnchor constraintEqualToConstant:36].active = YES;
        [row addArrangedSubview:c];
        [out addObject:c];
    }
    return row;
}

static NSString *StatusBuildChipText(NSString *sha){
    if(!sha.length||[sha isEqualToString:@"unknown"])return @"Сборка мода: не указана";
    return [NSString stringWithFormat:@"Сборка мода: %@",sha];
}
static BOOL StatusHostVersionKnown(NSString *version){
    return version.length&&![version isEqualToString:@"?"];
}
static NSString *StatusHostVersionChipText(NSString *version,BOOL verified){
    if(!StatusHostVersionKnown(version))return @"Яндекс Музыка: версия не указана · не проверена";
    return [NSString stringWithFormat:@"Яндекс Музыка %@ · версия %@",version,verified?@"проверена":@"не проверена"];
}
static BOOL UpdateExtrasUI(void) {
    if(!gInfoRow)return NO;
    // Explicit redraws also consume pending extras state. A timer that wakes
    // later can therefore skip work if no newer notification has arrived.
    gExtrasDirty=NO;
    BOOL changed=NO;
    BOOL blockAnalytics=YMCBlockAnalytics();
    if(gSwBlock.on!=blockAnalytics){[gSwBlock setOn:blockAnalytics animated:YES];changed=YES;}
    // Existing process-lifetime count only: blocked attempts may include
    // retries. No per-family attribution, host or payload inspection.
    NSInteger blocked=YMCBlockedCount();
    NSString *total=[NSString stringWithFormat:@"За этот запуск · заблокировано попыток: %ld",(long)blocked];
    if(![gAnalyticsCountLabel.text isEqualToString:total]){gAnalyticsCountLabel.text=total;changed=YES;}

    // сведения: сборка, подпись, версия
#ifndef YMC_BUILD_SHA
#define YMC_BUILD_SHA "unknown"
#endif
    NSMutableArray *specs = [NSMutableArray array];
    [specs addObject:@[StatusBuildChipText([NSString stringWithUTF8String:YMC_BUILD_SHA]), @(M3ChipNeutral)]];
    NSInteger days = YMCProvisionDaysLeft();
    if (days != NSIntegerMax) {
        if (days < 0) [specs addObject:@[@"Подпись истекла", @(M3ChipError)]];
        else [specs addObject:@[[NSString stringWithFormat:@"Подпись: %ld дн.", (long)days], @(days <= 1 ? M3ChipError : (days <= 3 ? M3ChipNeutral : M3ChipGood))]];
    }
    NSString *hostVersion=YMCAppVersion();
    BOOL verified=StatusHostVersionKnown(hostVersion)&&YMCAppVersionVerified();
    [specs addObject:@[StatusHostVersionChipText(hostVersion,verified), @(verified?M3ChipGood:M3ChipError)]];
    NSMutableString *sig = [NSMutableString string];
    for (NSArray *s in specs) [sig appendFormat:@"%@|%@;", s[0], s[1]];
    if([sig isEqualToString:gInfoSig])return changed;
    gInfoSig=[sig copy];
    for (UIView *v in gInfoRow.arrangedSubviews) { [gInfoRow removeArrangedSubview:v]; [v removeFromSuperview]; }
    for (NSArray *s in specs) {
        M3Chip *chip=[M3Chip chip:s[0] style:(M3ChipStyle)[s[1] integerValue]];
        // Status facts are one noninteractive accessibility element each.
        // The visual label remains but its duplicate descendant is hidden.
        chip.isAccessibilityElement=YES;
        chip.accessibilityLabel=s[0];
        chip.accessibilityTraits=UIAccessibilityTraitStaticText;
        chip.accessibilityElementsHidden=YES;
        [gInfoRow addArrangedSubview:chip];
    }
    gInfoFill = [UIView new];
    [gInfoFill setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [gInfoRow addArrangedSubview:gInfoFill];
    return YES;
}

// Rebuilding a detached overlay is not a process restart. Retire only
// the old view hierarchy/transient presentation state; leave saved settings,
// list/analytics state and any in-flight import token/result intact.
static BOOL IsConnectedOverlayScene(UIWindowScene *scene) {
    return scene&&scene.activationState!=UISceneActivationStateUnattached&&
           [UIApplication.sharedApplication.connectedScenes containsObject:scene];
}

// A detached file chooser may disappear without its cancellation delegate.
// Reconcile only Choosing; a Reading generation already owns its work and
// must complete normally. A still-attached UIKit presentation is left alone.
static BOOL ReconcileOrphanedChoosingImport(void) {
    if(gLyricsImport.phase!=YMCImportChoosing)return NO;
    YMCActions *actions=[YMCActions shared];
    if(actions.lyricsPickerCancelPendingToken==gLyricsImport.generation)return NO;
    UIDocumentPickerViewController *picker=actions.lyricsPickerController;
    UIWindowScene *pickerScene=picker.viewIfLoaded.window.windowScene;
    UIWindowScene *presenterScene=picker.presentingViewController.viewIfLoaded.window.windowScene;
    if(IsConnectedOverlayScene(pickerScene)||IsConnectedOverlayScene(presenterScene))return NO;
    uint64_t generation=gLyricsImport.generation;
    if(!YMCImportCancel(&gLyricsImport,generation))return NO;
    // Do not dismiss the controller or restore a detached window. Any late
    // delegate callback for the old chooser is no longer an accepted owner.
    actions.lyricsPickerController=nil;
    actions.lyricsPickerToken=0;
    actions.lyricsPickerCancelPendingToken=0;
    [actions restoreLyricsPickerWindow];
    gLyricsImportMessage=nil;
    return YES;
}

// One bounded follow-up after a rebuild lets UIKit finish an interrupted
// presentation transition. Subsequent scene activations/opening the sheet
// reconcile event-driven; a valid attached chooser is never polled.
static uint64_t gRebuiltChooserCheckGeneration;
static void StartRebuiltChooserCheck(void) {
    if(gLyricsImport.phase!=YMCImportChoosing||!gLyricsImport.generation||
       gRebuiltChooserCheckGeneration==gLyricsImport.generation)return;
    uint64_t generation=gLyricsImport.generation;
    gRebuiltChooserCheckGeneration=generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,600*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(gRebuiltChooserCheckGeneration!=generation)return;
        gRebuiltChooserCheckGeneration=0;
        if(gLyricsImport.phase==YMCImportChoosing&&gLyricsImport.generation==generation&&ReconcileOrphanedChoosingImport())Redraw();
    });
}

static void ResetOverlayForRebuild(void) {
    ++gSheetTransitionGeneration;
    gDialogReturnFocus=nil;gDialogReturnWindow=nil;gDialogReturnGeneration=0;
    gSheetTransitionPending=NO;gSheetOpen=NO;
    YMCWindow *oldWindow=gWindow;
    YMCRoot *oldRoot=gRoot;
    if(!oldWindow)return;
    ReconcileOrphanedChoosingImport();
    oldRoot.onLayout=nil;oldRoot.onEscape=nil;
    for(UIGestureRecognizer *gesture in [gSheet.contentView.gestureRecognizers copy]){
        if(![gesture isKindOfClass:YMCSheetFlick.class]) continue;
        gesture.enabled=NO; [gSheet.contentView removeGestureRecognizer:gesture];
    }
    gPillHost.onActivate=nil;
    for(UIGestureRecognizer *gesture in [gPill.gestureRecognizers copy])[gPill removeGestureRecognizer:gesture];
    for(UIGestureRecognizer *gesture in [gScrim.gestureRecognizers copy])[gScrim removeGestureRecognizer:gesture];
    CancelPillCollapse();
    gPillDragging=NO;gPillExpanded=NO;

    // A custom dialog belongs to the outgoing window. Drop its callback
    // rather than invoking it or restoring an obsolete scene's key window.
    UIView *oldDialog=gDlg;
    gDlg=nil;gDlgField=nil;gDlgHandler=nil;gPrevKey=nil;
    oldDialog.userInteractionEnabled=NO;
    oldDialog.accessibilityElementsHidden=YES;
    [oldDialog endEditing:YES];[oldDialog removeFromSuperview];

    // Clear references before the new root can perform its initial layout.
    // Keep process-lifetime extras dirty/scheduled state; its one observer
    // continues to service the new hierarchy.
    gWindow=nil;gRoot=nil;gPillHost=nil;gPill=nil;gDot=nil;gPillLabel=nil;gBadge=nil;
    gPillBrand=nil;gPillStateSymbol=nil;gPillStateSymbolName=nil;
    gScrim=nil;gSheet=nil;gStatusCard=nil;gSheetChrome=nil;gSheetCloseButton=nil;gSheetStackTop=nil;gScroll=nil;gStack=nil;gMenuTabs=nil;gMenuSections=nil;
    gStatusTitle=nil;gStatusSub=nil;gSheetTitle=nil;gRefreshNotice=nil;
    gAnalyticsCountLabel=nil;gAnalyticsScopeLabel=nil;
    gPanelTransparencyHint=nil;gPanelTransparencyTitle=nil;gPanelTransparencyValue=nil;
    gPanelTransparencyHeader=nil;gPanelTransparencySlider=nil;
    gSwMain=nil;gSwRevive=nil;gSwMarks=nil;gSwBlock=nil;gSwGlass=nil;gSwNowLyrics=nil;
    gInfoRow=nil;gInfoFill=nil;gInfoSig=nil;
    gSettingsButtons=nil;gSettingsPairs=nil;gSettingsSwitchRows=nil;
    gAuraEmblem.presentationActive=NO;
    gAuraEmblem=nil;gAuraButtons=nil;gAuraPresented=NO;
    if(gAuraObserver) [NSNotificationCenter.defaultCenter removeObserver:gAuraObserver];
    gAuraObserver=nil;
    gSettingsAuthor=nil;gSettingsChannel=nil;gLyricsImportButton=nil;gLyricsImportStatus=nil;

    // Do not dismiss or explicitly tear down a native presentation (such
    // as a document picker); UIKit owns its scene lifecycle and any import
    // completion remains associated with its existing generation.
    if(!oldRoot.presentedViewController){
        oldWindow.hidden=YES;
        oldWindow.rootViewController=nil;
        oldWindow.windowScene=nil;
    }
}

static void BuildUI(UIWindowScene *scene) {
    ResetOverlayForRebuild();
    gWindow = [[YMCWindow alloc] initWithWindowScene:scene];
    gWindow.windowLevel = UIWindowLevelAlert + 100;
    gWindow.backgroundColor = UIColor.clearColor;
    gRoot = [YMCRoot new];
    gRoot.view.backgroundColor = UIColor.clearColor;
    gRoot.onLayout = ^{ Redraw(); };
    gRoot.onEscape = ^BOOL{ if(gDlg){DismissDialog();return YES;} if(!gSheetOpen)return NO; SetSheetOpen(NO); return YES; };
    gWindow.rootViewController = gRoot;
    gWindow.hidden = NO;
    YMCActions *act = [YMCActions shared];

    // плашка статуса: жидкое стекло, парит поверх приложения (уровень 3)
    gPillHost = [YMCPillHost new];
    gPillHost.isAccessibilityElement = YES;
    gPillHost.accessibilityLabel = @"Меню YMcensure";
    gPillHost.accessibilityTraits = UIAccessibilityTraitButton;
    gPillHost.onActivate = ^{ [act pillTap]; };
    gPillHost.backgroundColor = UIColor.clearColor;
    M3Elevate(gPillHost, 3);  // тень снаружи, blur и блик внутри маски капсулы
    gPill = M3GlassCapsule();
    gPill.accessibilityElementsHidden = YES;
    [gPillHost addSubview:gPill];
    gDot = [UIView new]; gDot.layer.cornerRadius = 5;
    gPillStateSymbol=[UIImageView new];gPillStateSymbol.contentMode=UIViewContentModeScaleAspectFit;
    gPillStateSymbol.tintColor=M3(@"surface");gPillStateSymbol.userInteractionEnabled=NO;
    gPillStateSymbol.isAccessibilityElement=NO;gPillStateSymbol.accessibilityElementsHidden=YES;
    gPillStateSymbol.hidden=YES;[gDot addSubview:gPillStateSymbol];
    gPillBrand=[UILabel new];gPillBrand.text=@"YMC";gPillBrand.textAlignment=NSTextAlignmentCenter;
    gPillBrand.textColor=M3(@"onSurface");gPillBrand.numberOfLines=1;
    gPillBrand.isAccessibilityElement=NO;gPillBrand.userInteractionEnabled=NO;gPillBrand.hidden=YES;
    gPillLabel = [UILabel new]; gPillLabel.lineBreakMode = NSLineBreakByTruncatingTail; gPillLabel.font = M3Font(@"labelLarge"); gPillLabel.textColor = M3(@"onSurface");
    gBadge = [M3Chip chip:@"✓ оригинал" style:M3ChipBadge]; gBadge.hidden = YES;
    for (UIView *v in @[gDot, gPillBrand, gPillLabel, gBadge]) [gPill.contentView addSubview:v];
    [gRoot.view addSubview:gPillHost];
    [gPill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:act action:@selector(pillTap)]];
    [gPill addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:act action:@selector(pan:)]];

    // затемнение и нижний лист
    gScrim = [UIView new];
    CGFloat scrimOpacity=.42;
    if(@available(iOS 26.0,*))scrimOpacity=.30;
    gScrim.backgroundColor=[UIColor colorWithWhite:0 alpha:scrimOpacity]; gScrim.hidden=YES;
    [gScrim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:act action:@selector(closePanel)]];
    [gRoot.view addSubview:gScrim];

    gSheet = M3GlassSheet(34);
    gSheet.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    gSheet.hidden = YES;
    gScroll = [UIScrollView new]; gScroll.showsVerticalScrollIndicator = YES;
    gScroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [gSheet.contentView addSubview:gScroll];
    [gSheet.contentView addGestureRecognizer:[YMCSheetFlick new]];
    [gRoot.view addSubview:gSheet];

    // A clear pinned strip uses the sheet's existing material. No duplicate
    // close action, scroll overlay, or extra layer of glass.
    gSheetChrome=[UIView new]; gSheetChrome.backgroundColor=UIColor.clearColor;
    [gSheet.contentView addSubview:gSheetChrome];
    UIView *handle=[UIView new]; handle.backgroundColor=M3(@"outlineVariant"); handle.layer.cornerRadius=2;
    handle.translatesAutoresizingMaskIntoConstraints=NO; handle.isAccessibilityElement=NO;
    handle.userInteractionEnabled=NO; [gSheetChrome addSubview:handle];
    [NSLayoutConstraint activateConstraints:@[
        [handle.widthAnchor constraintEqualToConstant:32], [handle.heightAnchor constraintEqualToConstant:4],
        [handle.centerXAnchor constraintEqualToAnchor:gSheetChrome.centerXAnchor],
        [handle.centerYAnchor constraintEqualToAnchor:gSheetChrome.centerYAnchor],
    ]];

    // шапка: название, автор, закрыть
    M3Button *author = [M3Button button:@"by t.me/censuregram" style:M3ButtonText symbol:nil];
    gSettingsAuthor=author;
    author.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [author addTarget:act action:@selector(openChannel) forControlEvents:UIControlEventTouchUpInside];
    gSheetTitle = M3SettingsLabel(@"headlineSmall", @"onSurface", @"YMcensure");
    gSheetTitle.accessibilityTraits |= UIAccessibilityTraitHeader;
    gSheetTitle.isAccessibilityElement=YES;
    UILabel *subtitle=M3SettingsLabel(@"bodyMedium",@"onSurfaceVariant",@"Панель управления");
    UIStackView *titleText=[[UIStackView alloc]initWithArrangedSubviews:@[gSheetTitle,subtitle]];
    titleText.axis=UILayoutConstraintAxisVertical;titleText.spacing=3;
    UILabel *emblem=[UILabel new];emblem.text=@"YMc";emblem.textAlignment=NSTextAlignmentCenter;
    emblem.font=[UIFont fontWithName:@"YSMusic-HeadlineBold" size:17] ?: [UIFont boldSystemFontOfSize:17];
    emblem.textColor=[UIColor colorWithRed:.18 green:.13 blue:.04 alpha:1];
    emblem.backgroundColor=[UIColor colorWithRed:1 green:.84 blue:.30 alpha:1];
    emblem.layer.cornerRadius=18;emblem.layer.cornerCurve=kCACornerCurveContinuous;emblem.clipsToBounds=YES;
    emblem.isAccessibilityElement=NO;emblem.accessibilityElementsHidden=YES;
    [emblem.widthAnchor constraintEqualToConstant:52].active=YES;[emblem.heightAnchor constraintEqualToConstant:52].active=YES;
    gAuraEmblem = [[YMCAuraCoverView alloc] initWithFrame:CGRectMake(0,0,52,52)];
    gAuraEmblem.contentMode = UIViewContentModeScaleAspectFill;
    gAuraEmblem.clipsToBounds = YES;
    gAuraEmblem.backgroundColor = M3(@"surface");
    gAuraEmblem.isAccessibilityElement = NO;
    [emblem addSubview:gAuraEmblem];
    UIStackView *titles=[[UIStackView alloc]initWithArrangedSubviews:@[emblem,titleText]];
    gMenuTabs=[[UISegmentedControl alloc]initWithItems:@[@"Обзор",@"Вид",@"Тексты",@"Данные"]];
    gMenuTabs.accessibilityLabel=@"Раздел меню";gMenuTabs.selectedSegmentIndex=0;
    UIFont *tabFace=[UIFont fontWithName:@"YSMusic-HeadlineBold" size:13];
    if(tabFace){
        [gMenuTabs setTitleTextAttributes:@{NSFontAttributeName:tabFace} forState:UIControlStateNormal];
        [gMenuTabs setTitleTextAttributes:@{NSFontAttributeName:tabFace} forState:UIControlStateSelected];
    }
    gMenuTabs.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    gMenuTabs.selectedSegmentTintColor=[UIColor colorWithWhite:1 alpha:.16];
    [gMenuTabs.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [gMenuTabs addTarget:act action:@selector(menuSectionChanged:) forControlEvents:UIControlEventValueChanged];
    titles.axis=UILayoutConstraintAxisHorizontal;titles.alignment=UIStackViewAlignmentCenter;titles.spacing=12;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    gSheetCloseButton=close;
    [close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    close.tintColor = M3(@"onSurfaceVariant");
    close.backgroundColor = M3(@"surfaceContainerHighest"); close.layer.cornerRadius = 22;
    close.accessibilityLabel = @"Закрыть настройки";
    close.isAccessibilityElement=YES;
    [close addTarget:act action:@selector(closePanel) forControlEvents:UIControlEventTouchUpInside];
    close.translatesAutoresizingMaskIntoConstraints=NO;
    [gSheetChrome addSubview:close];
    [NSLayoutConstraint activateConstraints:@[
        [close.widthAnchor constraintEqualToConstant:44], [close.heightAnchor constraintEqualToConstant:44],
        [close.trailingAnchor constraintEqualToAnchor:gSheetChrome.trailingAnchor constant:-24],
        [close.centerYAnchor constraintEqualToAnchor:gSheetChrome.centerYAnchor],
    ]];

    // Native UIKit slider: no custom thick track or knob, no preset steps.
    gPanelTransparencyTitle=M3SettingsLabel(@"labelLarge",@"onSurface",@"Прозрачность панели");
    gPanelTransparencyTitle.accessibilityTraits|=UIAccessibilityTraitHeader;
    gPanelTransparencyValue=M3SettingsLabel(@"labelLarge",@"onSurface",@"");
    gPanelTransparencyValue.textAlignment=NSTextAlignmentRight;
    gPanelTransparencyValue.isAccessibilityElement=NO; // UISlider exposes the same value
    gPanelTransparencyHeader=[[UIStackView alloc]initWithArrangedSubviews:@[gPanelTransparencyTitle,gPanelTransparencyValue]];
    gPanelTransparencyHeader.axis=UILayoutConstraintAxisHorizontal;
    gPanelTransparencyHeader.alignment=UIStackViewAlignmentCenter;gPanelTransparencyHeader.spacing=8;
    [gPanelTransparencyValue setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [gPanelTransparencyValue setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    gPanelTransparencySlider=[YMCPanelTransparencySlider new];
    gPanelTransparencySlider.isAccessibilityElement=YES;
    gPanelTransparencySlider.minimumValue=0;gPanelTransparencySlider.maximumValue=1;gPanelTransparencySlider.continuous=YES;
    gPanelTransparencySlider.tintColor=M3(@"primary");
    gPanelTransparencySlider.accessibilityHint=@"Ноль процентов — плотнее, сто процентов — прозрачнее";
    [gPanelTransparencySlider.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [gPanelTransparencySlider addTarget:act action:@selector(panelTransparencyChanged:) forControlEvents:UIControlEventValueChanged];
    UILabel *endpoints=M3SettingsLabel(@"bodySmall",@"onSurfaceVariant",@"0% — плотнее · 100% — прозрачнее");
    gPanelTransparencyHint=M3SettingsLabel(@"bodySmall",@"onSurfaceVariant",@"Системные настройки доступности имеют приоритет; выбранная прозрачность сохранена.");
    gPanelTransparencyHint.hidden=YES;
    UIStackView *transparencyControls=[[UIStackView alloc]initWithArrangedSubviews:@[gPanelTransparencyHeader,gPanelTransparencySlider,endpoints,gPanelTransparencyHint]];
    transparencyControls.axis=UILayoutConstraintAxisVertical;transparencyControls.spacing=4;

    // статус-карточка: статус + сведения о сборке в одной стеклянной панели
    gStatusTitle = M3SettingsLabel(@"titleMedium", @"onSurface", @"");
    gStatusTitle.accessibilityTraits|=UIAccessibilityTraitHeader;
    gStatusSub = M3SettingsLabel(@"bodyMedium", @"onSurface", @"");
    gInfoRow = [UIStackView new];
    gInfoRow.axis = UILayoutConstraintAxisHorizontal; gInfoRow.spacing = 8; gInfoRow.alignment = UIStackViewAlignmentCenter;
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[gStatusTitle, gStatusSub, gInfoRow]];
    st.axis = UILayoutConstraintAxisVertical; st.spacing = 8;
    [st setCustomSpacing:12 afterView:gStatusSub];
    gStatusCard = M3GlassGroup(28);
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [gStatusCard.contentView addSubview:st];
    UIEdgeInsets sin = UIEdgeInsetsMake(16, 20, 16, 20);
    [NSLayoutConstraint activateConstraints:@[
        [st.leadingAnchor constraintEqualToAnchor:gStatusCard.contentView.leadingAnchor constant:sin.left],
        [st.trailingAnchor constraintEqualToAnchor:gStatusCard.contentView.trailingAnchor constant:-sin.right],
        [st.topAnchor constraintEqualToAnchor:gStatusCard.contentView.topAnchor constant:sin.top],
        [st.bottomAnchor constraintEqualToAnchor:gStatusCard.contentView.bottomAnchor constant:-sin.bottom],
    ]];

    // переключатели
    gSwMain = [M3Switch new]; [gSwMain addTarget:act action:@selector(mainChanged:) forControlEvents:UIControlEventValueChanged];
    gSwRevive = [M3Switch new]; [gSwRevive addTarget:act action:@selector(reviveChanged:) forControlEvents:UIControlEventValueChanged];
    gSwMarks = [M3Switch new]; [gSwMarks addTarget:act action:@selector(marksChanged:) forControlEvents:UIControlEventValueChanged];
    gSwBlock = [M3Switch new]; [gSwBlock addTarget:act action:@selector(blockChanged:) forControlEvents:UIControlEventValueChanged];
    gSwMain.on = YMCEnabled(); gSwRevive.on = YMCReviveEnabled(); gSwMarks.on = YMCMarksEnabled();
    gSwBlock.on = YMCBlockAnalytics();
    UILabel *section = M3SettingsLabel(@"labelLarge", @"primary", @"Основное");
    UILabel *playerSection = M3SettingsLabel(@"labelLarge", @"primary", @"Тексты и треки");
    UILabel *dataSection = M3SettingsLabel(@"labelLarge", @"primary", @"Локальные данные");
    UILabel *appearanceSection=M3SettingsLabel(@"labelLarge",@"primary",@"Оформление");
    UILabel *quickSection=M3SettingsLabel(@"labelLarge",@"primary",@"Быстрые действия");
    UILabel *backupSection=M3SettingsLabel(@"labelLarge",@"primary",@"Перенос оформления");
    for (UILabel *heading in @[section, playerSection, dataSection,appearanceSection,quickSection,backupSection]) heading.accessibilityTraits |= UIAccessibilityTraitHeader;

    M3Button *copy = [M3Button button:@"Копировать трек" style:M3ButtonTonal symbol:@"doc.on.doc"];
    [copy addTarget:act action:@selector(copyTrack:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *own = [M3Button button:@"Свои тексты" style:M3ButtonOutlined symbol:@"text.alignleft"];
    [own addTarget:act action:@selector(ownLyrics:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *find = [M3Button button:@"Текст текущего трека" style:M3ButtonOutlined symbol:@"magnifyingglass"];
    [find addTarget:act action:@selector(findLyrics:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *lyrics = [M3Button button:@"Источники текстов · авто / свой" style:M3ButtonOutlined symbol:@"link"];
    [lyrics addTarget:act action:@selector(lyricsSource:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *importLyrics = [M3Button button:@"Импорт базы текстов" style:M3ButtonOutlined symbol:@"square.and.arrow.down"];
    [importLyrics addTarget:act action:@selector(importLyricsDatabase:) forControlEvents:UIControlEventTouchUpInside];
    gLyricsImportButton=importLyrics;
    gLyricsImportStatus=[M3ImportStatusView new];
 

    // действия
    M3Button *hist = [M3Button button:@"История и статистика" style:M3ButtonFilled symbol:@"clock.arrow.circlepath"];
    [hist addTarget:act action:@selector(openHistory) forControlEvents:UIControlEventTouchUpInside];
    M3Button *test = [M3Button button:@"Проверка" style:M3ButtonTonal symbol:@"checkmark.seal"];
    [test addTarget:act action:@selector(selfTest:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *refresh = [M3Button button:@"Обновить" style:M3ButtonTonal symbol:@"arrow.clockwise"];
    [refresh addTarget:act action:@selector(refresh) forControlEvents:UIControlEventTouchUpInside];
    gRefreshNotice=M3SettingsLabel(@"bodySmall",@"onSurfaceVariant",nil);
    gRefreshNotice.isAccessibilityElement=YES;
    gRefreshNotice.accessibilityTraits=UIAccessibilityTraitStaticText;
    gRefreshNotice.hidden=YES;
    M3Button *likes = [M3Button button:@"Лайки в файл" style:M3ButtonOutlined symbol:nil];
    [likes addTarget:act action:@selector(exportLikes:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *report = [M3Button button:@"О цензуре" style:M3ButtonOutlined symbol:@"flag"];
    [report addTarget:act action:@selector(reportCensor:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *src = [M3Button button:@"Источники" style:M3ButtonOutlined symbol:@"link"];
    M3Button *mine = [M3Button button:@"Свои подмены" style:M3ButtonOutlined symbol:nil];
    [mine addTarget:act action:@selector(userSubs:) forControlEvents:UIControlEventTouchUpInside];
    [src addTarget:act action:@selector(listSource:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *logb = [M3Button button:@"Отчёт по журналу" style:M3ButtonOutlined symbol:@"square.and.arrow.up"];
    logb.accessibilityHint=@"Поделиться только счётчиками событий, без исходных строк";
    [logb addTarget:act action:@selector(shareLog) forControlEvents:UIControlEventTouchUpInside];
    M3Button *chan = [M3Button button:@"Канал автора · t.me/censuregram" style:M3ButtonText symbol:@"paperplane"];
    [chan addTarget:act action:@selector(openChannel) forControlEvents:UIControlEventTouchUpInside];
    M3Button *saveLook=[M3Button button:@"Скопировать код вида" style:M3ButtonTonal symbol:@"doc.on.doc"];
    [saveLook addTarget:act action:@selector(copyAppearance:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *restoreLook=[M3Button button:@"Восстановить вид" style:M3ButtonOutlined symbol:@"arrow.down.doc"];
    [restoreLook addTarget:act action:@selector(restoreAppearance:) forControlEvents:UIControlEventTouchUpInside];
    M3Button *resetLook=[M3Button button:@"Сбросить оформление" style:M3ButtonOutlined symbol:@"arrow.counterclockwise"];
    [resetLook addTarget:act action:@selector(resetAppearance:) forControlEvents:UIControlEventTouchUpInside];
    gSettingsButtons=@[copy,find,own,lyrics,importLyrics,hist,logb,saveLook,restoreLook,resetLook];gSettingsChannel=chan;

    UIStackView *swBlock=SwitchRow(@"Блокировать аналитику",@"Блокирует запросы к известным доменам AppMetrica и Метрики",gSwBlock);
    gAnalyticsCountLabel=M3SettingsLabel(@"labelLarge",@"onSurface",@"");
    gAnalyticsScopeLabel=M3SettingsLabel(@"bodySmall",@"onSurfaceVariant",
        @"2 известных семейства (AppMetrica и Метрика) · 4 доменных правила. Счётчик показывает попытки запросов, не число уникальных трекеров. Рекламные события отдельно не определяются; это не гарантия блокировки всей рекламы.");
    UIStackView *analyticsDetails=[[UIStackView alloc]initWithArrangedSubviews:@[gAnalyticsCountLabel,gAnalyticsScopeLabel]];
    analyticsDetails.axis=UILayoutConstraintAxisVertical;analyticsDetails.spacing=5;
    UIStackView *rowPair1 = Pair(test, refresh), *rowPair2 = Pair(likes, report), *rowPair3 = Pair(src, mine);
    gSettingsPairs=@[rowPair1,rowPair2,rowPair3];

    // переключатели и кнопки больше не висят прямо на фоне листа отдельными рядами —
    // сгруппированы в стеклянные карточки, как секции в современных настройках
    UIStackView *swMain=SwitchRow(@"Подмена цензуры", @"Заменяет запикнутые версии оригиналами", gSwMain);
    UIStackView *swRevive=SwitchRow(@"Вернуть удалённые треки", @"Экспериментально: работа на iOS не подтверждена", gSwRevive);
    UIStackView *swMarks=SwitchRow(@"Метка ✓ в названии", @"Отмечает подменённые треки в списках", gSwMarks);
    NSMutableArray *switchRows=[NSMutableArray arrayWithArray:@[swMain,swRevive,swMarks,swBlock]];
    UIView *protectionCard = GlassGroup(@[swMain,HairlineDivider(),swRevive,HairlineDivider(),swMarks,HairlineDivider(),swBlock,analyticsDetails]);
    gSwGlass=[M3Switch new];gSwGlass.on=YMCNativeGlassEnabled();
    [gSwGlass addTarget:act action:@selector(nativeGlassChanged:) forControlEvents:UIControlEventValueChanged];
    gSwNowLyrics=[M3Switch new];gSwNowLyrics.on=YMCNowLyricsEnabled();
    gSwNowLyrics.enabled=YMCNowLyricsAvailable();
    [gSwNowLyrics addTarget:act action:@selector(nowLyricsChanged:) forControlEvents:UIControlEventValueChanged];
    gSwNowLyrics.accessibilityIdentifier=@"ymc.lockscreen.lyrics";
    UIStackView *nowLyricsRow=SwitchRow(@"Текст вместо артиста",
        @"На экране блокировки и в плеере, если доступна строка артиста. При первом включении LRCLIB получает название, исполнителя, альбом и длительность без токенов и аудио. Источник можно отключить.",gSwNowLyrics);
    [switchRows addObject:nowLyricsRow];
    NSMutableArray *playerRows=[NSMutableArray arrayWithArray:@[nowLyricsRow,HairlineDivider(),copy,find,own,lyrics,importLyrics,gLyricsImportStatus]];
    NSMutableArray *appearanceRows=[NSMutableArray arrayWithObject:transparencyControls];
    if(@available(iOS 26.0,*)){
        UIStackView *glassRow=SwitchRow(@"Стекло штатных кнопок", @"Только материал, оригинальные действия и размеры", gSwGlass);
        [appearanceRows addObject:HairlineDivider()];[appearanceRows addObject:glassRow]; [switchRows addObject:glassRow];
        M3Switch *coverMotion=[M3Switch new];coverMotion.on=YMCNativeCoverEnabled();
        coverMotion.accessibilityIdentifier=@"ymc.native.cover.motion";
        [coverMotion addTarget:act action:@selector(nativeCoverChanged:) forControlEvents:UIControlEventValueChanged];
        UIStackView *coverRow=SwitchRow(@"Движение обложки плеера",@"Автоматически в штатном плеере, без выбора файла",coverMotion);
        [appearanceRows addObject:HairlineDivider()];[appearanceRows addObject:coverRow];[switchRows addObject:coverRow];
        // Visible only in a specifically opted-in diagnostic IPA, not the
        // ordinary public/personal build.
        if(YMCNativeGlassDiagnosticsAvailable()){
            M3Button *diagnostic=[M3Button button:@"Диагностика плеера" style:M3ButtonOutlined symbol:@"checkmark.seal"];
            [diagnostic addTarget:act action:@selector(nativeGlassDiagnostics:) forControlEvents:UIControlEventTouchUpInside];
            [appearanceRows addObject:diagnostic];
            gSettingsButtons=[gSettingsButtons arrayByAddingObject:diagnostic];
        }
    }
    gSettingsSwitchRows=[switchRows copy];
    // Explicit only for this sheet's actionable controls; captions and
    // decorative labels keep their existing accessibility roles. UIKit
    // still supplies native button labels/disabled semantics.
    for(M3Button *button in gSettingsButtons)button.isAccessibilityElement=YES;
    for(UIStackView *pair in gSettingsPairs)
        for(UIView *button in pair.arrangedSubviews)button.isAccessibilityElement=YES;
    gSettingsAuthor.isAccessibilityElement=YES;gSettingsChannel.isAccessibilityElement=YES;
    M3Button *artButton = [M3Button button:@"Своя обложка меню" style:M3ButtonTonal symbol:@"photo"];
    M3Button *cloudButton = [M3Button button:@"Поиск в SoundCloud" style:M3ButtonOutlined symbol:@"arrow.up.right"];
    artButton.accessibilityIdentifier = @"ymc.menu.cover";
    cloudButton.accessibilityIdentifier = @"ymc.menu.soundcloud";
    artButton.accessibilityHint = @"Выбрать своё изображение, движение и акценты меню";
    cloudButton.accessibilityHint = @"Запрос отправится только после подтверждения";
    gAuraButtons = @[artButton,cloudButton];
    for (M3Button *button in gAuraButtons) {
        button.isAccessibilityElement = YES;
        [button addTarget:act action:@selector(openAura:) forControlEvents:UIControlEventTouchUpInside];
    }
    [appearanceRows insertObject:artButton atIndex:0];
    UIView *playerCard=GlassGroup(playerRows);
    UIView *dataCard=GlassGroup(@[hist,rowPair2,rowPair3,logb]);
    UIView *quickCard=GlassGroup(@[rowPair1,gRefreshNotice,cloudButton]);
    UIView *appearanceCard=GlassGroup(appearanceRows);
    UILabel *backupHint=M3SettingsLabel(@"bodySmall",@"onSurfaceVariant",@"Код хранит только прозрачность и положение капсулы. Подходит для переноса между устройствами.");
    UIView *backupCard=GlassGroup(@[backupHint,saveLook,restoreLook,resetLook]);
    gMenuSections=@[
        @[gStatusCard,quickSection,quickCard,section,protectionCard],
        @[appearanceSection,appearanceCard,backupSection,backupCard],
        @[playerSection,playerCard],
        @[dataSection,dataCard,chan]
    ];
    gStack=[[UIStackView alloc]initWithArrangedSubviews:@[titles,gMenuTabs]];
    gStack.axis=UILayoutConstraintAxisVertical;gStack.spacing=12;
    [gStack setCustomSpacing:16 afterView:titles];
    [gStack setCustomSpacing:20 afterView:gMenuTabs];
    ApplyMenuSection(0,NO);
    gAuraObserver = [NSNotificationCenter.defaultCenter addObserverForName:YMCAuraLookChanged
        object:YMCAuraLook.shared queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            UpdateAuraAppearance();
        }];
    UpdateAuraAppearance();
    [YMCAuraLook.shared restore];
    gStack.translatesAutoresizingMaskIntoConstraints = NO;
    [gScroll addSubview:gStack];
    gSheetStackTop=[gStack.topAnchor constraintEqualToAnchor:gScroll.contentLayoutGuide.topAnchor constant:12];
    [NSLayoutConstraint activateConstraints:@[
        [gStack.leadingAnchor constraintEqualToAnchor:gScroll.contentLayoutGuide.leadingAnchor constant:24],
        [gStack.trailingAnchor constraintEqualToAnchor:gScroll.contentLayoutGuide.trailingAnchor constant:-24],
        gSheetStackTop,
        [gStack.bottomAnchor constraintEqualToAnchor:gScroll.contentLayoutGuide.bottomAnchor constant:-24],
        [gStack.widthAnchor constraintEqualToAnchor:gScroll.frameLayoutGuide.widthAnchor constant:-48],
    ]];

    Redraw();
    YMCNativeGlassRefreshPlayerMenu();
    YMCLogExt(@"интерфейс: плашка показана");
}

static void EnsureWindow(void) {
    // Keep any valid existing attachment, particularly the active scene
    // that may own a native presentation. Only choose a replacement after
    // the old window truly detaches/disconnects.
    UIWindowScene *attached=gWindow.windowScene;
    if(gWindow&&IsConnectedOverlayScene(attached)){
        if(ReconcileOrphanedChoosingImport())Redraw();
        return;
    }
    UIWindowScene *scene=nil;
    for(UIScene *candidate in UIApplication.sharedApplication.connectedScenes){
        if([candidate isKindOfClass:UIWindowScene.class]&&candidate.activationState==UISceneActivationStateForegroundActive){scene=(UIWindowScene *)candidate;break;}
    }
    if(!scene)return;
    BuildUI(scene);
    // UIKit may release a retained presentation during rebuild; check that
    // one generation once after transition, then rely on activation/opening.
    StartRebuiltChooserCheck();
}


#pragma mark - какой трек играет (значок «оригинал»)

static void Inspect(AVPlayerItem *item) {
    NSURL *u = nil;
    AVAsset *a = item.asset;
    if ([a isKindOfClass:[AVURLAsset class]]) u = ((AVURLAsset *)a).URL;
    static int logged = 0;
    if (item && logged < 12) { logged++; YMCLogExt([NSString stringWithFormat:@"плеер: %@%@ (%@)", u.host, u.path, NSStringFromClass([a class])]); }
    NSString *s = u.absoluteString;
    NSString *tid = (s && [s containsString:@"FkCensorData"] && [u.path containsString:@"/tracks/"]) ? u.lastPathComponent : nil;
    dispatch_async(dispatch_get_main_queue(), ^{ gCurrentTid = tid; Redraw(); });
}

static IMP gOrigPlayerReplace, gOrigQueueReplace;
static void hookPlayer(id self, SEL _cmd, AVPlayerItem *item) {
    ((void (*)(id, SEL, id))gOrigPlayerReplace)(self, _cmd, item);
    Inspect(item);
}
static void hookQueue(id self, SEL _cmd, AVPlayerItem *item) {
    ((void (*)(id, SEL, id))gOrigQueueReplace)(self, _cmd, item);
    Inspect(item);
}

static void InstallPlayerHook(void) {
    SEL sel = @selector(replaceCurrentItemWithPlayerItem:);
    Method m = class_getInstanceMethod([AVPlayer class], sel);
    if (m) gOrigPlayerReplace = method_setImplementation(m, (IMP)hookPlayer);
    Method q = class_getInstanceMethod([AVQueuePlayer class], sel);
    if (q && q != m && method_getImplementation(q) != (IMP)hookPlayer) gOrigQueueReplace = method_setImplementation(q, (IMP)hookQueue);
    gPlayerHooked = (gOrigPlayerReplace != NULL);
    YMCLogExt([NSString stringWithFormat:@"перехват плеера: AVPlayer %@, AVQueuePlayer %@", gOrigPlayerReplace ? @"✓" : @"✗", gOrigQueueReplace ? @"✓" : @"(наследует)"]);
}

#pragma mark - запуск

void YMCUIStart(BOOL safeMode) {
    gSafeMode = safeMode;
    if (!safeMode) {
        YMCNativeGlassSetPlayerMenuHandlers(^BOOL(UIWindowScene *scene){
            return scene&&!gSafeMode&&gWindow&&gWindow.windowScene==scene&&!gWindow.hidden&&gSheet&&gPillHost&&!gDlg&&!gRoot.presentedViewController;
        },^(UIWindowScene *scene){
            if(scene&&gWindow.windowScene==scene&&gSheet&&!gDlg&&!gRoot.presentedViewController)SetSheetOpen(YES);
        },^{ LayoutPill(); });
        InstallPlayerHook(); YMCPlayerSubtitleInstall(); YMCNativeGlassInstall(^(NSString *message){YMCLogExt(message);});
    }
    [[NSNotificationCenter defaultCenter] addObserverForName:UIContentSizeCategoryDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        // Allow UIKit to update the view's preferred-content-size traits first.
        dispatch_async(dispatch_get_main_queue(), ^{ [gRoot.view setNeedsLayout]; [gDlg.subviews.firstObject setNeedsLayout]; Redraw(); });
    }];
    InstallExtrasObserver();
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n){Redraw();}];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityReduceMotionStatusDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) { M3ApplyImportPresentation(gLyricsImportButton,gLyricsImportStatus,gLyricsImport,gLyricsImportMessage); LayoutPill(); }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIAccessibilityVoiceOverStatusDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        LayoutPill();
        SchedulePillCollapse();
    }];
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                       queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ EnsureWindow(); });
    }];
}
