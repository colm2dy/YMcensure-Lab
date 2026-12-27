#import <UIKit/UIKit.h>
#import "../ios-tweak/YMCNativeGlass.h"
#import "../ios-tweak/YMCTheme.h"
#include <math.h>

static double Component(double x){return x<=0.04045?x/12.92:pow((x+.055)/1.055,2.4);}
static double Luminance(UIColor *c){
    CGFloat r,g,b,a;NSCAssert([c getRed:&r green:&g blue:&b alpha:&a],@"expected RGB color");
    return .2126*Component(r)+.7152*Component(g)+.0722*Component(b);
}
static double Contrast(UIColor *a, UIColor *b,UITraitCollection *t){
    double x=Luminance([a resolvedColorWithTraitCollection:t]),y=Luminance([b resolvedColorWithTraitCollection:t]);
    return (MAX(x,y)+.05)/(MIN(x,y)+.05);
}
static NSUInteger AddedGlassCount(UIView *v){
    NSUInteger n=0;
    if(@available(iOS 26.0,*))for(UIView *child in v.subviews)
        if([child isKindOfClass:UIVisualEffectView.class]&&[((UIVisualEffectView *)child).effect isKindOfClass:UIGlassEffect.class])n++;
    return n;
}
// Synthetic bounded-array instrumentation: never builds a large AX tree.
@interface GlassAXCountingElement : UIAccessibilityElement
@property(nonatomic) NSUInteger reads;
@end
@implementation GlassAXCountingElement
- (NSString *)accessibilityIdentifier { self.reads++;return @"NEVER_RECORD_UNKNOWN_AX_ID"; }
@end
@interface GlassAXCountingArray : NSArray
@property(nonatomic,strong) id repeatedObject;
@property(nonatomic) NSUInteger countReads,objectReads;
@end
@implementation GlassAXCountingArray
- (NSUInteger)count { self.countReads++;return 10000; }
- (id)objectAtIndex:(NSUInteger)index { self.objectReads++;return self.repeatedObject; }
@end
@interface GlassAXProbeRoot : UIView
@property(nonatomic,strong) NSArray *fixtureElements;
@property(nonatomic) NSUInteger fixtureReads;
@property(nonatomic) BOOL expireOnRead;
@end
@implementation GlassAXProbeRoot
- (NSArray *)accessibilityElements { self.fixtureReads++;if(self.expireOnRead)YMCNativeGlassTestFinishDiagnostics();return self.fixtureElements; }
@end
// Same named nonlinear sRGB color in the structural probe and real
// simulator A/B captures. No artwork/media supplied by a service.
static UIColor *FixtureSRGBColor(CGFloat r,CGFloat g,CGFloat b){
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    const CGFloat rgba[]={r,g,b,1};
    CGColorRef cg=CGColorCreate(space,rgba);
    UIColor *color=[UIColor colorWithCGColor:cg];CGColorRelease(cg);CGColorSpaceRelease(space);
    return color;
}
static UIColor *FixtureBackdropColor(void){return FixtureSRGBColor(.25,.10,.15);}
static NSArray<NSNumber *> *FixtureRectMetadata(CGRect r){
    return @[@(r.origin.x),@(r.origin.y),@(r.size.width),@(r.size.height)];
}
@interface GlassFixture : UIViewController
@property(nonatomic,strong) NSArray<UIButton *> *targets;
@property(nonatomic,strong) UIButton *unknown;
@property(nonatomic) NSInteger taps;
@property(nonatomic) NSInteger switchChanges;
@property(nonatomic,strong) M3Switch *testSwitch;
@property(nonatomic) BOOL ran;
@property(nonatomic,strong) UIView *backdropCaptureRoot,*backdropCaptureArtwork;
@property(nonatomic,strong) UIColor *backdropCaptureColor;
@property(nonatomic,copy) NSString *backdropCaptureRunToken;
@property(nonatomic,weak) UIWindow *backdropCaptureWindow;
@property(nonatomic,strong) NSArray<UIButton *> *backdropCaptureButtons;
@property(nonatomic,strong) NSArray<UIView *> *backdropCaptureChildren;
@property(nonatomic,strong) NSArray<CALayer *> *backdropCaptureLayers;
@property(nonatomic,strong) NSArray<NSValue *> *backdropCaptureFrames;
@property(nonatomic,strong) NSArray<NSSet *> *backdropCaptureTargets;
@property(nonatomic,strong) NSArray<NSArray<NSString *> *> *backdropCaptureActions;
- (void)advanceBackdropCapture:(NSUInteger)stage;
- (void)awaitBackdropStart:(CFTimeInterval)deadline;
- (NSDictionary *)backdropCaptureMetadata:(NSUInteger)stage;
- (NSString *)backdropCapturePath:(NSString *)suffix;
- (void)awaitBackdropAck:(NSUInteger)stage deadline:(CFTimeInterval)deadline;
@end
@implementation GlassFixture
- (void)press:(id)sender { self.taps++; }
- (void)switchChanged:(id)sender { self.switchChanges++; }
- (UILabel *)label:(NSString *)title size:(CGFloat)size weight:(UIFontWeight)weight{
    UILabel *label=[UILabel new];label.text=title;label.textColor=UIColor.whiteColor;label.font=[UIFont systemFontOfSize:size weight:weight];label.textAlignment=NSTextAlignmentCenter;label.numberOfLines=0;return label;
}
- (UIButton *)button:(NSString *)symbol identifier:(NSString *)identifier width:(CGFloat)width height:(CGFloat)height yellow:(BOOL)yellow {
    UIButtonConfiguration *config=[UIButtonConfiguration filledButtonConfiguration];
    config.image=[UIImage systemImageNamed:symbol];config.baseBackgroundColor=yellow?[UIColor colorWithRed:1 green:.84 blue:.12 alpha:1]:[UIColor colorWithWhite:.25 alpha:.8];
    config.baseForegroundColor=yellow?UIColor.blackColor:UIColor.whiteColor;config.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
    UIButton *b=[UIButton buttonWithConfiguration:config primaryAction:nil];b.accessibilityIdentifier=identifier;
    [b.widthAnchor constraintEqualToConstant:width].active=YES;[b.heightAnchor constraintEqualToConstant:height].active=YES;
    [b addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];return b;
}
- (UIStackView *)row:(NSArray<UIView *> *)items {
    UIStackView *s=[[UIStackView alloc]initWithArrangedSubviews:items];s.axis=UILayoutConstraintAxisHorizontal;s.spacing=12;s.alignment=UIStackViewAlignmentCenter;return s;
}
- (void)viewDidLoad{
    [super viewDidLoad];self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.view.backgroundColor=[UIColor colorWithRed:.10 green:.05 blue:.08 alpha:1];
    CAGradientLayer *gradient=[CAGradientLayer layer];gradient.colors=@[(id)[UIColor colorWithRed:.35 green:.09 blue:.12 alpha:1].CGColor,(id)[UIColor colorWithRed:.05 green:.07 blue:.16 alpha:1].CGColor];gradient.startPoint=CGPointMake(0,0);gradient.endPoint=CGPointMake(1,1);gradient.frame=CGRectMake(0,0,500,1300);[self.view.layer insertSublayer:gradient atIndex:0];
    UILabel *title=[self label:@"Тест штатных кнопок" size:25 weight:UIFontWeightBold];
    UILabel *sub=[self label:@"Одинаковые элементы · меняется только материал" size:15 weight:UIFontWeightRegular];
    UIButton *back=[self button:@"xmark" identifier:@"main_player_header_close_button" width:46 height:46 yellow:NO];
    UIButton *queue=[self button:@"list.bullet" identifier:@"main_player_header_list_button" width:46 height:46 yellow:NO];
    UIButton *prev=[self button:@"backward.end.fill" identifier:@"big_player_component_prev_button" width:56 height:56 yellow:NO];
    UIButton *play=[self button:@"play.fill" identifier:@"big_player_component_play_pause_button" width:76 height:76 yellow:YES];
    UIButton *next=[self button:@"forward.end.fill" identifier:@"big_player_component_next_button" width:56 height:56 yellow:NO];
    UIButton *like=[self button:@"heart" identifier:@"big_player_component_like_button" width:52 height:52 yellow:NO];
    UIButton *lyrics=[self button:@"text.quote" identifier:@"big_player_component_lyrics_fullscreen_button" width:52 height:52 yellow:NO];
    UIButton *share=[self button:@"square.and.arrow.up" identifier:@"big_player_component_share_button" width:52 height:52 yellow:NO];
    UIButton *wave=[self button:@"play.fill" identifier:@"wave_screen_play_button" width:174 height:58 yellow:YES];
    UIButtonConfiguration *waveConfig=wave.configuration;waveConfig.title=@"Моя волна";wave.configuration=waveConfig;
    UIButton *mini=[self button:@"pause.fill" identifier:@"mini_player_play_button" width:54 height:48 yellow:NO];
    UIButton *unknown=[self button:@"ellipsis" identifier:@"not_an_allowed_target" width:54 height:48 yellow:NO];self.unknown=unknown;
    self.targets=@[back,queue,prev,play,next,like,lyrics,share,wave,mini];
    self.testSwitch=[M3Switch new]; self.testSwitch.accessibilityLabel=@"Тестовый переключатель";
    [self.testSwitch addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[
        title,sub,[self label:@"Плеер" size:18 weight:UIFontWeightSemibold],[self row:@[back,queue]],
        [self row:@[prev,play,next]],[self row:@[like,lyrics,share]],
        [self label:@"Моя волна" size:18 weight:UIFontWeightSemibold],wave,
        [self label:@"Мини-плеер" size:18 weight:UIFontWeightSemibold],[self row:@[mini,unknown]],
        [self label:@"Кнопка «…» не входит в список и не изменяется" size:13 weight:UIFontWeightRegular],
        [self row:@[[self label:@"Переключатель" size:15 weight:UIFontWeightRegular],self.testSwitch]]
    ]];stack.axis=UILayoutConstraintAxisVertical;stack.spacing=20;stack.alignment=UIStackViewAlignmentCenter;stack.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor],[stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],[stack.widthAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.widthAnchor constant:-24]]];
}
// Simulate a host rebuilding an explicitly allowlisted mini-player button:
// first detach our decoration; then adopt it in a different container.
- (void)checkMiniMaterialOwnership {
    if(@available(iOS 26.0,*)){
        UIButton *button=[self button:@"pause.fill" identifier:@"mini_player_play_button" width:54 height:48 yellow:NO];
        button.frame=CGRectMake(0,0,54,48);[self.view addSubview:button];[button layoutIfNeeded];
        UIColor *originalFill=button.configuration.baseBackgroundColor;
        UIImage *icon=button.configuration.image;CGRect frame=button.frame;NSSet *targets=button.allTargets;
        for(NSUInteger pass=0;pass<2;pass++){
            YMCNativeGlassStyleTree(button);
            NSCAssert(AddedGlassCount(button)==1,@"Mini-player material must be installed before hierarchy change");
            UIVisualEffectView *material=nil;
            for(UIView *v in button.subviews)if([v isKindOfClass:UIVisualEffectView.class]&&
                [((UIVisualEffectView *)v).effect isKindOfClass:UIGlassEffect.class]){material=(UIVisualEffectView *)v;break;}
            NSCAssert(material!=nil,@"Fixture did not find the installed mini-player material");
            UIView *newOwner=pass?[[UIView alloc]initWithFrame:CGRectMake(0,0,75,60)]:nil;
            [material removeFromSuperview];
            if(newOwner){[newOwner addSubview:material];material.frame=CGRectMake(3,5,21,17);}
            CGRect foreignFrame=material.frame;
            YMCNativeGlassStyleTree(button);
            NSCAssert(AddedGlassCount(button)==0&&[button.configuration.baseBackgroundColor isEqual:originalFill],
                      @"Retired material must not leave the original mini-player button clear");
            NSCAssert(material.superview==newOwner&&CGRectEqualToRect(material.frame,foreignFrame),
                      @"Retired material was resized or removed outside the original button");
            NSCAssert(CGRectEqualToRect(button.frame,frame)&&[button.configuration.image isEqual:icon]&&[button.allTargets isEqual:targets],
                      @"Hierarchy recovery altered the original mini-player control");
        }
        NSInteger before=self.taps;[button sendActionsForControlEvents:UIControlEventTouchUpInside];
        NSCAssert(self.taps==before+1,@"Recovered mini-player control did not dispatch its original action");self.taps=before;
        [button removeFromSuperview];
    }
}
- (void)checkScopedPlayerMaterials {
    if(@available(iOS 26.0,*)){
        UIView *scope=[[UIView alloc]initWithFrame:CGRectMake(0,0,320,250)];
        [self.view addSubview:scope];YMCNativeGlassTestMarkPlayerScope(scope);
        UIButton *outside=[self button:@"repeat" identifier:@"setting_buttons_component_repeat_button" width:52 height:52 yellow:NO];
        outside.frame=CGRectMake(0,0,52,52);[self.view addSubview:outside];
        NSArray *ids=@[@"setting_buttons_component_repeat_button",@"setting_buttons_component_shuffle_button",@"setting_buttons_component_lyrics_button"];
        NSArray *symbols=@[@"repeat",@"shuffle",@"text.quote"];
        NSMutableArray<UIButton *> *buttons=[NSMutableArray array];
        for(NSUInteger i=0;i<ids.count;i++){
            UIButton *b=[self button:symbols[i] identifier:ids[i] width:52 height:52 yellow:NO];
            b.frame=CGRectMake(60*i,0,52,52);[scope addSubview:b];[buttons addObject:b];
        }
        UIButton *repeat=buttons.firstObject;repeat.selected=YES;
        CGRect original=repeat.frame;NSSet *targets=repeat.allTargets;UIImage *icon=repeat.configuration.image;
        UIButton *unknown=[self button:@"arrow.down" identifier:@"setting_buttons_component_download_button" width:52 height:52 yellow:NO];
        unknown.frame=CGRectMake(180,0,52,52);[scope addSubview:unknown];
        UISlider *timeline=[[UISlider alloc]initWithFrame:CGRectMake(0,58,200,44)];
        timeline.accessibilityIdentifier=@"big_player_component_timeline_controller";[scope addSubview:timeline];

        UIButton *shape=[self button:@"repeat" identifier:ids[0] width:52 height:52 yellow:NO];
        UIButtonConfiguration *fixed=[shape.configuration copy];
        UIBackgroundConfiguration *flat=[fixed.background copy];flat.cornerRadius=0;
        fixed.cornerStyle=UIButtonConfigurationCornerStyleFixed;fixed.background=flat;
        shape.configuration=fixed;shape.layer.cornerRadius=0;
        shape.frame=CGRectMake(0,110,52,52);[scope addSubview:shape];

        UIButton *custom=[self button:@"shuffle" identifier:ids[1] width:52 height:52 yellow:NO];
        UIButtonConfiguration *customConfig=[custom.configuration copy];UIBackgroundConfiguration *customBg=[customConfig.background copy];
        customBg.image=[UIImage systemImageNamed:@"square.fill"];customConfig.background=customBg;custom.configuration=customConfig;
        custom.frame=CGRectMake(60,110,52,52);[scope addSubview:custom];

        UIVisualEffectView *outer=[[UIVisualEffectView alloc]initWithEffect:[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular]];
        outer.frame=CGRectMake(130,110,70,70);[scope addSubview:outer];
        UIButton *inner=[self button:@"repeat" identifier:ids[0] width:52 height:52 yellow:NO];
        inner.frame=CGRectMake(8,8,52,52);[outer.contentView addSubview:inner];

        UIButton *reuse=[self button:@"repeat" identifier:ids[0] width:52 height:52 yellow:NO];
        UIButtonConfiguration *initial=[reuse.configuration copy];UIBackgroundConfiguration *initialBg=[initial.background copy];
        initialBg.visualEffect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
        initial.background=initialBg;reuse.configuration=initial;
        reuse.frame=CGRectMake(210,110,52,52);[scope addSubview:reuse];
        UIButton *live=[self button:@"shuffle" identifier:ids[1] width:52 height:52 yellow:NO];
        UIButtonConfiguration *liveInitial=[live.configuration copy];UIBackgroundConfiguration *liveBg=[liveInitial.background copy];
        liveBg.visualEffect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];liveInitial.background=liveBg;live.configuration=liveInitial;
        live.frame=CGRectMake(0,180,52,52);[scope addSubview:live];
        UIButton *geometry=[self button:@"text.quote" identifier:ids[2] width:52 height:52 yellow:NO];
        UIButtonConfiguration *geometryInitial=[geometry.configuration copy];UIBackgroundConfiguration *geometryBg=[geometryInitial.background copy];
        geometryBg.visualEffect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];geometryInitial.background=geometryBg;geometry.configuration=geometryInitial;
        geometry.frame=CGRectMake(60,180,52,52);[scope addSubview:geometry];
        [scope layoutIfNeeded];[self.view layoutIfNeeded];
        YMCNativeGlassStyleTree(self.view);
        NSCAssert(AddedGlassCount(outside)==0,@"Player-setting identifier modified outside known scope");
        for(UIButton *b in buttons)NSCAssert(AddedGlassCount(b)==1,@"Verified scoped player setting did not gain glass");
        NSCAssert(repeat.selected&&CGRectEqualToRect(repeat.frame,original)&&[repeat.allTargets isEqual:targets]&&[repeat.configuration.image isEqual:icon],@"Selected player control lost native state/action/geometry");
        NSInteger before=self.taps;[repeat sendActionsForControlEvents:UIControlEventTouchUpInside];NSCAssert(self.taps==before+1,@"Scoped repeat action lost");
        repeat.enabled=NO;YMCNativeGlassStyleTree(scope);
        NSCAssert(!repeat.enabled&&repeat.selected&&AddedGlassCount(repeat)==0,@"Disabled selected button lost native disabled appearance");
        repeat.enabled=YES;YMCNativeGlassStyleTree(scope);
        NSCAssert(AddedGlassCount(repeat)==1&&repeat.selected,@"Re-enabled selected button did not restore glass");
        NSCAssert(AddedGlassCount(unknown)==0&&AddedGlassCount(timeline)==0,@"Unrequested download/timeline was modified");
        NSCAssert(AddedGlassCount(shape)==0,@"Unknown fixed shape guessed");
        NSCAssert(AddedGlassCount(custom)==0&&custom.configuration.background.image!=nil,@"Custom native backplate changed");
        NSCAssert(AddedGlassCount(inner)==0&&[outer.effect isKindOfClass:UIGlassEffect.class],@"Nested second lens added");
        NSCAssert(AddedGlassCount(reuse)==1&&AddedGlassCount(live)==1&&AddedGlassCount(geometry)==1,@"Restore/shape regression controls not styled");
        // Host replaces only its image/shape; colors/effect still look like
        // our applied clear state. Retire the overlay without restoring old blur.
        UIButtonConfiguration *liveReplacement=[live.configuration copy];UIBackgroundConfiguration *liveNew=[liveReplacement.background copy];
        liveNew.image=[UIImage systemImageNamed:@"square.fill"];liveReplacement.background=liveNew;live.configuration=liveReplacement;
        UIButtonConfiguration *shapeReplacement=[geometry.configuration copy];UIBackgroundConfiguration *shapeNew=[shapeReplacement.background copy];
        shapeReplacement.cornerStyle=UIButtonConfigurationCornerStyleFixed;shapeNew.cornerRadius=8;shapeReplacement.background=shapeNew;geometry.configuration=shapeReplacement;
        YMCNativeGlassStyleTree(scope);
        NSCAssert(AddedGlassCount(live)==0&&live.configuration.background.image!=nil&&live.configuration.background.visualEffect==nil,@"Live custom backplate retained stale overlay/blur");
        NSCAssert(AddedGlassCount(geometry)==0&&geometry.configuration.cornerStyle==UIButtonConfigurationCornerStyleFixed&&fabs(geometry.configuration.background.cornerRadius-8)<.01&&geometry.configuration.background.visualEffect==nil,@"Live shape change retained stale overlay/blur");
        // Replace the host's configuration while the mod's nil effect is
        // active. Disabling glass must not resurrect the previous blur.
        UIButtonConfiguration *replacement=[reuse.configuration copy];UIBackgroundConfiguration *replacementBg=[replacement.background copy];
        replacementBg.visualEffect=nil;replacementBg.backgroundColor=UIColor.blueColor;
        replacement.background=replacementBg;replacement.baseBackgroundColor=UIColor.greenColor;reuse.configuration=replacement;
        YMCSetNativeGlassEnabled(NO);
        NSCAssert(reuse.configuration.background.visualEffect==nil&&[reuse.configuration.background.backgroundColor isEqual:UIColor.blueColor]&&[reuse.configuration.baseBackgroundColor isEqual:UIColor.greenColor],@"Stale configuration restore overwrote host material");
        [scope removeFromSuperview];[outside removeFromSuperview];
        YMCSetNativeGlassEnabled(YES);YMCNativeGlassStyleTree(self.view);
    }
}
- (void)checkBoundedPlayerDiagnostics {
    if(@available(iOS 26.0,*)){
        NSCAssert(!YMCNativeGlassDiagnosticsAvailable(),@"Ordinary fixture plist unexpectedly opts in");
        NSCAssert(YMCNativeGlassDiagnosticsBegin()&&YMCNativeGlassDiagnosticsRunning(),@"Test-only diagnostic did not begin");
        GlassAXCountingElement *leaf=[[GlassAXCountingElement alloc]initWithAccessibilityContainer:self.view];
        GlassAXCountingArray *wide=[GlassAXCountingArray new];wide.repeatedObject=leaf;
        NSCAssert(YMCNativeGlassTestCountExplicitAX(wide)==100&&wide.countReads==1&&wide.objectReads==99&&leaf.reads==99,
            @"Explicit AX traversal exceeded budget or getter bound");
        wide.countReads=wide.objectReads=leaf.reads=0;
        id deep=wide;
        for(NSUInteger i=0;i<14;i++)deep=@[deep];
        NSCAssert(YMCNativeGlassTestCountExplicitAX(deep)==15&&wide.countReads==0&&wide.objectReads==0&&leaf.reads==0,
            @"Depth-bound array children were enumerated");
        // Reset the synthetic direct traversal counters before the real
        // scoped-pass checks below.
        NSCAssert(YMCNativeGlassDiagnosticsBegin(),@"Diagnostic reset failed");
        UIView *scope=[[UIView alloc]initWithFrame:CGRectMake(0,0,280,100)];[self.view addSubview:scope];
        YMCNativeGlassTestMarkPlayerScope(scope);
        UIStackView *row=[[UIStackView alloc]initWithFrame:CGRectMake(0,0,260,60)];
        row.axis=UILayoutConstraintAxisHorizontal;row.alignment=UIStackViewAlignmentCenter;
        row.distribution=UIStackViewDistributionEqualSpacing;row.spacing=8;[scope addSubview:row];
        NSArray *ids=@[@"setting_buttons_component_repeat_button",@"setting_buttons_component_lyrics_button",@"setting_buttons_component_shuffle_button"];
        for(NSString *identifier in ids){
            UIButton *b=[self button:@"repeat" identifier:identifier width:52 height:52 yellow:NO];
            [row addArrangedSubview:b];
        }
        UILabel *active=[[UILabel alloc]initWithFrame:CGRectMake(4,64,140,30)];
        active.accessibilityIdentifier=@"big_player_component_active_lyrics_line";active.text=@"NEVER_READ_PLACEHOLDER_LINE";
        active.adjustsFontForContentSizeCategory=YES;[scope addSubview:active];
        UIImageView *art=[[UIImageView alloc]initWithFrame:CGRectMake(152,64,28,28)];
        art.accessibilityIdentifier=@"big_player_component_artwork";[scope addSubview:art];
        UIScrollView *sync=[[UIScrollView alloc]initWithFrame:CGRectMake(184,64,40,28)];
        sync.accessibilityIdentifier=@"big_player_component_sync_lyrics";[scope addSubview:sync];
        UILabel *hidden=[[UILabel alloc]initWithFrame:CGRectMake(0,0,20,20)];hidden.hidden=YES;
        hidden.accessibilityIdentifier=@"big_player_component_lyrics_line";[scope addSubview:hidden];
        UILabel *outside=[[UILabel alloc]initWithFrame:CGRectMake(0,220,150,30)];
        outside.accessibilityIdentifier=@"big_player_component_subtitle";[self.view addSubview:outside];
        [scope layoutIfNeeded];[row layoutIfNeeded];
        YMCNativeGlassStyleTree(scope);YMCNativeGlassStyleTree(outside);
        NSCAssert(row.arrangedSubviews.count==3,@"Diagnostic mutated host row instead of observing eligibility");
        NSCAssert([active.text isEqualToString:@"NEVER_READ_PLACEHOLDER_LINE"]&&AddedGlassCount(active)==0&&AddedGlassCount(art)==0&&AddedGlassCount(sync)==0,
            @"Read-only content diagnostic changed native content");

        UIView *axScope=[[UIView alloc]initWithFrame:CGRectMake(0,110,280,100)];[self.view addSubview:axScope];
        YMCNativeGlassTestMarkPlayerScope(axScope);
        UIAccessibilityElement *known=[[UIAccessibilityElement alloc]initWithAccessibilityContainer:axScope];
        known.accessibilityIdentifier=ids[2];known.accessibilityLabel=@"NEVER_READ_SYNTHETIC_LABEL";
        UIAccessibilityElement *unknown=[[UIAccessibilityElement alloc]initWithAccessibilityContainer:axScope];
        unknown.accessibilityIdentifier=@"NEVER_RECORD_UNKNOWN_ID";unknown.accessibilityLabel=@"NEVER_READ_UNKNOWN_LABEL";
        UIAccessibilityElement *lyricsAX=[[UIAccessibilityElement alloc]initWithAccessibilityContainer:axScope];
        lyricsAX.accessibilityIdentifier=@"big_player_component_fullscreen_track_lyrics";lyricsAX.accessibilityLabel=@"NEVER_READ_LYRICS_AX";
        axScope.accessibilityElements=@[known,unknown,lyricsAX];
        YMCNativeGlassStyleTree(axScope);YMCNativeGlassStyleTree(axScope); // nonempty AX sampled once per root

        GlassAXProbeRoot *retryScope=[[GlassAXProbeRoot alloc]initWithFrame:CGRectMake(0,220,180,60)];[self.view addSubview:retryScope];
        UIView *anonymous=[[UIView alloc]initWithFrame:CGRectMake(1,1,20,20)];[retryScope addSubview:anonymous];
        UIView *unknownView=[[UIView alloc]initWithFrame:CGRectMake(22,1,20,20)];unknownView.accessibilityIdentifier=@"NEVER_EXPORT_UNKNOWN_UI_ID";[retryScope addSubview:unknownView];
        YMCNativeGlassTestMarkPlayerScope(retryScope);
        NSUInteger retryBefore=retryScope.fixtureReads;YMCNativeGlassStyleTree(retryScope);
        UIAccessibilityElement *late=[[UIAccessibilityElement alloc]initWithAccessibilityContainer:retryScope];
        late.accessibilityIdentifier=@"big_player_component_text_lyrics";late.accessibilityLabel=@"NEVER_READ_LATE_LABEL";
        retryScope.fixtureElements=@[late];
        YMCNativeGlassStyleTree(retryScope);YMCNativeGlassStyleTree(retryScope);
        NSCAssert(retryScope.fixtureReads==retryBefore+2,@"Missing→available AX probe must read exactly twice");

        GlassAXProbeRoot *emptyScope=[[GlassAXProbeRoot alloc]initWithFrame:CGRectMake(-1000,-1000,100,60)];[self.view addSubview:emptyScope];
        emptyScope.fixtureElements=@[];YMCNativeGlassTestMarkPlayerScope(emptyScope);
        NSUInteger emptyBefore=emptyScope.fixtureReads;
        YMCNativeGlassStyleTree(emptyScope);YMCNativeGlassStyleTree(emptyScope);YMCNativeGlassStyleTree(emptyScope);
        NSCAssert(emptyScope.fixtureReads==emptyBefore+2,@"Persistent empty AX probe must stop after two reads");
        GlassAXProbeRoot *expiryScope=[[GlassAXProbeRoot alloc]initWithFrame:CGRectMake(0,285,100,30)];[self.view addSubview:expiryScope];
        UIAccessibilityElement *expired=[[UIAccessibilityElement alloc]initWithAccessibilityContainer:expiryScope];
        expired.accessibilityIdentifier=@"big_player_component_track_lyrics";expiryScope.fixtureElements=@[expired];
        expiryScope.expireOnRead=YES;YMCNativeGlassTestMarkPlayerScope(expiryScope);
        YMCNativeGlassStyleTree(expiryScope);
        NSCAssert(!YMCNativeGlassDiagnosticsRunning(),@"Injected getter expiry was not applied");
        NSString *report=YMCNativeGlassDiagnosticsReport();
        NSCAssert(!YMCNativeGlassDiagnosticsRunning()&&[report containsString:@"direct-stack-candidate"]&&
            [report containsString:@"missing-UIView"],@"Known direct stack vs absent UIKit row not distinguished");
        NSCAssert([report containsString:@"setting_buttons_component_shuffle_button: 1"],@"Exact AX-only known match was not bounded to one read");
        NSCAssert([report containsString:@"big_player_component_active_lyrics_line: UILabel 1, dynamic-type 1, in-window 1, seen 1"]&&
            [report containsString:@"big_player_component_artwork: UIImageView 1, in-window 1, seen 1"]&&
            [report containsString:@"big_player_component_sync_lyrics: UIScrollView 1, in-window 1, seen 1"]&&
            [report containsString:@"big_player_component_fullscreen_track_lyrics: 1"],@"Exact content type/viewport/AX evidence absent");
        NSCAssert(![report containsString:@"big_player_component_subtitle"]&&![report containsString:@"big_player_component_lyrics_line:"],
            @"Out-of-scope or hidden content was collected");
        NSCAssert([report containsString:@"big_player_component_text_lyrics: 1"]&&
            [report containsString:@"повторных чтений: 2"]&&[report containsString:@"повторно доступен: 1"],
            @"Retry did not observe late exact AX content once");
        NSCAssert([report containsString:@"partial-viewport:"]&&[report containsString:@"offscreen-viewport: 3"]&&
            [report containsString:@"with-id:"]&&[report containsString:@"without-id:"]&&
            [report containsString:@"nonUIView-with-id:"],@"Missing root/UIView/AX aggregate coverage");
        NSCAssert(![report containsString:@"big_player_component_track_lyrics:"],@"AX getter result was processed after diagnostic expiry");
        NSCAssert([report containsString:@"near-full: ≥85% ширины и высоты окна"]&&[report containsString:@"ancestor-chain-flags-clear"],
            @"Coverage legend must distinguish bounds and ancestor flags from visible pixels");
        NSCAssert(![report containsString:@"NEVER_"],@"Diagnostic retained unknown UI/AX ID, label or placeholder text");
        NSCAssert(row.arrangedSubviews.count==3,@"Diagnostic inserted an unverified fourth button");
        [scope removeFromSuperview];[axScope removeFromSuperview];[outside removeFromSuperview];
        [retryScope removeFromSuperview];[emptyScope removeFromSuperview];[expiryScope removeFromSuperview];
    }
}
- (void)checkBackgroundProbe {
    if(@available(iOS 26.0,*)){
        UIView *root=[[UIView alloc]initWithFrame:self.view.bounds];
        // Same named nonlinear sRGB color as the pixel capture fixture.
        CGFloat rgba[]={.25,.10,.15,1};
        UIColor *base=FixtureBackdropColor();
        root.backgroundColor=base;
        // The synthetic host explicitly owns the same space/components.
        root.layer.backgroundColor=base.CGColor;
        UIViewController *owner=[UIViewController new];owner.view=root;
        [self addChildViewController:owner];[self.view addSubview:root];[owner didMoveToParentViewController:self];
        UIWindow *window=root.window;
        UIWindowScene *scene=window.windowScene;
        UIButton *host=[UIButton buttonWithType:UIButtonTypeSystem];
        host.frame=CGRectMake(10,10,60,60);
        [host setTitle:@"DEMO" forState:UIControlStateNormal];
        [host addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
        [root addSubview:host];
        UIView *cover=[[UIView alloc]initWithFrame:root.bounds];cover.backgroundColor=UIColor.blackColor;cover.opaque=YES;
        [root addSubview:cover];
        NSArray *children=root.subviews.copy,*layers=root.layer.sublayers.copy;
        CGRect hostFrame=host.frame;NSSet *targets=host.allTargets;
        NSCAssert(root.window.isKeyWindow&&root.window.windowScene.activationState==UISceneActivationStateForegroundActive,@"Probe needs a real foreground fixture");
        NSCAssert(!YMCNativeGlassDiagnosticsAvailable()&&!YMCNativeGlassBackgroundProbeBegin(scene),@"Ordinary plist permitted backdrop probe");
        NSCAssert([root.layer.sublayers isEqualToArray:layers],@"Disabled probe wrote a layer");
        YMCNativeGlassTestBackgroundProbeEnable(YES);
        NSCAssert(!YMCNativeGlassBackgroundProbeBegin(nil),@"Nil arming scene permitted");
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Synthetic diagnostic arm failed");
        // Shared scene callback stops even before any player appearance.
        YMCNativeGlassTestBackgroundProbeWindowResigned(window);
        NSCAssert(YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==layers.count,@"Pre-appearance key handoff wrongly ended session");
        YMCNativeGlassTestBackgroundProbeSceneDeactivated(scene);
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==layers.count,@"Armed scene deactivation not respected");
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Rearm failed after scene departure");
        YMCNativeGlassTestBackgroundProbeAppear(owner);
        NSCAssert(root.layer.sublayers.count==layers.count+1,@"Synthetic owner appearance not admitted");
        YMCNativeGlassTestBackgroundProbeDisappear([UIViewController new]);
        NSCAssert(YMCNativeGlassBackgroundProbeRunning(),@"Unrelated owner stopped active session");
        YMCNativeGlassTestBackgroundProbeDisappear(owner);
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==layers.count,@"Owner departure left bottom layer");
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Rearm failed after owner departure");
        YMCNativeGlassTestBackgroundProbeAppear(owner);
        NSCAssert(root.layer.sublayers.count==layers.count+1,@"Synthetic owner appearance not admitted");
        YMCNativeGlassTestBackgroundProbeWindowResigned([UIWindow new]);
        NSCAssert(YMCNativeGlassBackgroundProbeRunning(),@"Unrelated window stopped active session");
        [root removeFromSuperview]; // owner.view.window is now nil
        YMCNativeGlassTestBackgroundProbeWindowResigned(window);
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==layers.count,@"Captured-window departure after detachment left bottom layer");
        [self.view addSubview:root];
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Synthetic diagnostic rearm failed");
        uint64_t oldGeneration=YMCNativeGlassTestBackgroundProbeGeneration();
        YMCNativeGlassTestBackgroundProbeReconcile(root);
        CAGradientLayer *gradient=(CAGradientLayer *)root.layer.sublayers.firstObject;
        NSCAssert([gradient isMemberOfClass:CAGradientLayer.class]&&root.layer.sublayers.count==layers.count+1&&
                  [root.subviews isEqualToArray:children]&&root.layer.sublayers.lastObject==cover.layer&&
                  CGRectEqualToRect(gradient.frame,root.bounds)&&gradient.zPosition==0,@"Probe must add only one bottom layer below opaque cover");
        NSCAssert([root hitTest:CGPointMake(30,30) withEvent:nil]==cover,@"Covered native hit-test changed");
        // The exact same child layers/actions stay above the layer.
        NSCAssert([[root.layer.sublayers subarrayWithRange:NSMakeRange(1,layers.count)] isEqualToArray:layers]&&
                  [root.backgroundColor isEqual:base]&&CGRectEqualToRect(host.frame,hostFrame)&&[host.allTargets isEqual:targets],
                  @"Probe altered host content, background or constraints");
        NSArray *colors=gradient.colors;
        NSCAssert(colors.count==2,@"Two equal-luminance stops required");
        double luminances[2]={0};
        for(NSUInteger i=0;i<2;i++){
            CGColorRef c=(__bridge CGColorRef)colors[i];
            NSCAssert(CGColorGetNumberOfComponents(c)==4,@"Linear RGBA stops expected");
            const CGFloat *v=CGColorGetComponents(c);
            luminances[i]=.2126*v[0]+.7152*v[1]+.0722*v[2];
        }
        NSCAssert(fabs(luminances[0]-Luminance(base))<1e-5&&fabs(luminances[1]-luminances[0])<1e-5,@"Probe changes source luminance");
        [cover removeFromSuperview];
        YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==2&&root.layer.sublayers.firstObject==gradient&&root.layer.sublayers.lastObject==host.layer&&
                  [root hitTest:CGPointMake(30,30) withEvent:nil]==host,@"Uncovered native hierarchy or hit-test changed");
        NSInteger taps=self.taps;[host sendActionsForControlEvents:UIControlEventTouchUpInside];NSCAssert(self.taps==taps+1,@"Native action changed");self.taps=taps;
        CGRect original=root.frame;root.frame=CGRectMake(original.origin.x,original.origin.y,original.size.width*.95,original.size.height*.95);
        YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(CGRectEqualToRect(gradient.frame,root.bounds)&&CGRectEqualToRect(host.frame,hostFrame),@"Probe resize changed host geometry");
        root.frame=original;
        UIView *other=[[UIView alloc]initWithFrame:self.view.bounds];other.backgroundColor=base;[self.view addSubview:other];
        YMCNativeGlassStyleTree(other);
        NSCAssert(other.layer.sublayers.count==0,@"Unobserved root styled by probe");
        [other removeFromSuperview];
        YMCNativeGlassBackgroundProbeStop();
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&gradient.superlayer==nil&&root.layer.sublayers.count==1&&root.layer.sublayers.firstObject==host.layer,@"Stop did not remove only owned layer");
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Rearm failed");
        uint64_t newGeneration=YMCNativeGlassTestBackgroundProbeGeneration();
        YMCNativeGlassTestBackgroundProbeReconcile(root);
        YMCNativeGlassTestBackgroundProbeExpire(oldGeneration);
        NSCAssert(YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==2,@"Old expiry erased current arm");
        YMCNativeGlassTestBackgroundProbeExpire(newGeneration);
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==1,@"Expiry left layer");
        // Invalid root/background/visibility and accessibility priorities.
        CALayer *hostCustom=[CALayer layer];[root.layer insertSublayer:hostCustom atIndex:0];
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==2&&root.layer.sublayers.firstObject==hostCustom,@"Custom host layer modified");
        [hostCustom removeFromSuperlayer];
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        CAGradientLayer *reordered=(CAGradientLayer *)root.layer.sublayers.firstObject;
        [root.layer insertSublayer:hostCustom atIndex:0]; // synthetic host adds below our layer
        YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(reordered.superlayer==nil&&root.layer.sublayers.count==2&&root.layer.sublayers.firstObject==hostCustom,
                  @"Host-added layer displaced ownership without retiring probe");
        [hostCustom removeFromSuperlayer];
        GlassAXProbeRoot *customRoot=[[GlassAXProbeRoot alloc]initWithFrame:root.bounds];customRoot.backgroundColor=base;
        [self.view addSubview:customRoot];
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(customRoot);
        NSCAssert(customRoot.layer.sublayers.count==0,@"Custom UIView root modified");
        [customRoot removeFromSuperview];
        root.backgroundColor=UIColor.clearColor;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&[root.backgroundColor isEqual:UIColor.clearColor],@"Transparent root forced opaque");
        // Both the resolved public color and raw CALayer color must have the
        // exact named nonlinear sRGB space/values. Reject explicit P3 and linear.
        for(NSString *spaceName in @[(__bridge NSString *)kCGColorSpaceDisplayP3,(__bridge NSString *)kCGColorSpaceLinearSRGB]){
            CGColorSpaceRef space=CGColorSpaceCreateWithName((__bridge CFStringRef)spaceName);
            CGColorRef unsupported=CGColorCreate(space,rgba);
            root.backgroundColor=[UIColor colorWithCGColor:unsupported];root.layer.backgroundColor=unsupported;
            NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
            NSCAssert(root.layer.sublayers.count==1&&CGColorEqualToColor(root.layer.backgroundColor,unsupported),@"Unsupported color converted or altered");
            CGColorRelease(unsupported);CGColorSpaceRelease(space);
        }
        root.backgroundColor=base;root.layer.backgroundColor=base.CGColor;
        root.layer.opacity=.5;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&root.layer.opacity==.5,@"Direct layer opacity ignored or changed");
        YMCNativeGlassBackgroundProbeStop();root.layer.opacity=1;
        root.layer.mask=[CALayer layer];
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&root.layer.mask!=nil,@"Layer mask ignored or changed");
        YMCNativeGlassBackgroundProbeStop();root.layer.mask=nil;
        root.superview.layer.sublayerTransform=CATransform3DMakeScale(.95,.95,1);
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&!CATransform3DIsIdentity(root.superview.layer.sublayerTransform),@"Ancestor transform ignored or changed");
        YMCNativeGlassBackgroundProbeStop();root.superview.layer.sublayerTransform=CATransform3DIdentity;
        UIView *clip=[[UIView alloc]initWithFrame:CGRectMake(original.origin.x,original.origin.y,original.size.width*.95,original.size.height)];
        clip.clipsToBounds=YES;[self.view addSubview:clip];[clip addSubview:root];root.frame=original;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&clip.clipsToBounds,@"Clipped ancestor ignored or altered");
        YMCNativeGlassBackgroundProbeStop();[self.view addSubview:root];[clip removeFromSuperview];root.frame=original;
        root.hidden=YES;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1,@"Hidden root modified");
        YMCNativeGlassBackgroundProbeStop();root.hidden=NO;
        root.frame=CGRectOffset(original,2*original.size.width,0);
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1,@"Offscreen root modified");
        YMCNativeGlassBackgroundProbeStop();root.frame=original;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        root.hidden=YES;YMCNativeGlassTestBackgroundProbeReconcile(root);
        NSCAssert(root.layer.sublayers.count==1&&!YMCNativeGlassBackgroundProbeRunning(),@"Visibility departure left layer");root.hidden=NO;
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        YMCNativeGlassTestSetReduceTransparency(YES);
        NSCAssert(root.layer.sublayers.count==1&&!YMCNativeGlassBackgroundProbeBegin(scene),@"Reduce Transparency left layer or permitted arm");
        YMCNativeGlassTestSetReduceTransparency(NO);
        YMCNativeGlassTestBackgroundProbeReduceMotion(YES);
        NSCAssert(!YMCNativeGlassBackgroundProbeBegin(scene),@"Reduce Motion permitted arm");
        YMCNativeGlassTestBackgroundProbeReduceMotion(NO);
        YMCNativeGlassTestBackgroundProbeContrast(YES);
        NSCAssert(!YMCNativeGlassBackgroundProbeBegin(scene),@"Increase Contrast permitted arm");
        YMCNativeGlassTestBackgroundProbeContrast(NO);
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(scene),@"Arm failed");YMCNativeGlassTestBackgroundProbeReconcile(root);
        YMCSetNativeGlassEnabled(NO);
        NSCAssert(!YMCNativeGlassBackgroundProbeRunning()&&root.layer.sublayers.count==1&&!YMCNativeGlassBackgroundProbeBegin(scene),@"Glass off left or permitted layer");
        YMCSetNativeGlassEnabled(YES);
        [owner willMoveToParentViewController:nil];[root removeFromSuperview];[owner removeFromParentViewController];
        YMCNativeGlassTestBackgroundProbeEnable(NO);
        NSCAssert(!YMCNativeGlassBackgroundProbeBegin(scene),@"Ordinary gate remained open");
    }
}
// The structural suite above still runs unchanged for before/after. This
// optional third launch captures one real foreground UIKit window three
// times, with the SAME synthetic host root and original passive controls.
- (void)buildBackdropCapture {
    NSArray<NSString *> *args=NSProcessInfo.processInfo.arguments;
    NSUInteger tokenIndex=[args indexOfObject:@"--backdrop-run-token"];
    NSCAssert(tokenIndex!=NSNotFound&&tokenIndex+1<args.count,@"Missing synthetic backdrop run token");
    NSString *token=args[tokenIndex+1];
    NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet];
    NSCAssert(token.length==32&&[token rangeOfCharacterFromSet:invalid].location==NSNotFound,@"Invalid synthetic backdrop run token");
    self.backdropCaptureRunToken=token;
    UIView *root=[[UIView alloc]initWithFrame:self.view.bounds];
    self.backdropCaptureColor=FixtureBackdropColor();
    root.backgroundColor=self.backdropCaptureColor;root.layer.backgroundColor=self.backdropCaptureColor.CGColor;
    [self.view addSubview:root];self.backdropCaptureRoot=root;self.backdropCaptureWindow=root.window;
    CGFloat w=root.bounds.size.width,h=root.bounds.size.height;
    NSCAssert(h>w&&w>=320&&h>=600,@"Backdrop capture requires a stable portrait iPhone viewport");
    UILabel *label=[[UILabel alloc]initWithFrame:CGRectMake(w*.10,h*.11,w*.80,h*.05)];
    label.text=@"Синтетический тест · фон A/B";label.textAlignment=NSTextAlignmentCenter;
    label.textColor=UIColor.whiteColor;label.font=[UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [root addSubview:label];
    // Deliberately opaque simple geometry, NOT album artwork or any media.
    UIView *art=[[UIView alloc]initWithFrame:CGRectMake(w*.18,h*.20,w*.64,h*.30)];
    art.backgroundColor=FixtureSRGBColor(.35,.48,.55);
    art.layer.cornerRadius=16;art.clipsToBounds=YES;art.opaque=YES;
    UIView *shape=[[UIView alloc]initWithFrame:CGRectMake(art.bounds.size.width*.30,art.bounds.size.height*.25,art.bounds.size.width*.40,art.bounds.size.width*.40)];
    shape.backgroundColor=FixtureSRGBColor(.78,.72,.40);shape.layer.cornerRadius=shape.bounds.size.width/2;
    [art addSubview:shape];[root addSubview:art];self.backdropCaptureArtwork=art;
    NSArray *ids=@[@"big_player_component_prev_button",@"big_player_component_play_pause_button",@"big_player_component_next_button"];
    NSArray *symbols=@[@"backward.end.fill",@"play.fill",@"forward.end.fill"];
    NSMutableArray *buttons=[NSMutableArray new],*frames=[NSMutableArray new],*targets=[NSMutableArray new],*actions=[NSMutableArray new];
    CGFloat edge=MIN(60,w*.17), midY=h*.63;
    for(NSUInteger i=0;i<ids.count;i++){
        UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
        button.frame=CGRectMake(w*(.26+.24*i)-edge/2,midY-edge/2,edge,edge);
        button.backgroundColor=FixtureSRGBColor(.88,.84,.25);
        button.layer.cornerRadius=edge/2;button.clipsToBounds=YES;button.opaque=YES;
        button.tintColor=UIColor.blackColor;
        [button setImage:[[UIImage systemImageNamed:symbols[i]] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
        button.accessibilityIdentifier=ids[i];
        [button addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
        [root addSubview:button];[buttons addObject:button];[frames addObject:[NSValue valueWithCGRect:button.frame]];
        [targets addObject:button.allTargets];NSArray<NSString *> *pressActions=[button actionsForTarget:self forControlEvent:UIControlEventTouchUpInside];
        NSCAssert(pressActions.count==1&&[pressActions.firstObject isEqual:NSStringFromSelector(@selector(press:))],@"Fixture original action missing");[actions addObject:pressActions];
    }
    self.backdropCaptureButtons=buttons;self.backdropCaptureFrames=frames;
    self.backdropCaptureTargets=targets;self.backdropCaptureActions=actions;
    [root layoutIfNeeded];
    self.backdropCaptureChildren=root.subviews.copy;self.backdropCaptureLayers=root.layer.sublayers.copy;
    NSCAssert(!YMCNativeGlassDiagnosticsAvailable()&&!YMCNativeGlassBackgroundProbeRunning()&&
              root.layer.sublayers.count==root.subviews.count,@"Synthetic capture must start from ordinary unmodified root");
    YMCNativeGlassTestSetReduceTransparency(NO);YMCSetNativeGlassEnabled(YES);
    // Keep this exact synthetic root idle for the disposable transport warm-up.
    // Actual off-before evidence/measurement starts at its canonical marker;
    // probe admission is deferred until its validated acknowledgment.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        [self.backdropCaptureRoot layoutIfNeeded];
        [self backdropCaptureMetadata:0];
        NSError *error=nil;
        NSCAssert([self.backdropCaptureRunToken writeToFile:[self backdropCapturePath:@"preflight.ready"] atomically:YES encoding:NSUTF8StringEncoding error:&error],
                   @"Backdrop preflight marker failed: %@",error);
        [self awaitBackdropStart:CACurrentMediaTime()+75];
    });
}
- (void)awaitBackdropStart:(CFTimeInterval)deadline {
    NSCAssert(CACurrentMediaTime()<deadline,@"Backdrop idle preflight handshake expired");
    NSString *path=[self backdropCapturePath:@"start.request"];
    if([[NSFileManager defaultManager] fileExistsAtPath:path]){
        NSString *request=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        NSCAssert([request isEqualToString:self.backdropCaptureRunToken]&&CACurrentMediaTime()<deadline,
                   @"Stale, invalid or late preflight start request");
        [self backdropCaptureMetadata:0];
        NSCAssert(CACurrentMediaTime()<deadline,@"Backdrop idle preflight validation exceeded deadline");
        [self advanceBackdropCapture:0];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self awaitBackdropStart:deadline];});
}
- (NSDictionary *)backdropCaptureMetadata:(NSUInteger)stage {
    UIView *root=self.backdropCaptureRoot;
    UIWindow *window=root.window;
    BOOL on=stage==1;
    NSCAssert(window&&window==self.backdropCaptureWindow&&window.isKeyWindow&&window.windowScene.activationState==UISceneActivationStateForegroundActive&&
              YMCNativeGlassBackgroundProbeRunning()==on&&[root.subviews isEqualToArray:self.backdropCaptureChildren]&&
              [root.backgroundColor isEqual:self.backdropCaptureColor]&&
              CGColorEqualToColor(root.layer.backgroundColor,self.backdropCaptureColor.CGColor),
              @"Backdrop capture lost the same active host root or original background");
    NSArray<CALayer *> *layers=root.layer.sublayers;
    if(on){
        NSCAssert(layers.count==self.backdropCaptureLayers.count+1&&
                  [layers.firstObject isMemberOfClass:CAGradientLayer.class]&&
                  CGRectEqualToRect(layers.firstObject.frame,root.bounds)&&
                  [[layers subarrayWithRange:NSMakeRange(1,self.backdropCaptureLayers.count)] isEqualToArray:self.backdropCaptureLayers],
                  @"On capture is not the actual owned bottom layer");
    }else NSCAssert([layers isEqualToArray:self.backdropCaptureLayers],@"Off capture left a layer or changed host layer order");
    NSMutableArray *buttonRects=[NSMutableArray new],*identifiers=[NSMutableArray new];
    NSInteger taps=self.taps;
    for(NSUInteger i=0;i<self.backdropCaptureButtons.count;i++){
        UIButton *button=self.backdropCaptureButtons[i];
        CGPoint p=[button convertPoint:CGPointMake(CGRectGetMidX(button.bounds),CGRectGetMidY(button.bounds)) toView:root];
        NSCAssert(CGRectEqualToRect(button.frame,self.backdropCaptureFrames[i].CGRectValue)&&
                  [button.allTargets isEqual:self.backdropCaptureTargets[i]]&&
                  [[button actionsForTarget:self forControlEvent:UIControlEventTouchUpInside] isEqualToArray:self.backdropCaptureActions[i]]&&
                  [root hitTest:p withEvent:nil]==button&&button.enabled&&button.userInteractionEnabled,
                  @"Actual original control hit target/actions/geometry changed");
        [button sendActionsForControlEvents:UIControlEventTouchUpInside];
        [buttonRects addObject:FixtureRectMetadata([button convertRect:CGRectInset(button.bounds,10,10) toView:window])];
        [identifiers addObject:button.accessibilityIdentifier];
    }
    NSCAssert(self.taps==taps+self.backdropCaptureButtons.count,@"Original fixture control actions not delivered");self.taps=taps;
    CGFloat w=root.bounds.size.width,h=root.bounds.size.height;
    CGRect background=[root convertRect:CGRectMake(w*.78,h*.78,w*.14,h*.10) toView:window];
    CGRect artwork=[self.backdropCaptureArtwork convertRect:CGRectInset(self.backdropCaptureArtwork.bounds,20,20) toView:window];
    NSDictionary *metadata=@{@"stage":@[@"off-before",@"on",@"off-after"][stage],@"runToken":self.backdropCaptureRunToken,@"probeRunning":@(on),
        @"viewport":FixtureRectMetadata(window.bounds),@"rootRect":FixtureRectMetadata([root convertRect:root.bounds toView:window]),
        @"backgroundRect":FixtureRectMetadata(background),@"artworkRect":FixtureRectMetadata(artwork),@"buttonRects":buttonRects,
        @"buttonIDs":identifiers,@"style":@(root.traitCollection.userInterfaceStyle),@"contrast":@(root.traitCollection.accessibilityContrast),
        @"displayScale":@(window.traitCollection.displayScale),@"contentSize":root.traitCollection.preferredContentSizeCategory};
    return metadata;
}
- (NSString *)backdropCapturePath:(NSString *)suffix {
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:[@"backdrop-" stringByAppendingString:suffix]];
}
- (void)advanceBackdropCapture:(NSUInteger)stage {
    if(stage==1){
        // Stage 1 can only be reached after the validated baseline ACK.
        YMCNativeGlassTestBackgroundProbeEnable(YES);
        NSCAssert(YMCNativeGlassBackgroundProbeBegin(self.backdropCaptureRoot.window.windowScene),@"Backdrop capture could not arm actual probe");
        YMCNativeGlassTestBackgroundProbeReconcile(self.backdropCaptureRoot);
    }else if(stage==2)YMCNativeGlassBackgroundProbeStop();
    // Disable Actions are intrinsic to the real probe. A bounded main-loop
    // settle precedes the ready marker; the shell captures the window.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        [self.backdropCaptureRoot layoutIfNeeded];
        NSDictionary *metadata=[self backdropCaptureMetadata:stage];
        NSError *error=nil;
        NSData *bytes=[NSJSONSerialization dataWithJSONObject:metadata options:NSJSONWritingPrettyPrinted error:&error];
        NSString *name=metadata[@"stage"];
        NSString *path=[self backdropCapturePath:[name stringByAppendingString:@".ready.json"]];
        NSCAssert(bytes&&[bytes writeToFile:path options:NSDataWritingAtomic error:&error],@"Backdrop capture marker failed: %@",error);
        // Only the pre-arm baseline may allow slower simulator screenshot
        // transport. The actual probe's armed and restoration windows stay unchanged.
        [self awaitBackdropAck:stage deadline:CACurrentMediaTime()+(stage==0?24:12)];
    });
}
- (void)awaitBackdropAck:(NSUInteger)stage deadline:(CFTimeInterval)deadline {
    NSString *name=@[@"off-before",@"on",@"off-after"][stage];
    NSCAssert(CACurrentMediaTime()<deadline,@"Backdrop capture handshake expired");
    NSString *ack=[self backdropCapturePath:[name stringByAppendingString:@".ack"]];
    if([[NSFileManager defaultManager] fileExistsAtPath:ack]){
        NSString *request=[NSString stringWithContentsOfFile:ack encoding:NSUTF8StringEncoding error:nil];
        NSCAssert([request isEqualToString:self.backdropCaptureRunToken]&&CACurrentMediaTime()<deadline,
                   @"Stale, invalid or late backdrop stage acknowledgment");
        // Recheck the same state and hit/actions after actual full-window capture.
        [self backdropCaptureMetadata:stage];
        NSCAssert(CACurrentMediaTime()<deadline,@"Backdrop stage validation exceeded deadline");
        if(stage<2){[self advanceBackdropCapture:stage+1];return;}
        YMCNativeGlassTestBackgroundProbeEnable(NO);
        NSError *error=nil;
        NSString *result=[@"PASS same-window backdrop off/on/off with original native fixture controls\n" stringByAppendingString:self.backdropCaptureRunToken];
        NSCAssert([result writeToFile:[self backdropCapturePath:@"complete"] atomically:YES encoding:NSUTF8StringEncoding error:&error],@"Backdrop completion marker failed: %@",error);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self awaitBackdropAck:stage deadline:deadline];});
}
- (void)startBackdropCaptureWhenForeground:(CFTimeInterval)deadline {
    if(@available(iOS 26.0,*)){
        if(self.view.window.isKeyWindow&&self.view.window.windowScene.activationState==UISceneActivationStateForegroundActive){
            [self.view layoutIfNeeded];[self buildBackdropCapture];return;
        }
        NSCAssert(CACurrentMediaTime()<deadline,@"No foreground scene for backdrop capture");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self startBackdropCaptureWhenForeground:deadline];});
    }else NSCAssert(NO,@"Backdrop capture requires iOS 26");
}
- (void)completePreviewWithMode:(BOOL)after attempts:(NSUInteger)attempts {
    if(@available(iOS 26.0,*)){
        if((!self.view.window.isKeyWindow||self.view.window.windowScene.activationState!=UISceneActivationStateForegroundActive)&&attempts<20){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self completePreviewWithMode:after attempts:attempts+1];});return;
        }
        [self checkBackgroundProbe];
    }
    if(after){YMCSetNativeGlassEnabled(YES);YMCNativeGlassStyleTree(self.view);}else YMCSetNativeGlassEnabled(NO);
    NSString *marker=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/glass-test-passed"];
    [[NSFileManager defaultManager] createDirectoryAtPath:marker.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    [@"PASS: original targets/actions/frames/titles/images, unknown control, restoration; verified player setting scope, repeat/shuffle/lyrics, disabled/selected, no timeline/custom image/nested lens, stale config material ownership; bounded exact row/AX diagnostics, 100 visits/99 getters, depth-14 array never enumerated, exact scoped content class/viewport/AX evidence without reading text, fixed root/UIView-id coverage and capped AX retry, no insertion or unknown labels; diagnostic-only background probe bottom-layer ownership, covered/uncovered hit-test, same-luminance named-sRGB endpoints, resize, expire/rearm, owner/window/armed-scene lifecycle, root/layer/ancestor/color/visibility/accessibility and ordinary gates; switch target, accessibility state/activation, label activation, disabled state and rapid taps; contrast roles, opaque matte fallback, native policy restore without changing preference; Dynamic Type font, multiline actions, pair and switch reflow, status chip; import status and busy button" writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
- (void)viewDidAppear:(BOOL)animated{
    [super viewDidAppear:animated];if(self.ran)return;self.ran=YES;
    if([NSProcessInfo.processInfo.arguments containsObject:@"--backdrop-capture"]){[self startBackdropCaptureWhenForeground:CACurrentMediaTime()+3];return;}
    [self.view layoutIfNeeded];
    M3Switch *sw=self.testSwitch;
    NSCAssert(sw.bounds.size.height>=44 && sw.bounds.size.width>=44,@"switch target too small");
    NSCAssert([sw pointInside:CGPointMake(26,42) withEvent:nil],@"bottom of target must respond");
    NSCAssert(sw.isAccessibilityElement && [sw.accessibilityValue isEqual:@"Выключено"],@"accessible initial state missing");
    NSCAssert([sw accessibilityActivate] && sw.on && self.switchChanges==1 && [sw.accessibilityValue isEqual:@"Включено"],@"accessible activation failed");
    [sw toggleFromLabel];
    NSCAssert(!sw.on && self.switchChanges==2,@"label activation failed");
    sw.enabled=NO;
    NSCAssert(![sw accessibilityActivate] && !sw.on && self.switchChanges==2,@"disabled switch activated");
    sw.enabled=YES;
    [sw sendActionsForControlEvents:UIControlEventTouchUpInside];
    [sw sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!sw.on && self.switchChanges==4,@"rapid touch actions lost state");
    for(NSNumber *style in @[@(UIUserInterfaceStyleLight),@(UIUserInterfaceStyleDark)]){
        UITraitCollection *t=[UITraitCollection traitCollectionWithUserInterfaceStyle:style.integerValue];
        for(NSArray *pair in @[@[@"good",@"onGood"],@[@"goodContainer",@"onGoodContainer"],@[@"warnContainer",@"onWarnContainer"],@[@"errorContainer",@"onErrorContainer"],@[@"surfaceContainerHigh",@"onSurface"],@[@"primary",@"onPrimary"]])
            NSCAssert(Contrast(M3(pair[0]),M3(pair[1]),t)>=4.5,@"text contrast below 4.5:1");
    }
    UIVisualEffectView *capsule=M3GlassCapsule(),*panel=M3GlassPanel(22);
    capsule.frame=CGRectMake(10,10,160,44); panel.frame=CGRectMake(10,70,200,90);
    [self.view addSubview:capsule]; [self.view addSubview:panel];
    M3GlassTint(panel,M3(@"goodContainer"),.55);
    for(UIVisualEffectView *view in @[capsule,panel]){
        M3GlassTestSetReduceTransparency(view,YES);[view layoutIfNeeded];
        CGFloat r,g,b,a;
        NSCAssert(view.effect==nil && [view.contentView.backgroundColor getRed:&r green:&g blue:&b alpha:&a] && a>.99,@"opaque material required");
        NSCAssert(view.clipsToBounds && view.layer.borderWidth>0,@"matte shape or edge missing");
        M3GlassTestSetReduceTransparency(view,NO);
        NSCAssert(view.effect!=nil && [view.contentView.backgroundColor isEqual:UIColor.clearColor],@"normal material not restored");
        [view removeFromSuperview];
    }
    // Exercise the same opt-in settings components used by the real sheet.
    UITraitCollection *standard=[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryLarge];
    UITraitCollection *largest=[UITraitCollection traitCollectionWithPreferredContentSizeCategory:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge];
    NSCAssert(M3SettingsFont(@"bodyMedium",largest).pointSize>M3SettingsFont(@"bodyMedium",standard).pointSize,@"Dynamic Type metrics did not scale");
    UILabel *settingLabel=M3SettingsLabel(@"bodyMedium",@"onSurfaceVariant",@"Поддержка крупного текста");
    NSCAssert(settingLabel.adjustsFontForContentSizeCategory && settingLabel.numberOfLines==0,@"settings labels must scale and wrap");
    M3Button *first=[M3Button button:@"Проверка" style:M3ButtonTonal symbol:@"checkmark.seal"];
    M3Button *second=[M3Button button:@"Обновить" style:M3ButtonTonal symbol:@"arrow.clockwise"];
    [first addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *settingsPair=[[UIStackView alloc] initWithArrangedSubviews:@[first,second]];
    settingsPair.spacing=8;
    M3FitSettingsPair(settingsPair,320,standard);
    NSCAssert(settingsPair.axis==UILayoutConstraintAxisHorizontal,@"normal pair should remain horizontal");
    M3FitSettingsPair(settingsPair,200,largest);
    NSCAssert(settingsPair.axis==UILayoutConstraintAxisVertical && settingsPair.distribution==UIStackViewDistributionFill,@"large settings pair did not reflow");
    CGSize pairFit=[settingsPair systemLayoutSizeFittingSize:CGSizeMake(200,0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    settingsPair.frame=CGRectMake(0,0,200,pairFit.height);
    [settingsPair layoutIfNeeded];
    for(M3Button *button in settingsPair.arrangedSubviews) {
        NSCAssert(button.bounds.size.height>44 && button.titleLabel.numberOfLines==0,@"large button must grow and wrap");
        NSCAssert(CGRectContainsRect(CGRectInset(button.bounds,-1,-1),button.titleLabel.frame),@"button text escapes bounds");
        NSCAssert(button.titleLabel.font.pointSize>M3Font(@"labelLarge").pointSize,@"button font did not scale");
    }
    NSInteger beforeTap=self.taps;
    [first sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(self.taps==beforeTap+1,@"settings button actions changed");
    self.taps=beforeTap;
    M3FitSettingsPair(settingsPair,320,standard);
    NSCAssert(settingsPair.axis==UILayoutConstraintAxisHorizontal,@"normal layout did not restore");
    M3Chip *longChip=[M3Chip chip:@"Версия 823 не проверена" style:M3ChipError];
    CGFloat oldHeight=longChip.intrinsicContentSize.height;
    [longChip fitSettingsWidth:180 traits:largest];
    NSCAssert(longChip.intrinsicContentSize.width<=180 && longChip.intrinsicContentSize.height>oldHeight,@"status chip must wrap without clipping");
    M3Switch *rowSwitch=[M3Switch new];
    UIStackView *textColumn=[[UIStackView alloc] initWithArrangedSubviews:@[settingLabel]];
    textColumn.axis=UILayoutConstraintAxisVertical;
    UIStackView *settingRow=[[UIStackView alloc] initWithArrangedSubviews:@[textColumn,rowSwitch]];
    settingRow.layoutMarginsRelativeArrangement=YES;
    [rowSwitch.widthAnchor constraintEqualToConstant:52].active=YES;
    [rowSwitch.heightAnchor constraintEqualToConstant:44].active=YES;
    M3FitSettingsSwitchRow(settingRow,YES);
    NSCAssert(settingRow.axis==UILayoutConstraintAxisVertical,@"switch row must reflow");
    M3FitSettingsSwitchRow(settingRow,NO);
    NSCAssert(settingRow.axis==UILayoutConstraintAxisHorizontal,@"switch row must restore");
    M3Button *importButton=[M3Button button:@"Импорт базы текстов" style:M3ButtonOutlined symbol:@"square.and.arrow.down"];
    M3ImportStatusView *importStatus=[M3ImportStatusView new];
    YMCImportPresentation state={0};
    M3ApplyImportPresentation(importButton,importStatus,state,nil);
    NSCAssert(importButton.enabled&&importStatus.hidden,@"idle import state incorrect");
    uint64_t token=YMCImportBegin(&state);
    M3ApplyImportPresentation(importButton,importStatus,state,nil);
    NSCAssert(!importButton.enabled&&!importStatus.hidden&&!importStatus.spinner.isAnimating,@"picker busy state incorrect");
    NSCAssert(YMCImportPicked(&state,token),@"picker transition failed");
    M3ApplyImportPresentation(importButton,importStatus,state,nil);
    NSCAssert(!importButton.enabled&&[importStatus.messageLabel.text hasPrefix:@"Импортирую"],@"reading status not shown");
    if(!UIAccessibilityIsReduceMotionEnabled())NSCAssert(importStatus.spinner.isAnimating,@"reading spinner missing");
    NSCAssert(YMCImportFinish(&state,token,NO),@"completion transition failed");
    M3ApplyImportPresentation(importButton,importStatus,state,@"Файл больше 25 МБ.");
    NSCAssert(importButton.enabled&&!importStatus.hidden&&!importStatus.spinner.isAnimating&&[importStatus.messageLabel.text isEqualToString:@"Файл больше 25 МБ."],@"failure status not retained");
    YMCNativeGlassTestSetReduceTransparency(NO);
    NSArray *args=NSProcessInfo.processInfo.arguments;BOOL after=[args containsObject:@"--after"];
    NSMutableArray *frames=[NSMutableArray array],*configs=[NSMutableArray array],*actions=[NSMutableArray array];
    for(UIButton *b in self.targets){[frames addObject:[NSValue valueWithCGRect:b.frame]];[configs addObject:b.configuration];[actions addObject:b.allTargets];}
    YMCSetNativeGlassEnabled(NO);YMCSetNativeGlassEnabled(YES);YMCNativeGlassStyleTree(self.view);YMCNativeGlassStyleTree(self.view);
    if(@available(iOS 26.0,*)){
        for(NSUInteger i=0;i<self.targets.count;i++){
            UIButton *b=self.targets[i];UIButtonConfiguration *old=configs[i];
            NSArray *materials=[b.subviews filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(UIView *v,NSDictionary *bindings){
                return [v isKindOfClass:UIVisualEffectView.class]&&[((UIVisualEffectView *)v).effect isKindOfClass:UIGlassEffect.class];
            }]];
            NSCAssert(materials.count==1,@"allowlisted button must gain exactly one native glass view");
            UIVisualEffectView *material=materials.firstObject;
            NSCAssert(material.clipsToBounds&&fabs(material.layer.cornerRadius-MIN(b.bounds.size.width,b.bounds.size.height)/2)<.01,@"glass must preserve capsule shape");
            NSCAssert(!material.userInteractionEnabled,@"glass must not intercept taps");
            NSCAssert(CGRectEqualToRect(b.frame,[frames[i] CGRectValue]),@"frame changed");
            NSCAssert([b.allTargets isEqual:actions[i]],@"target/action changed");
            NSCAssert((!old.title&&!b.configuration.title)||[old.title isEqual:b.configuration.title],@"title changed");
            NSCAssert([old.image isEqual:b.configuration.image],@"image changed");
            [b sendActionsForControlEvents:UIControlEventTouchUpInside];
        }
        NSCAssert(self.taps==self.targets.count,@"original actions must still fire");
        for(UIView *v in self.unknown.subviews)NSCAssert(![v isKindOfClass:UIVisualEffectView.class]||![((UIVisualEffectView *)v).effect isKindOfClass:UIGlassEffect.class],@"unknown button modified");
    }
    UIButton *wave=self.targets[8];UIButtonConfiguration *updated=wave.configuration;updated.title=@"Моя волна · state";wave.configuration=updated;
    YMCSetNativeGlassEnabled(NO);
    NSCAssert([wave.configuration.title isEqual:@"Моя волна · state"],@"native state update must survive restoration");
    UIButtonConfiguration *normal=wave.configuration;normal.title=@"Моя волна";wave.configuration=normal;
    for(NSUInteger i=0;i<self.targets.count;i++){
        UIButton *b=self.targets[i];UIButtonConfiguration *old=configs[i];NSCAssert([b.configuration.baseBackgroundColor isEqual:old.baseBackgroundColor],@"original fill not restored");
        if(@available(iOS 26.0,*))for(UIView *v in b.subviews)NSCAssert(![v isKindOfClass:UIVisualEffectView.class]||![((UIVisualEffectView *)v).effect isKindOfClass:UIGlassEffect.class],@"glass not removed when disabled");
    }
    YMCSetNativeGlassEnabled(YES);YMCNativeGlassStyleTree(self.view);
    YMCNativeGlassTestSetReduceTransparency(YES);
    NSCAssert(YMCNativeGlassEnabled(),@"system policy must not rewrite preference");
    for(UIButton *b in self.targets)NSCAssert(AddedGlassCount(b)==0,@"reduced transparency left a native overlay");
    YMCNativeGlassTestSetReduceTransparency(NO);
    if(@available(iOS 26.0,*))for(UIButton *b in self.targets)NSCAssert(AddedGlassCount(b)==1,@"native glass not restored after accessibility change");
    [self checkMiniMaterialOwnership];
    [self checkScopedPlayerMaterials];
    [self checkBoundedPlayerDiagnostics];
    [self completePreviewWithMode:after attempts:0];
}
@end
@interface GlassPreviewScene : UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation GlassPreviewScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if(![scene isKindOfClass:UIWindowScene.class])return;
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];self.window.rootViewController=[GlassFixture new];[self.window makeKeyAndVisible];
}
@end
@interface GlassPreviewApp : UIResponder<UIApplicationDelegate>@end
@implementation GlassPreviewApp
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];config.delegateClass=GlassPreviewScene.class;return config;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(GlassPreviewApp.class));}}
