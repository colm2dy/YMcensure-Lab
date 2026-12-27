#import "YMCPlayerView.h"
#import "YMCTransportMath.h"
#import "YMCLayoutMetrics.h"
#import "YMCBackdropTone.h"
#import <QuartzCore/QuartzCore.h>

@implementation YMCPlayerState
- (id)copyWithZone:(NSZone *)zone {
    YMCPlayerState *s=[[[self class] allocWithZone:zone] init];
    s.itemID=self.itemID; s.title=self.title; s.artist=self.artist; s.artwork=self.artwork; s.lyrics=self.lyrics; s.activeLyricsRange=self.activeLyricsRange;
    s.playing=self.playing;s.lyricsVisible=self.lyricsVisible; s.shuffle=self.shuffle; s.seekable=self.seekable; s.repeat=self.repeat; s.duration=self.duration;
    s.elapsed=self.elapsed; s.availableActions=self.availableActions; return s;
}
- (instancetype)init { if ((self=[super init])) { _itemID=@""; _title=@""; _artist=@""; _availableActions=[NSIndexSet indexSet]; _activeLyricsRange=NSMakeRange(NSNotFound,0); } return self; }
@end

static UIStackView *Stack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *s=[[UIStackView alloc] initWithArrangedSubviews:views]; s.axis=axis; s.spacing=spacing; return s;
}
static void Fill(UIView *parent, UIView *child, CGFloat pad) {
    [parent addSubview:child]; child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:pad],
        [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-pad],
        [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:pad],
        [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-pad]]];
}
static void CenterSize(UIView *parent,UIView *child,CGFloat w,CGFloat h) {
    [parent addSubview:child]; child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[[child.centerXAnchor constraintEqualToAnchor:parent.centerXAnchor], [child.centerYAnchor constraintEqualToAnchor:parent.centerYAnchor], [child.widthAnchor constraintEqualToConstant:w], [child.heightAnchor constraintEqualToConstant:h]]];
}
static UILabel *Text(UIFontTextStyle style, UIColor *color) {
    UILabel *l=[UILabel new]; l.font=[UIFont preferredFontForTextStyle:style]; l.adjustsFontForContentSizeCategory=NO; l.textColor=color; l.numberOfLines=0; return l;
}
static NSString *Clock(double s) { char out[32]; ymc_clock(out,sizeof out,s); return [NSString stringWithUTF8String:out]; }
static UIColor *White(CGFloat opacity) { return [UIColor colorWithWhite:1 alpha:opacity]; }

// Generate a tiny, graded and blurred field from artwork explicitly provided by the host.
// The field is cached against image identity, so render-on-playback-tick never resamples it.
static UIImage *ArtworkField(UIImage *image) {
    if (!image.CGImage) return nil;
    enum {n=YMC_BG_DIM,bytes=n*n*4}; uint8_t src[bytes]={0},temp[bytes]={0},blurred[bytes]={0};
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(src,n,n,8,n*4,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    if(!ctx){CGColorSpaceRelease(rgb);return nil;}
    CGContextSetRGBFillColor(ctx,.15,.13,.20,1); CGContextFillRect(ctx,CGRectMake(0,0,n,n));
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);
    CGContextDrawImage(ctx,CGRectMake(0,0,n,n),image.CGImage); CGContextRelease(ctx);
    ymc_blur_pass(src,temp,n,YMC_BG_BLUR,false); ymc_blur_pass(temp,blurred,n,YMC_BG_BLUR,true);
    for(int i=0;i<bytes;i+=4)ymc_grade(blurred[i]/255.f,blurred[i+1]/255.f,blurred[i+2]/255.f,&src[i]);
    CFDataRef data=CFDataCreate(kCFAllocatorDefault,src,bytes); CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);
    CGImageRef graded=CGImageCreate(n,n,8,32,n*4,rgb,kCGImageAlphaLast|kCGBitmapByteOrder32Big,provider,NULL,true,kCGRenderingIntentDefault);
    UIImage *result=graded?[UIImage imageWithCGImage:graded scale:1 orientation:image.imageOrientation]:nil;
    if(graded)CGImageRelease(graded); CGDataProviderRelease(provider); CFRelease(data); CGColorSpaceRelease(rgb); return result;
}

