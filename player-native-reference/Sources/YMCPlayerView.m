#import "YMCPlayerView.h"
#import "YMCTransportMath.h"
#import <QuartzCore/QuartzCore.h>

@implementation YMCPlayerState
- (id)copyWithZone:(NSZone *)zone {
    YMCPlayerState *s=[[[self class] allocWithZone:zone] init];
    s.itemID=self.itemID; s.title=self.title; s.artist=self.artist; s.artwork=self.artwork; s.lyrics=self.lyrics; s.playing=self.playing;
    s.lyricsVisible=self.lyricsVisible; s.shuffle=self.shuffle; s.seekable=self.seekable; s.repeat=self.repeat; s.duration=self.duration;
    s.elapsed=self.elapsed; s.availableActions=self.availableActions; return s;
}
- (instancetype)init { if ((self=[super init])) { _itemID=@""; _title=@""; _artist=@""; _availableActions=[NSIndexSet indexSet]; } return self; }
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
static UILabel *Text(UIFontTextStyle style, UIColor *color) {
    UILabel *l=[UILabel new]; l.font=[UIFont preferredFontForTextStyle:style]; l.adjustsFontForContentSizeCategory=YES; l.textColor=color; l.numberOfLines=0; return l;
}
static NSString *Clock(double s) { char out[32]; ymc_clock(out,sizeof out,s); return [NSString stringWithUTF8String:out]; }
// Sample only artwork explicitly provided by the caller; never fetch from URL.
static UIColor *ArtworkShade(UIImage *image) {
    CGImageRef source=image.CGImage;
    if (!source) return [UIColor colorWithRed:.18 green:.20 blue:.30 alpha:1];
    unsigned char px[4]={0}; CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(px,1,1,8,4,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb); if (!ctx) return [UIColor darkGrayColor];
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);
    CGContextDrawImage(ctx,CGRectMake(0,0,1,1),source); CGContextRelease(ctx);
    return [UIColor colorWithRed:.07+.33*px[0]/255. green:.06+.33*px[1]/255. blue:.08+.33*px[2]/255. alpha:1];
}
@implementation YMCPlayerView {
    CAGradientLayer *_back;
    UIScrollView *_scroll;
    UIStackView *_body, *_info;
    UIView *_stage, *_artShadow;
    UIImageView *_art;
    UITextView *_lines;
    UILabel *_title, *_artist, *_elapsed, *_remaining, *_header;
    UISlider *_slider;
    NSMutableDictionary<NSNumber *,UIButton *> *_buttons;
    YMCPlayerState *_state;
    NSString *_dragItemID;
    BOOL _scrubbing, _wide;
    NSLayoutConstraint *_square, *_wideWidth;
    UIImage *_previousArtwork;
    UIVisualEffectView *_plate;
}
- (instancetype)initWithFrame:(CGRect)frame { if ((self=[super initWithFrame:frame])) [self build]; return self; }
- (instancetype)initWithCoder:(NSCoder *)coder { if ((self=[super initWithCoder:coder])) [self build]; return self; }

- (UIButton *)button:(YMCPlayerAction)a symbol:(NSString *)symbol title:(NSString *)name size:(CGFloat)size {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem]; b.tag=a; b.tintColor=UIColor.whiteColor;
    b.accessibilityLabel=name; b.accessibilityIdentifier=[NSString stringWithFormat:@"ymc.action.%ld",(long)a];
    [b setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium] forImageInState:UIControlStateNormal];
    if (symbol.length) [b setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    else { [b setTitle:@"YMC" forState:UIControlStateNormal]; b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightBold]; }
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    _buttons[@(a)]=b; b.enabled=NO; return b;
}
- (void)build {
    _buttons=[NSMutableDictionary dictionary]; self.backgroundColor=[UIColor colorWithWhite:.035 alpha:1];
    _back=[CAGradientLayer layer]; _back.startPoint=CGPointMake(.05,0); _back.endPoint=CGPointMake(.85,1);
    _back.colors=@[(id)[UIColor colorWithRed:.18 green:.20 blue:.30 alpha:1].CGColor,(id)[UIColor colorWithWhite:.035 alpha:1].CGColor];
    [self.layer insertSublayer:_back atIndex:0];
    _scroll=[UIScrollView new]; _scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator=NO; [self addSubview:_scroll]; _scroll.translatesAutoresizingMaskIntoConstraints=NO;
    UILayoutGuide *safe=self.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],[_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],[_scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor]]];

    _header=Text(UIFontTextStyleCaption1,UIColor.whiteColor); _header.text=@"Сейчас играет"; _header.textAlignment=NSTextAlignmentCenter;
    UIStackView *top=Stack(@[[self button:YMCPlayerActionCollapse symbol:@"chevron.down" title:@"Свернуть плеер" size:17],_header,[self button:YMCPlayerActionQueue symbol:@"list.bullet" title:@"Очередь воспроизведения" size:20]],UILayoutConstraintAxisHorizontal,8); top.alignment=UIStackViewAlignmentCenter;
    _stage=[UIView new]; _artShadow=[UIView new]; Fill(_stage,_artShadow,0);
    _artShadow.layer.shadowColor=UIColor.blackColor.CGColor; _artShadow.layer.shadowOpacity=.28; _artShadow.layer.shadowRadius=16; _artShadow.layer.shadowOffset=CGSizeMake(0,9);
    _art=[UIImageView new]; _art.accessibilityIdentifier=@"ymc.content.artwork"; _art.backgroundColor=[UIColor colorWithWhite:.16 alpha:1]; _art.contentMode=UIViewContentModeScaleAspectFill;
    _art.layer.cornerRadius=16; _art.layer.cornerCurve=kCACornerCurveContinuous; _art.clipsToBounds=YES; _art.isAccessibilityElement=NO; Fill(_artShadow,_art,0);
    _lines=[UITextView new]; _lines.editable=NO; _lines.selectable=NO; _lines.backgroundColor=UIColor.clearColor;
    _lines.textColor=UIColor.whiteColor; _lines.adjustsFontForContentSizeCategory=YES; _lines.textContainer.lineFragmentPadding=0; _lines.textContainerInset=UIEdgeInsetsMake(10,4,10,4);
    _lines.accessibilityIdentifier=@"ymc.content.lyrics"; _lines.hidden=YES; Fill(_stage,_lines,0);
    _title=Text(UIFontTextStyleTitle1,UIColor.whiteColor); _title.accessibilityTraits|=UIAccessibilityTraitHeader;
    _artist=Text(UIFontTextStyleBody,[UIColor colorWithWhite:.88 alpha:1]); _title.accessibilityIdentifier=@"ymc.track.title";
    UIStackView *meta=Stack(@[_title,_artist],UILayoutConstraintAxisVertical,4);
    _slider=[UISlider new]; _slider.minimumValue=0; _slider.maximumValue=1; _slider.minimumTrackTintColor=UIColor.whiteColor; _slider.maximumTrackTintColor=[UIColor colorWithWhite:1 alpha:.25];
    _slider.thumbTintColor=UIColor.whiteColor; _slider.accessibilityLabel=@"Позиция воспроизведения"; _slider.accessibilityIdentifier=@"ymc.transport.seek";
    [_slider.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES; _slider.enabled=NO;
    [_slider addTarget:self action:@selector(startSeek:) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(changeSeek:) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(finishSeek:) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside];
    [_slider addTarget:self action:@selector(cancelSeek:) forControlEvents:UIControlEventTouchCancel];
    _elapsed=Text(UIFontTextStyleCaption2,[UIColor colorWithWhite:.86 alpha:1]); _remaining=Text(UIFontTextStyleCaption2,_elapsed.textColor); _remaining.textAlignment=NSTextAlignmentRight;
    _elapsed.isAccessibilityElement=NO; _remaining.isAccessibilityElement=NO;
    UIStackView *times=Stack(@[_elapsed,_remaining],UILayoutConstraintAxisHorizontal,8);
    UIStackView *progress=Stack(@[_slider,times],UILayoutConstraintAxisVertical,0);
    UIStackView *transport=Stack(@[[self button:YMCPlayerActionPrevious symbol:@"backward.fill" title:@"Предыдущий трек" size:28],[self button:YMCPlayerActionPlayPause symbol:@"play.fill" title:@"Воспроизвести" size:38],[self button:YMCPlayerActionNext symbol:@"forward.fill" title:@"Следующий трек" size:28]],UILayoutConstraintAxisHorizontal,4); transport.distribution=UIStackViewDistributionFillEqually;
    UIStackView *actions=Stack(@[[self button:YMCPlayerActionRepeat symbol:@"repeat" title:@"Повтор" size:19],[self button:YMCPlayerActionLyrics symbol:@"text.quote" title:@"Текст" size:20],[self button:YMCPlayerActionYMC symbol:@"" title:@"YMC" size:16],[self button:YMCPlayerActionShuffle symbol:@"shuffle" title:@"Перемешать" size:20]],UILayoutConstraintAxisHorizontal,0); actions.distribution=UIStackViewDistributionFillEqually;
    UIVisualEffectView *plate=[[UIVisualEffectView alloc] initWithEffect:nil]; _plate=plate; [self updateMaterial];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(materialChanged:) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    plate.layer.cornerRadius=24; plate.layer.cornerCurve=kCACornerCurveContinuous; plate.clipsToBounds=YES;
    plate.layer.borderWidth=.5; plate.layer.borderColor=[UIColor colorWithWhite:1 alpha:.20].CGColor; Fill(plate.contentView,actions,3);
    _info=Stack(@[meta,progress,transport,plate],UILayoutConstraintAxisVertical,16);
    _body=Stack(@[_stage,_info],UILayoutConstraintAxisVertical,22);
    UIStackView *all=Stack(@[top,_body],UILayoutConstraintAxisVertical,16);
    [_scroll addSubview:all]; all.translatesAutoresizingMaskIntoConstraints=NO;
    UILayoutGuide *content=_scroll.contentLayoutGuide,*frame=_scroll.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[all.topAnchor constraintEqualToAnchor:content.topAnchor constant:10],[all.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],[all.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:22],[all.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-22],[all.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-44]]];
    _square=[_stage.heightAnchor constraintEqualToAnchor:_stage.widthAnchor]; _square.active=YES;
    _wideWidth=[_stage.widthAnchor constraintEqualToAnchor:all.widthAnchor multiplier:.42];
    [self updateFonts];
}
- (void)materialChanged:(NSNotification *)n { [self updateMaterial]; }
- (void)updateMaterial {
    BOOL solid=UIAccessibilityIsReduceTransparencyEnabled();
    UIVisualEffect *effect=nil;
    if (!solid) {
#if defined(__IPHONE_26_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_26_0
        if (@available(iOS 26.0,*)) effect=[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
        else
#endif
        effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    }
    _plate.effect=effect;
    _plate.backgroundColor=solid?[UIColor colorWithWhite:.13 alpha:1]:UIColor.clearColor;
}
- (void)updateFonts {
    if (!_title || !_lines || !_header || !_artist) return;
    id<YMCPlayerDelegate> d=self.delegate;
    NSArray *styles=@[UIFontTextStyleTitle1,UIFontTextStyleBody,UIFontTextStyleTitle2,UIFontTextStyleCaption1];
    NSArray *views=@[_title,_artist,_lines,_header];
    for (NSInteger i=0;i<4;i++) {
        UIFont *f=[d respondsToSelector:@selector(playerView:fontForStyle:)]?[d playerView:self fontForStyle:styles[i]]:nil;
        if(!f) { f=[UIFont preferredFontForTextStyle:styles[i] compatibleWithTraitCollection:self.traitCollection]; if(i==0||i==2){UIFontDescriptor *bold=[f.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitBold]; if(bold)f=[UIFont fontWithDescriptor:bold size:0];} }
        [views[i] setFont:f];
    }
}
- (void)setDelegate:(id<YMCPlayerDelegate>)delegate {
    if(_delegate!=delegate && _scrubbing){ _scrubbing=NO; _dragItemID=nil; [_slider cancelTrackingWithEvent:nil]; }
    _delegate=delegate; [self updateFonts]; if (_state) [self render:_state animated:NO];
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old]; [self updateFonts]; }
- (void)layoutSubviews { 
    BOOL wide=self.bounds.size.width>self.bounds.size.height && self.bounds.size.width>=590 && !UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    if(wide!=_wide){_wide=wide;_wideWidth.active=NO;_body.axis=wide?UILayoutConstraintAxisHorizontal:UILayoutConstraintAxisVertical;_body.alignment=wide?UIStackViewAlignmentCenter:UIStackViewAlignmentFill;_wideWidth.active=wide;}
    [super layoutSubviews]; [CATransaction begin]; [CATransaction setDisableActions:YES]; _back.frame=self.bounds;
    _artShadow.layer.shadowPath=[UIBezierPath bezierPathWithRoundedRect:_artShadow.bounds cornerRadius:16].CGPath; [CATransaction commit];
}
- (void)render:(YMCPlayerState *)s animated:(BOOL)animated {
    NSAssert(NSThread.isMainThread,@"render on main thread");
    BOOL itemChanged=![_state.itemID isEqualToString:s.itemID];
    BOOL modeChanged=(_lines.hidden==s.lyricsVisible); BOOL hadState=_state!=nil;
    if (_scrubbing && (itemChanged || !s.seekable || ymc_total(s.duration)==0)) { _scrubbing=NO; _dragItemID=nil; [_slider cancelTrackingWithEvent:nil]; }
    _state=[s copy]; _title.text=s.title; _artist.text=s.artist; _art.image=s.artwork;
    if (_previousArtwork!=s.artwork || !hadState) {
        _previousArtwork=s.artwork; [CATransaction begin]; [CATransaction setDisableActions:YES];
        _back.colors=@[(id)ArtworkShade(s.artwork).CGColor,(id)[UIColor colorWithRed:.10 green:.09 blue:.13 alpha:1].CGColor,(id)[UIColor colorWithWhite:.035 alpha:1].CGColor]; [CATransaction commit];
    }
    NSString *lyric=s.lyrics.length?s.lyrics:@"Для этого трека текст не добавлен";
    if (![_lines.text isEqualToString:lyric]) _lines.text=lyric;
    if(itemChanged||modeChanged) [_lines setContentOffset:CGPointZero animated:NO];
    void (^swap)(void)=^{ self->_artShadow.hidden=s.lyricsVisible; self->_lines.hidden=!s.lyricsVisible; };
    if(hadState && modeChanged && animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView transitionWithView:_stage duration:.2 options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowAnimatedContent animations:swap completion:nil];
    } else swap();
    [_buttons enumerateKeysAndObjectsUsingBlock:^(NSNumber *n, UIButton *b, BOOL *stop) {
        b.enabled=(self.delegate!=nil && [s.availableActions containsIndex:n.unsignedIntegerValue]);
        b.alpha=b.enabled?1:.35;
    }];
    UIButton *play=_buttons[@(YMCPlayerActionPlayPause)]; play.accessibilityLabel=s.playing?@"Пауза":@"Воспроизвести";
    [play setImage:[UIImage systemImageNamed:s.playing?@"pause.fill":@"play.fill"] forState:UIControlStateNormal];
    [_buttons[@(YMCPlayerActionRepeat)] setImage:[UIImage systemImageNamed:s.repeat==YMCPlayerRepeatOne?@"repeat.1":@"repeat"] forState:UIControlStateNormal];
    _buttons[@(YMCPlayerActionRepeat)].accessibilityValue=s.repeat==YMCPlayerRepeatOne?@"Один трек":s.repeat==YMCPlayerRepeatAll?@"Вся очередь":@"Выключен";
    for(NSNumber *k in @[@(YMCPlayerActionLyrics),@(YMCPlayerActionShuffle),@(YMCPlayerActionRepeat)]) {
        BOOL on=k.integerValue==YMCPlayerActionLyrics?s.lyricsVisible:k.integerValue==YMCPlayerActionShuffle?s.shuffle:(s.repeat!=YMCPlayerRepeatOff);
        UIButton *b=_buttons[k]; b.selected=on;
        if(k.integerValue!=YMCPlayerActionRepeat)b.accessibilityValue=on?@"Включено":@"Выключено";
        if(on)b.accessibilityTraits |= UIAccessibilityTraitSelected; else b.accessibilityTraits &= ~UIAccessibilityTraitSelected;
        b.tintColor=on?[UIColor colorWithRed:1 green:.86 blue:.38 alpha:1]:UIColor.whiteColor;
    }
    _slider.enabled=self.delegate && s.seekable && ymc_total(s.duration)>0;
    if(!_scrubbing){ _slider.value=ymc_total(s.duration)>0?ymc_position(s.elapsed,s.duration)/s.duration:0; [self showTime:s.elapsed]; }
}
- (void)showTime:(double)position {
    double total=ymc_total(_state.duration); double p=ymc_position(position,total);
    _elapsed.text=Clock(p); _remaining.text=total>0?[NSString stringWithFormat:@"−%@",Clock(total-p)]:@"--:--";
    _slider.accessibilityValue=total>0?[NSString stringWithFormat:@"%@ из %@",Clock(p),Clock(total)]:@"Длительность неизвестна";
}
- (void)tapped:(UIButton *)b { if(b.enabled && [_state.availableActions containsIndex:(NSUInteger)b.tag]) [self.delegate playerView:self requestAction:(YMCPlayerAction)b.tag forItemID:_state.itemID]; }
- (void)startSeek:(UISlider *)s { if(!s.enabled)return; _scrubbing=YES; _dragItemID=[_state.itemID copy]; }
- (void)changeSeek:(UISlider *)s {
    if(!s.enabled)return; double p=ymc_seek(s.value,_state.duration); [self showTime:p];
    if(!_scrubbing && !s.tracking) { [self restoreSeek]; [self.delegate playerView:self requestSeek:p forItemID:_state.itemID]; } // Non-touch adjustment: host owns the final state.
}
- (void)restoreSeek {
    _slider.value=ymc_total(_state.duration)>0?ymc_position(_state.elapsed,_state.duration)/_state.duration:0;
    [self showTime:_state.elapsed];
}
- (void)finishSeek:(UISlider *)s {
    BOOL valid=_scrubbing && s.enabled && [_dragItemID isEqualToString:_state.itemID];
    double requested=ymc_seek(s.value,_state.duration);
    _scrubbing=NO; _dragItemID=nil; [self restoreSeek];
    if(valid)[self.delegate playerView:self requestSeek:requested forItemID:_state.itemID];
}
- (void)cancelSeek:(UISlider *)s { _scrubbing=NO; _dragItemID=nil; if(_state)[self render:_state animated:NO]; }
@end