// UIKit still owns slider touch tracking, AX increment/decrement and events.
// A transparent 26pt thumb keeps the physical handle; the two slim layers draw the visual only.
@interface YMCScrubber : UISlider
@property(nonatomic) BOOL previewing;
@end
@implementation YMCScrubber {
    CALayer *_rail,*_fill;
    BOOL _previewing;
}
@synthesize previewing=_previewing;
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        UIGraphicsImageRendererFormat *f=[UIGraphicsImageRendererFormat defaultFormat]; f.opaque=NO; f.scale=2;
        UIImage *blank=[[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(26,26) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c){}];
        UIImage *track=[[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(2,2) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c){}];
        for(NSNumber *state in @[@(UIControlStateNormal),@(UIControlStateHighlighted),@(UIControlStateDisabled)]){
            [self setThumbImage:blank forState:state.unsignedIntegerValue]; [self setMinimumTrackImage:track forState:state.unsignedIntegerValue]; [self setMaximumTrackImage:track forState:state.unsignedIntegerValue];
        }
        _rail=[CALayer layer];_fill=[CALayer layer];_rail.masksToBounds=YES;[_rail addSublayer:_fill];[self.layer addSublayer:_rail];
        self.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
    } return self;
}
- (CGRect)trackRectForBounds:(CGRect)bounds { return CGRectMake(0,CGRectGetMidY(bounds)-3,bounds.size.width,6); }
- (CGRect)thumbRectForBounds:(CGRect)bounds trackRect:(CGRect)rect value:(float)value {
    float unit=fmaxf(0,fminf(1,(value-self.minimumValue)/fmaxf(.0001f,self.maximumValue-self.minimumValue)));
    CGFloat x=CGRectGetMinX(rect)+CGRectGetWidth(rect)*unit;
    return CGRectMake(x-13,CGRectGetMidY(bounds)-13,26,26);
}
- (void)setValue:(float)value { [super setValue:value]; [self setNeedsLayout]; }
- (void)setValue:(float)value animated:(BOOL)animated { [super setValue:value animated:animated]; [self setNeedsLayout]; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; [self setNeedsLayout]; }
- (void)setPreviewing:(BOOL)p { _previewing=p;[self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];[CATransaction begin];[CATransaction setDisableActions:YES];
    CGFloat h=_previewing?YMC_TRACK_DRAG:YMC_TRACK_REST,w=self.bounds.size.width;
    _rail.frame=CGRectMake(0,CGRectGetMidY(self.bounds)-h/2,w,h);_rail.cornerRadius=h/2;
    _rail.backgroundColor=White(self.enabled?.26:.12).CGColor;
    _fill.frame=CGRectMake(0,0,w*fmax(0,fmin(1,self.value)),h);_fill.cornerRadius=_previewing?h/2:0;
    _fill.backgroundColor=White(self.enabled?.87:.35).CGColor;[CATransaction commit];
}
@end

@implementation YMCPlayerView {
    UIImageView *_field;
    CAGradientLayer *_back;
    UIScrollView *_scroll;
    UIStackView *_all, *_body, *_info;
    UIView *_stage, *_artShadow, *_top, *_spacer;
    UIImageView *_art;
    UITextView *_lines;
    UILabel *_title, *_artist, *_elapsed, *_remaining;
    UIFont *_lyricFont;
    NSString *_shownLyrics;
    NSRange _shownLine;
    YMCScrubber *_slider;
    NSMutableDictionary<NSNumber *,UIButton *> *_buttons;
    NSMutableDictionary<NSNumber *,UIVisualEffectView *> *_glasses;
    YMCPlayerState *_state;
    NSString *_dragItemID;
    BOOL _scrubbing, _wide;
    NSLayoutConstraint *_square, *_wideWidth, *_contentWidth, *_contentBottom, *_fitHeight, *_transportHeight, *_actionHeight;
    UIImage *_previousArtwork;
    UIView *_progress,*_transport,*_actions;
    }
- (instancetype)initWithFrame:(CGRect)frame { if ((self=[super initWithFrame:frame])) [self build]; return self; }
- (instancetype)initWithCoder:(NSCoder *)coder { if ((self=[super initWithCoder:coder])) [self build]; return self; }

- (UIButton *)button:(YMCPlayerAction)a symbol:(NSString *)symbol title:(NSString *)name size:(CGFloat)size {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem]; b.tag=a; b.tintColor=White(.96);
    b.accessibilityLabel=name; b.accessibilityIdentifier=[NSString stringWithFormat:@"ymc.action.%ld",(long)a];
    if (symbol.length) { [b setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium] forImageInState:UIControlStateNormal]; [b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal]; }
    else if(a==YMCPlayerActionYMC) { [b setTitle:@"YMC" forState:UIControlStateNormal]; b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];[b setTitleColor:White(.88) forState:UIControlStateNormal]; }
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES; [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    _buttons[@(a)]=b; b.enabled=NO; return b;
}
- (UIView *)glassButton:(YMCPlayerAction)a symbol:(NSString *)symbol title:(NSString *)name size:(CGFloat)size {
    UIView *holder=[UIView new]; holder.isAccessibilityElement=NO;
    UIVisualEffectView *material=[[UIVisualEffectView alloc] initWithEffect:nil];material.userInteractionEnabled=NO;
    material.layer.cornerRadius=YMC_GLASS_SIZE/2;material.layer.cornerCurve=kCACornerCurveContinuous;material.clipsToBounds=YES;
    CenterSize(holder,material,YMC_GLASS_SIZE,YMC_GLASS_SIZE);_glasses[@(a)]=material;
    // Queue is always affordant; secondary modes only show a quiet glass selection marker when on.
    material.hidden=a!=YMCPlayerActionQueue;
    UIButton *b=[self button:a symbol:symbol title:name size:size]; Fill(holder,b,0); return holder;
}
- (void)build {
    _buttons=[NSMutableDictionary dictionary];_glasses=[NSMutableDictionary dictionary];self.backgroundColor=[UIColor colorWithRed:.23 green:.24 blue:.32 alpha:1];
    _field=[UIImageView new];_field.contentMode=UIViewContentModeScaleAspectFill;_field.clipsToBounds=YES;_field.userInteractionEnabled=NO;Fill(self,_field,0);
    _back=[CAGradientLayer layer];_back.startPoint=CGPointMake(.2,0);_back.endPoint=CGPointMake(.85,1);
    _back.colors=@[(id)[UIColor colorWithRed:.48 green:.28 blue:.37 alpha:1].CGColor,(id)[UIColor colorWithRed:.20 green:.24 blue:.35 alpha:1].CGColor];
    [_field.layer addSublayer:_back];
    _scroll=[UIScrollView new];_scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator=NO;[self addSubview:_scroll];_scroll.translatesAutoresizingMaskIntoConstraints=NO;
    UILayoutGuide *safe=self.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],[_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],[_scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor]]];
    _top=[UIView new];[_top.heightAnchor constraintEqualToConstant:44].active=YES;
    UIButton *grip=[self button:YMCPlayerActionCollapse symbol:@"" title:@"Свернуть плеер" size:0];CenterSize(_top,grip,88,44);
    UIView *gripMark=[UIView new];gripMark.userInteractionEnabled=NO;gripMark.layer.cornerRadius=YMC_GRIP_HEIGHT/2;gripMark.backgroundColor=White(.47);CenterSize(grip,gripMark,YMC_GRIP_WIDTH,YMC_GRIP_HEIGHT);
    _stage=[UIView new];_artShadow=[UIView new];Fill(_stage,_artShadow,0);
    _artShadow.layer.shadowColor=UIColor.blackColor.CGColor;_artShadow.layer.shadowOpacity=.20;_artShadow.layer.shadowRadius=18;_artShadow.layer.shadowOffset=CGSizeMake(0,8);
    _art=[UIImageView new];_art.accessibilityIdentifier=@"ymc.content.artwork";_art.backgroundColor=White(.07);_art.contentMode=UIViewContentModeScaleAspectFill;
    _art.layer.cornerRadius=YMC_COVER_RADIUS;_art.layer.cornerCurve=kCACornerCurveContinuous;_art.clipsToBounds=YES;_art.isAccessibilityElement=NO;Fill(_artShadow,_art,0);
    _lines=[UITextView new];_lines.editable=NO;_lines.selectable=NO;_lines.backgroundColor=UIColor.clearColor;_lines.showsVerticalScrollIndicator=NO;
    _lines.textColor=White(.96);_lines.adjustsFontForContentSizeCategory=NO;_lines.textContainer.lineFragmentPadding=0;_lines.textContainerInset=UIEdgeInsetsMake(9,8,16,8);
    _lines.accessibilityIdentifier=@"ymc.content.lyrics";_lines.hidden=YES;Fill(_stage,_lines,0);
    _title=Text(UIFontTextStyleHeadline,White(1));_title.accessibilityTraits|=UIAccessibilityTraitHeader;_title.accessibilityIdentifier=@"ymc.track.title";
    _artist=Text(UIFontTextStyleBody,White(.82));UIStackView *meta=Stack(@[_title,_artist],UILayoutConstraintAxisVertical,2);
    UIView *queue=[self glassButton:YMCPlayerActionQueue symbol:@"list.bullet" title:@"Очередь воспроизведения" size:20];[queue.widthAnchor constraintEqualToConstant:44].active=YES;[queue.heightAnchor constraintEqualToConstant:44].active=YES;
    UIStackView *metaRow=Stack(@[meta,queue],UILayoutConstraintAxisHorizontal,12);metaRow.alignment=UIStackViewAlignmentCenter;
    _slider=[[YMCScrubber alloc]initWithFrame:CGRectZero];_slider.minimumValue=0;_slider.maximumValue=1;
    _slider.accessibilityLabel=@"Позиция воспроизведения";_slider.accessibilityIdentifier=@"ymc.transport.seek";[_slider.heightAnchor constraintEqualToConstant:44].active=YES;_slider.enabled=NO;
    [_slider addTarget:self action:@selector(startSeek:) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(changeSeek:) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(finishSeek:) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside];
    [_slider addTarget:self action:@selector(cancelSeek:) forControlEvents:UIControlEventTouchCancel];
    _elapsed=Text(UIFontTextStyleCaption2,White(.82));_remaining=Text(UIFontTextStyleCaption2,_elapsed.textColor);_remaining.textAlignment=NSTextAlignmentRight;
    _elapsed.isAccessibilityElement=NO;_remaining.isAccessibilityElement=NO;
    UIStackView *times=Stack(@[_elapsed,_remaining],UILayoutConstraintAxisHorizontal,8);times.distribution=UIStackViewDistributionFillEqually;
    UIStackView *progress=Stack(@[_slider,times],UILayoutConstraintAxisVertical,0);_progress=progress;
    UIStackView *transport=Stack(@[[self button:YMCPlayerActionPrevious symbol:@"backward.fill" title:@"Предыдущий трек" size:YMC_TRANSPORT_GLYPH],[self button:YMCPlayerActionPlayPause symbol:@"play.fill" title:@"Воспроизвести" size:YMC_PLAY_GLYPH],[self button:YMCPlayerActionNext symbol:@"forward.fill" title:@"Следующий трек" size:YMC_TRANSPORT_GLYPH]],UILayoutConstraintAxisHorizontal,2);transport.distribution=UIStackViewDistributionFillEqually;
    _transport=transport;_transportHeight=[transport.heightAnchor constraintEqualToConstant:76];_transportHeight.active=YES;
    UIStackView *actions=Stack(@[[self glassButton:YMCPlayerActionRepeat symbol:@"repeat" title:@"Повтор" size:YMC_ACTION_GLYPH],[self glassButton:YMCPlayerActionLyrics symbol:@"quote.bubble" title:@"Текст" size:YMC_ACTION_GLYPH],[self glassButton:YMCPlayerActionYMC symbol:@"" title:@"YMC" size:15],[self glassButton:YMCPlayerActionShuffle symbol:@"shuffle" title:@"Перемешать" size:YMC_ACTION_GLYPH]],UILayoutConstraintAxisHorizontal,0);actions.distribution=UIStackViewDistributionFillEqually;
    _actions=actions;_actionHeight=[actions.heightAnchor constraintEqualToConstant:50];_actionHeight.active=YES;
    _spacer=[UIView new];[_spacer.heightAnchor constraintGreaterThanOrEqualToConstant:0].active=YES;
    NSLayoutConstraint *empty=[_spacer.heightAnchor constraintEqualToConstant:0];empty.priority=UILayoutPriorityFittingSizeLevel;empty.active=YES;
    [_spacer setContentHuggingPriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisVertical];[_spacer setContentCompressionResistancePriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisVertical];
    _info=Stack(@[metaRow,progress,transport,_spacer,actions],UILayoutConstraintAxisVertical,0);_info.layoutMarginsRelativeArrangement=YES;_info.insetsLayoutMarginsFromSafeArea=NO;_info.preservesSuperviewLayoutMargins=NO;_info.layoutMargins=UIEdgeInsetsMake(0,8,0,8);
    _body=Stack(@[_stage,_info],UILayoutConstraintAxisVertical,38);_all=Stack(@[_top,_body],UILayoutConstraintAxisVertical,0);
    [_scroll addSubview:_all];_all.translatesAutoresizingMaskIntoConstraints=NO;UILayoutGuide *content=_scroll.contentLayoutGuide,*frame=_scroll.frameLayoutGuide;
    _contentWidth=[_all.widthAnchor constraintEqualToConstant:300]; _contentBottom=[_all.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16];
    _fitHeight=[_all.heightAnchor constraintEqualToAnchor:frame.heightAnchor constant:-16];_fitHeight.priority=UILayoutPriorityDefaultHigh-1;
    [NSLayoutConstraint activateConstraints:@[[_all.topAnchor constraintEqualToAnchor:content.topAnchor],_contentBottom,_fitHeight,_contentWidth,[_all.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],[content.widthAnchor constraintEqualToAnchor:frame.widthAnchor]]];
    _square=[_stage.heightAnchor constraintEqualToAnchor:_stage.widthAnchor];_square.active=YES;_wideWidth=[_stage.widthAnchor constraintEqualToAnchor:_all.widthAnchor multiplier:.44];
    [self updateMaterial];[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(materialChanged:) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [self updateFonts];[self updateMetrics];
}
- (void)materialChanged:(NSNotification *)n { [self updateMaterial]; }
- (void)updateMaterial {
    BOOL solid=UIAccessibilityIsReduceTransparencyEnabled();
    for(UIVisualEffectView *plate in _glasses.allValues){
        UIVisualEffect *effect=nil;if(!solid){
#if defined(__IPHONE_26_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_26_0
            if (@available(iOS 26.0,*)) effect=[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];else
#endif
            effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
        }plate.effect=effect;plate.backgroundColor=solid?[UIColor colorWithRed:.31 green:.32 blue:.40 alpha:1]:White(.08);
    }
}
- (UIFont *)fontForStyle:(UIFontTextStyle)style size:(CGFloat)size weight:(UIFontWeight)weight {
    id<YMCPlayerDelegate> d=self.delegate;UIFont *f=[d respondsToSelector:@selector(playerView:fontForStyle:)]?[d playerView:self fontForStyle:style]:nil;
    return f?:[[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight] compatibleWithTraitCollection:self.traitCollection];
}
- (void)updateFonts {
    if(!_title||!_lines||!_artist)return;
    _title.font=[self fontForStyle:UIFontTextStyleHeadline size:YMC_TITLE_SIZE weight:UIFontWeightSemibold];
    _artist.font=[self fontForStyle:UIFontTextStyleBody size:YMC_ARTIST_SIZE weight:UIFontWeightRegular];
    _elapsed.font=[self fontForStyle:UIFontTextStyleCaption2 size:YMC_TIME_SIZE weight:UIFontWeightMedium];_remaining.font=_elapsed.font;
    _lyricFont=[self fontForStyle:UIFontTextStyleTitle1 size:YMC_LYRIC_SIZE weight:UIFontWeightSemibold];
    _shownLyrics=nil; if(_state)[self updateLyrics:_state];
}
- (void)updateLyrics:(YMCPlayerState *)s {
    NSString *lyric=s.lyrics.length?s.lyrics:@"Для этого трека текст не добавлен";
    NSRange range=s.activeLyricsRange;
    BOOL timed=s.lyrics.length&&range.location!=NSNotFound&&range.length&&range.location<s.lyrics.length&&range.length<=s.lyrics.length-range.location;
    if(!timed)range=NSMakeRange(NSNotFound,0);
    if([_shownLyrics isEqualToString:lyric]&&NSEqualRanges(_shownLine,range))return;
    _shownLyrics=[lyric copy];_shownLine=range;
    NSMutableParagraphStyle *ps=[NSMutableParagraphStyle new];ps.lineSpacing=2;ps.paragraphSpacing=_lyricFont.pointSize*.48;
    UIColor *color=White(s.lyrics.length?(timed?.58:.96):.74);
    NSMutableAttributedString *text=[[NSMutableAttributedString alloc]initWithString:lyric attributes:@{NSFontAttributeName:_lyricFont,NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:ps}];
    if(timed)[text addAttribute:NSForegroundColorAttributeName value:White(1) range:range];
    CGPoint offset=_lines.contentOffset;_lines.attributedText=text;[_lines setContentOffset:offset animated:NO];
}
- (void)setDelegate:(id<YMCPlayerDelegate>)delegate {
    if(_delegate!=delegate && _scrubbing){_scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[_slider cancelTrackingWithEvent:nil];}
    _delegate=delegate;[self updateFonts];if(_state)[self render:_state animated:NO];
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old];[self updateFonts];[self setNeedsLayout]; }
- (void)updateMetrics {
    CGFloat width=self.bounds.size.width-self.safeAreaInsets.left-self.safeAreaInsets.right;
    CGFloat h=self.bounds.size.height-self.safeAreaInsets.top-self.safeAreaInsets.bottom;
    if(width<200||h<200)return;
    YMCPlayerMetrics m=ymc_layout(width,h,UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory));
    _contentWidth.constant=m.contentWidth;_contentBottom.constant=-m.bottomPad;_fitHeight.constant=-m.bottomPad;
    if(m.wide!=_wide){_wide=m.wide;_wideWidth.active=NO;_body.axis=_wide?UILayoutConstraintAxisHorizontal:UILayoutConstraintAxisVertical;_body.alignment=_wide?UIStackViewAlignmentCenter:UIStackViewAlignmentFill;_wideWidth.active=_wide;}
    _body.spacing=m.stageGap;[_info setCustomSpacing:m.timingGap afterView:_info.arrangedSubviews.firstObject];[_info setCustomSpacing:m.transportGap afterView:_progress];[_info setCustomSpacing:m.actionGap afterView:_transport];
    _transportHeight.constant=m.transportHeight;_actionHeight.constant=m.actionHeight;
}
- (void)layoutSubviews {
    [self updateMetrics];[super layoutSubviews];[CATransaction begin];[CATransaction setDisableActions:YES];_back.frame=_field.bounds;
    _artShadow.layer.shadowPath=[UIBezierPath bezierPathWithRoundedRect:_artShadow.bounds cornerRadius:YMC_COVER_RADIUS].CGPath;[CATransaction commit];
}
- (void)render:(YMCPlayerState *)s animated:(BOOL)animated {
    NSAssert(NSThread.isMainThread,@"render on main thread");
    BOOL itemChanged=![_state.itemID isEqualToString:s.itemID];BOOL modeChanged=(_lines.hidden==s.lyricsVisible);BOOL hadState=_state!=nil;
    if(_scrubbing&&(itemChanged||!s.seekable||ymc_total(s.duration)==0)){_scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[_slider cancelTrackingWithEvent:nil];}
    _state=[s copy];_title.text=s.title;_artist.text=s.artist;_art.image=s.artwork;
    if(_previousArtwork!=s.artwork||!hadState){
        _previousArtwork=s.artwork;_field.image=ArtworkField(s.artwork);
        [CATransaction begin];[CATransaction setDisableActions:YES];
        _back.colors=_field.image?@[(id)[UIColor colorWithWhite:.06 alpha:YMC_BACKGROUND_WASH].CGColor,(id)[UIColor colorWithRed:.10 green:.09 blue:.17 alpha:YMC_BACKGROUND_SHADE].CGColor]:@[(id)[UIColor colorWithRed:.36 green:.24 blue:.34 alpha:1].CGColor,(id)[UIColor colorWithRed:.20 green:.24 blue:.34 alpha:1].CGColor];
        [CATransaction commit];
    }
    [self updateLyrics:s];if(itemChanged||modeChanged)[_lines setContentOffset:CGPointZero animated:NO];
    void (^swap)(void)=^{self->_artShadow.hidden=s.lyricsVisible;self->_lines.hidden=!s.lyricsVisible;};
    if(hadState&&modeChanged&&animated&&!UIAccessibilityIsReduceMotionEnabled()){
        [UIView transitionWithView:_stage duration:.25 options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowAnimatedContent animations:swap completion:nil];
    }else swap();
    [_buttons enumerateKeysAndObjectsUsingBlock:^(NSNumber *n,UIButton *b,BOOL *stop){b.enabled=(self.delegate!=nil&&[s.availableActions containsIndex:n.unsignedIntegerValue]);b.alpha=b.enabled?1:.32;}];
    UIButton *play=_buttons[@(YMCPlayerActionPlayPause)];play.accessibilityLabel=s.playing?@"Пауза":@"Воспроизвести";[play setImage:[UIImage systemImageNamed:s.playing?@"pause.fill":@"play.fill"] forState:UIControlStateNormal];
    [_buttons[@(YMCPlayerActionRepeat)] setImage:[UIImage systemImageNamed:s.repeat==YMCPlayerRepeatOne?@"repeat.1":@"repeat"] forState:UIControlStateNormal];
    _buttons[@(YMCPlayerActionRepeat)].accessibilityValue=s.repeat==YMCPlayerRepeatOne?@"Один трек":s.repeat==YMCPlayerRepeatAll?@"Вся очередь":@"Выключен";
    _buttons[@(YMCPlayerActionYMC)].tintColor=White(.76);_buttons[@(YMCPlayerActionQueue)].tintColor=White(.9);
    for(NSNumber *k in @[@(YMCPlayerActionLyrics),@(YMCPlayerActionShuffle),@(YMCPlayerActionRepeat)]){
        BOOL on=k.integerValue==YMCPlayerActionLyrics?s.lyricsVisible:k.integerValue==YMCPlayerActionShuffle?s.shuffle:(s.repeat!=YMCPlayerRepeatOff);
        UIButton *b=_buttons[k];b.selected=on;if(k.integerValue!=YMCPlayerActionRepeat)b.accessibilityValue=on?@"Включено":@"Выключено";
        if(on)b.accessibilityTraits|=UIAccessibilityTraitSelected;else b.accessibilityTraits&=~UIAccessibilityTraitSelected;
        b.tintColor=White(on?1:.74);_glasses[k].hidden=!on;
    }
    _slider.enabled=self.delegate&&s.seekable&&ymc_total(s.duration)>0;
    if(!_scrubbing){_slider.value=ymc_total(s.duration)>0?ymc_position(s.elapsed,s.duration)/s.duration:0;[self showTime:s.elapsed];}
}
- (void)showTime:(double)position {
    double total=ymc_total(_state.duration);double p=ymc_position(position,total);
    _elapsed.text=Clock(p);_remaining.text=total>0?[NSString stringWithFormat:@"−%@",Clock(total-p)]:@"--:--";
    _slider.accessibilityValue=total>0?[NSString stringWithFormat:@"%@ из %@",Clock(p),Clock(total)]:@"Длительность неизвестна";
}
- (void)tapped:(UIButton *)b { if(b.enabled&&[_state.availableActions containsIndex:(NSUInteger)b.tag]) [self.delegate playerView:self requestAction:(YMCPlayerAction)b.tag forItemID:_state.itemID]; }
- (void)startSeek:(UISlider *)s { if(!s.enabled)return;_scrubbing=YES;_dragItemID=[_state.itemID copy];_slider.previewing=YES; }
- (void)changeSeek:(UISlider *)s {
    if(!s.enabled)return;double p=ymc_seek(s.value,_state.duration);[self showTime:p];[_slider setNeedsLayout];
    if(!_scrubbing&&!s.tracking){[self restoreSeek];[self.delegate playerView:self requestSeek:p forItemID:_state.itemID];}
}
- (void)restoreSeek {
    _slider.value=ymc_total(_state.duration)>0?ymc_position(_state.elapsed,_state.duration)/_state.duration:0;[self showTime:_state.elapsed];
}
- (void)finishSeek:(UISlider *)s {
    BOOL valid=_scrubbing&&s.enabled&&[_dragItemID isEqualToString:_state.itemID];double requested=ymc_seek(s.value,_state.duration);
    _scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[self restoreSeek];if(valid)[self.delegate playerView:self requestSeek:requested forItemID:_state.itemID];
}
- (void)cancelSeek:(UISlider *)s { _scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;if(_state)[self render:_state animated:NO]; }
@end
