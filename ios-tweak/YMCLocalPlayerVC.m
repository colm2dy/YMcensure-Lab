#import "YMCLocalPlayerVC.h"
#import "YMCLocalMedia.h"
#import "YMCLabState.h"
#import "YMCLabRules.h"
#import "YMCTheme.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <ImageIO/ImageIO.h>
#import <math.h>

static NSString *TimeText(double value) {
    NSInteger seconds = isfinite(value) && value >= 0 ? (NSInteger)value : 0;
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds/60), (long)(seconds%60)];
}
static UILabel *Text(CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new]; label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color; label.numberOfLines = 1; label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}
static UIButton *IconButton(NSString *symbol, NSString *label, id target, SEL action) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
    button.tintColor = M3(@"onSurface");
    button.accessibilityLabel = label;
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [button.widthAnchor constraintEqualToConstant:48].active = YES;
    [button.heightAnchor constraintEqualToConstant:48].active = YES;
    return button;
}
static void Put(UIView *v, UIView *parent, CGFloat inset) {
    v.translatesAutoresizingMaskIntoConstraints = NO; [parent addSubview:v];
    [NSLayoutConstraint activateConstraints:@[
        [v.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:inset],
        [v.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-inset],
        [v.topAnchor constraintEqualToAnchor:parent.topAnchor constant:inset],
        [v.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-inset]
    ]];
}

static UIImage *CoverImage(NSURL *url) {
    if (!url) return nil;
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways:@YES,
                               (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize:@768,
                               (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform:@YES};
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
    UIImage *result = image ? [UIImage imageWithCGImage:image] : nil;
    if (image) CGImageRelease(image); CFRelease(source);
    return result;
}

@interface YMCLocalPlayerVC : UIViewController <UITableViewDataSource,UITableViewDelegate,UIDocumentPickerDelegate,AVAudioPlayerDelegate,UISearchBarDelegate>
@property(nonatomic) BOOL embedded;
@property(nonatomic) YMCLocalPage embeddedPage;
@property(nonatomic,copy) void (^returnToHost)(void);
@property(nonatomic,strong) UILabel *heading;
@property(nonatomic,strong) UIButton *closeButton;
@property(nonatomic,strong) UIStackView *headerStack;
@property(nonatomic,strong) UIStackView *metaStack;
@property(nonatomic,strong) UIStackView *rootStack;
@property(nonatomic,strong) UIButton *settingsButton;
@property(nonatomic,strong) YMCLocalMediaStore *store;
@property(nonatomic,strong) AVAudioPlayer *audio;
@property(nonatomic,strong) AVAudioPlayer *incomingAudio;
@property(nonatomic,strong) AVAudioPlayer *pendingFadeAudio;
@property(nonatomic,copy) NSString *pendingFadeID;
@property(nonatomic,copy) NSString *failedFadeID;
@property(nonatomic,copy) NSString *incomingID;
@property(nonatomic) double fadeStart;
@property(nonatomic) double fadeLength;
@property(nonatomic) BOOL updatingFade;
@property(nonatomic,copy) NSString *currentID;
@property(nonatomic,strong) NSTimer *tick;
@property(nonatomic,strong) NSArray<NSDictionary *> *rows;
@property(nonatomic,strong) NSArray<NSDictionary *> *allRows;
@property(nonatomic,strong) YMCLabState *lab;
@property(nonatomic,strong) YMCLabQueue *playQueue;
@property(nonatomic,copy) NSString *playlistID;
@property(nonatomic) BOOL favoritesOnly;
@property(nonatomic) BOOL recentOnly;
@property(nonatomic,strong) UISearchBar *search;
@property(nonatomic,strong) UIButton *collectionButton;
@property(nonatomic,strong) UIStackView *queueView;
@property(nonatomic,strong) UITableView *queueTable;
@property(nonatomic,strong) UIButton *queueEdit;
@property(nonatomic,strong) UIVisualEffectView *styleBlur;
@property(nonatomic,strong) UIView *shade;
@property(nonatomic,strong) UIView *palette;
@property(nonatomic,strong) CAGradientLayer *gradient;
@property(nonatomic,strong) UIColor *accent;
@property(nonatomic,strong) UIImage *currentArt;
@property(nonatomic,strong) UIButton *lyricsButton;
@property(nonatomic,strong) UILabel *lyricCurrent;
@property(nonatomic,strong) UILabel *lyricFollowing;
@property(nonatomic,strong) UIVisualEffectView *lyricsCard;
@property(nonatomic,strong) YMCLabLyrics *lyrics;
@property(nonatomic) NSInteger activeLyric;
@property(nonatomic) BOOL lyricsOpen;
@property(nonatomic,copy) NSString *lyricsImportID;
@property(nonatomic) BOOL playlistImport;
@property(nonatomic) double lastTick;
@property(nonatomic) double lastFlush;
@property(nonatomic) BOOL lastPlaying;
@property(nonatomic,copy) NSString *lastTickID;
@property(nonatomic,strong) UIView *body;
@property(nonatomic,strong) UITableView *table;
@property(nonatomic,strong) UIStackView *libraryView;
@property(nonatomic,strong) UIScrollView *playerView;
@property(nonatomic,strong) UISegmentedControl *tabs;
@property(nonatomic,strong) UILabel *empty;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UILabel *titleLabel;
@property(nonatomic,strong) UILabel *artistLabel;
@property(nonatomic,strong) UILabel *elapsedLabel;
@property(nonatomic,strong) UILabel *durationLabel;
@property(nonatomic,strong) UILabel *miniTitle;
@property(nonatomic,strong) UILabel *miniArtist;
@property(nonatomic,strong) UIButton *playButton;
@property(nonatomic,strong) UIButton *miniPlayButton;
@property(nonatomic,strong) UIButton *importButton;
@property(nonatomic,strong) UIButton *exportButton;
@property(nonatomic,strong) UISlider *progress;
@property(nonatomic,strong) UIImageView *coverView;
@property(nonatomic,strong) UIImageView *backdrop;
@property(nonatomic,strong) UIImageView *miniCover;
@property(nonatomic,strong) UIView *coverBox;
@property(nonatomic,strong) UIActivityIndicatorView *spinner;
@property(nonatomic) BOOL scrubbing;
@property(nonatomic) BOOL importing;
@property(nonatomic) BOOL exporting;
@property(nonatomic,strong) NSURL *exportDirectory;
@property(nonatomic) BOOL repeatTrack;
@property(nonatomic,weak) UIWindow *previousKeyWindow;
@end

static UIColor *LabCoverAccent(UIImage *image) {
    CGImageRef cg=image.CGImage;
    if(!cg)return M3(@"primary");
    unsigned char pixel[4]={0};CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(pixel,1,1,8,4,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);if(!ctx)return M3(@"primary");
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);CGContextDrawImage(ctx,CGRectMake(0,0,1,1),cg);CGContextRelease(ctx);
    UIColor *average=[UIColor colorWithRed:pixel[0]/255.0 green:pixel[1]/255.0 blue:pixel[2]/255.0 alpha:1];
    CGFloat h=0,s=0,b=0,a=1;if(![average getHue:&h saturation:&s brightness:&b alpha:&a]||s<0.08)return M3(@"primary");
    return [UIColor colorWithHue:h saturation:MIN(0.65,MAX(s,0.28)) brightness:0.96 alpha:1];
}

@implementation YMCLocalPlayerVC

- (void)alert:(NSString *)title message:(NSString *)message {
    if (!self.view.window) return;
    if (self.presentedViewController) {
        if (self.presentedViewController.isBeingDismissed) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 350*NSEC_PER_MSEC), dispatch_get_main_queue(), ^{ [weakSelf alert:title message:message]; });
        }
        return;
    }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}
- (NSDictionary *)currentTrack {
    for (NSDictionary *t in self.allRows) if ([t[@"id"] isEqual:self.currentID]) return t;
    return nil;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithRed:0.065 green:0.065 blue:0.09 alpha:1];
    NSError *error = nil; self.store = [YMCLocalMediaStore defaultStore:&error];
    self.lab = [YMCLabState defaultState]; self.playQueue = [YMCLabQueue new];
    self.allRows = self.store.tracks ?: @[]; self.rows = self.allRows;
    self.activeLyric = -2; self.accent = M3(@"primary");
    self.palette = [UIView new]; Put(self.palette,self.view,0);
    self.gradient = [CAGradientLayer layer]; self.gradient.startPoint = CGPointMake(0.1,0); self.gradient.endPoint = CGPointMake(0.9,1);
    [self.palette.layer addSublayer:self.gradient];
    self.backdrop = [UIImageView new]; self.backdrop.contentMode = UIViewContentModeScaleAspectFill;
    self.backdrop.clipsToBounds = YES; Put(self.backdrop, self.view, 0);
    self.styleBlur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    Put(self.styleBlur, self.view, 0);
    self.shade = [UIView new]; self.shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.50]; Put(self.shade, self.view, 0);
    UIView *safe = [UIView new]; safe.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:safe];
    [NSLayoutConstraint activateConstraints:@[
        [safe.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [safe.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [safe.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [safe.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8],
    ]];
    UIButton *close = IconButton(self.embedded ? @"chevron.backward" : @"xmark", self.embedded ? @"Вернуться к Яндекс Музыке" : @"Закрыть локальный плеер", self, @selector(close));
    self.closeButton=close;
    self.importButton = IconButton(@"plus", @"Импортировать треки из Файлов", self, @selector(importFiles));
    self.importButton.enabled = self.store != nil;
    UILabel *heading = Text(22, UIFontWeightBold, M3(@"onSurface")); self.heading=heading; heading.text = @"Моя музыка"; heading.textAlignment = NSTextAlignmentCenter;
    UIButton *gear = IconButton(@"slider.horizontal.3", @"Оформление и статистика", self, @selector(showLabMenu)); self.settingsButton=gear;
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[close, heading, gear, self.importButton]];
    self.headerStack=header; header.axis = UILayoutConstraintAxisHorizontal; header.alignment = UIStackViewAlignmentCenter;
    self.tabs = [[UISegmentedControl alloc] initWithItems:@[@"Плеер", @"Медиатека", @"Очередь"]];
    self.tabs.selectedSegmentIndex = 1; [self.tabs.heightAnchor constraintEqualToConstant:38].active = YES;
    self.tabs.accessibilityLabel = @"Экран локальной музыки";
    [self.tabs addTarget:self action:@selector(changeTab) forControlEvents:UIControlEventValueChanged];
    self.status = Text(12, UIFontWeightMedium, M3(@"onSurfaceVariant")); self.status.textAlignment = NSTextAlignmentCenter; self.status.numberOfLines = 2;
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium]; self.spinner.hidesWhenStopped = YES;
    UIStackView *meta = [[UIStackView alloc] initWithArrangedSubviews:@[self.spinner,self.status]];
    self.metaStack=meta; meta.axis = UILayoutConstraintAxisHorizontal; meta.alignment = UIStackViewAlignmentCenter; meta.spacing = 5;
    self.body = [UIView new];
    UIStackView *root = [[UIStackView alloc] initWithArrangedSubviews:@[header,self.tabs,meta,self.body]];
    self.rootStack=root; root.axis = UILayoutConstraintAxisVertical; root.spacing = 12; Put(root,safe,0);
    [self createLibrary]; [self createPlayer]; [self createQueue]; [self changeTab]; [self refresh];
    if(self.embedded)[self configureEmbeddedPage:self.embeddedPage];
    if (!self.store) self.status.text = error.localizedDescription ?: @"Медиатека недоступна";
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
}

- (void)createLibrary {
    self.table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.table.backgroundColor = UIColor.clearColor; self.table.separatorColor = [UIColor colorWithWhite:1 alpha:0.13];
    self.table.rowHeight = 68; self.table.dataSource = self; self.table.delegate = self;
    [self.table registerClass:UITableViewCell.class forCellReuseIdentifier:@"track"];
    self.empty = Text(16,UIFontWeightMedium,M3(@"onSurfaceVariant")); self.empty.numberOfLines = 0;
    self.empty.textAlignment = NSTextAlignmentCenter; self.empty.text = @"Здесь будут твои треки.\nНажми «+», чтобы импортировать музыку из Файлов.";
    self.table.backgroundView = self.empty;

    self.miniCover = [UIImageView new]; self.miniCover.contentMode = UIViewContentModeScaleAspectFill;
    self.miniCover.layer.cornerRadius = 11; self.miniCover.clipsToBounds = YES; self.miniCover.tintColor = M3(@"primary");
    [NSLayoutConstraint activateConstraints:@[[self.miniCover.widthAnchor constraintEqualToConstant:46],[self.miniCover.heightAnchor constraintEqualToConstant:46]]];
    self.miniTitle = Text(14,UIFontWeightSemibold,M3(@"onSurface"));
    self.miniArtist = Text(12,UIFontWeightRegular,M3(@"onSurfaceVariant"));
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[self.miniTitle,self.miniArtist]];
    labels.axis = UILayoutConstraintAxisVertical; labels.spacing = 3;
    UIView *open = [UIView new]; open.accessibilityLabel = @"Открыть плеер"; open.isAccessibilityElement = YES;
    UIStackView *openItems = [[UIStackView alloc] initWithArrangedSubviews:@[self.miniCover,labels]];
    openItems.axis = UILayoutConstraintAxisHorizontal; openItems.spacing = 10; openItems.alignment = UIStackViewAlignmentCenter; Put(openItems,open,0);
    [open addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openPlayer)]];
    self.miniPlayButton = IconButton(@"play.fill", @"Воспроизвести", self, @selector(togglePlay));
    UIStackView *mini = [[UIStackView alloc] initWithArrangedSubviews:@[open,self.miniPlayButton]];
    mini.axis = UILayoutConstraintAxisHorizontal; mini.spacing = 4; mini.alignment = UIStackViewAlignmentCenter;
    UIVisualEffectView *glass = M3GlassPanel(22); Put(mini,glass.contentView,9);
    [glass.heightAnchor constraintEqualToConstant:68].active = YES;
    self.collectionButton = [M3Button button:@"Все треки" style:M3ButtonTonal symbol:@"line.3.horizontal.decrease.circle"];
    [self.collectionButton addTarget:self action:@selector(showCollections) forControlEvents:UIControlEventTouchUpInside];
    [self.collectionButton.heightAnchor constraintEqualToConstant:42].active = YES;
    self.search = [UISearchBar new]; self.search.delegate = self; self.search.placeholder = @"Название или исполнитель";
    self.search.searchBarStyle = UISearchBarStyleMinimal; self.search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.libraryView = [[UIStackView alloc] initWithArrangedSubviews:@[self.collectionButton,self.search,self.table,glass]];
    self.libraryView.axis = UILayoutConstraintAxisVertical; self.libraryView.spacing = 10; Put(self.libraryView,self.body,0);
}

- (void)createPlayer {
    self.playerView = [UIScrollView new]; self.playerView.showsVerticalScrollIndicator = NO; Put(self.playerView,self.body,0);
    self.coverBox = [UIView new];
    self.coverBox.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.coverBox.layer.cornerRadius = 26; self.coverBox.layer.cornerCurve = kCACornerCurveContinuous; self.coverBox.clipsToBounds = YES;
    self.coverView = [UIImageView new]; self.coverView.clipsToBounds = YES; self.coverView.contentMode = UIViewContentModeScaleAspectFit;
    self.coverView.tintColor = M3(@"primary"); Put(self.coverView,self.coverBox,0);
    [self.coverBox.heightAnchor constraintEqualToAnchor:self.coverBox.widthAnchor].active = YES;
    self.titleLabel = Text(25,UIFontWeightBold,M3(@"onSurface")); self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.numberOfLines = 2;
    self.artistLabel = Text(16,UIFontWeightMedium,M3(@"onSurfaceVariant")); self.artistLabel.textAlignment = NSTextAlignmentCenter;
    self.progress = [UISlider new]; self.progress.minimumValue = 0; self.progress.maximumValue = 1;
    self.progress.minimumTrackTintColor = M3(@"primary"); self.progress.accessibilityLabel = @"Позиция воспроизведения";
    [self.progress addTarget:self action:@selector(beginSeek) forControlEvents:UIControlEventTouchDown];
    [self.progress addTarget:self action:@selector(seekChanged) forControlEvents:UIControlEventValueChanged];
    [self.progress addTarget:self action:@selector(endSeek) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside|UIControlEventTouchCancel];
    self.elapsedLabel = Text(12,UIFontWeightMedium,M3(@"onSurfaceVariant")); self.elapsedLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.durationLabel = Text(12,UIFontWeightMedium,M3(@"onSurfaceVariant")); self.durationLabel.textAlignment = NSTextAlignmentRight;
    self.durationLabel.font = self.elapsedLabel.font;
    UIStackView *times = [[UIStackView alloc] initWithArrangedSubviews:@[self.elapsedLabel,self.durationLabel]];
    times.axis = UILayoutConstraintAxisHorizontal; times.distribution = UIStackViewDistributionFillEqually;
    UIButton *prev = IconButton(@"backward.end.fill",@"Предыдущий трек",self,@selector(previousTrack));
    UIButton *next = IconButton(@"forward.end.fill",@"Следующий трек",self,@selector(nextTrack));
    self.playButton = IconButton(@"play.fill",@"Воспроизвести",self,@selector(togglePlay));
    self.playButton.tintColor = M3(@"primary");
    UIStackView *transport = [[UIStackView alloc] initWithArrangedSubviews:@[prev,self.playButton,next]];
    transport.axis = UILayoutConstraintAxisHorizontal; transport.distribution = UIStackViewDistributionEqualSpacing; transport.alignment = UIStackViewAlignmentCenter;
    UIVisualEffectView *glass = M3GlassCapsule(); Put(transport,glass.contentView,8);
    [glass.heightAnchor constraintEqualToConstant:64].active = YES;
    M3Button *repeat = [M3Button button:@"Повтор" style:M3ButtonOutlined symbol:@"repeat"];
    [repeat addTarget:self action:@selector(toggleRepeat:) forControlEvents:UIControlEventTouchUpInside];
    self.exportButton = [M3Button button:@"В Файлы" style:M3ButtonOutlined symbol:@"square.and.arrow.up"];
    [self.exportButton addTarget:self action:@selector(exportCurrent) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[repeat,self.exportButton]];
    actions.axis = UILayoutConstraintAxisHorizontal; actions.distribution = UIStackViewDistributionFillEqually; actions.spacing = 10;
    [actions.heightAnchor constraintEqualToConstant:44].active = YES;
    UIStackView *panel = [[UIStackView alloc] initWithArrangedSubviews:@[self.progress,times,glass,actions]];
    panel.axis = UILayoutConstraintAxisVertical; panel.spacing = 7;
    UIVisualEffectView *card = M3GlassPanel(26); Put(panel,card.contentView,12);
    self.lyricsButton = [M3Button button:@"Текст / LRC" style:M3ButtonOutlined symbol:@"text.alignleft"];
    [self.lyricsButton addTarget:self action:@selector(showLyricsMenu) forControlEvents:UIControlEventTouchUpInside];
    [self.lyricsButton.heightAnchor constraintEqualToConstant:44].active = YES;
    self.lyricCurrent = Text(22,UIFontWeightBold,M3(@"onSurface")); self.lyricCurrent.numberOfLines=0; self.lyricCurrent.textAlignment=NSTextAlignmentCenter;
    self.lyricFollowing = Text(16,UIFontWeightMedium,M3(@"onSurfaceVariant")); self.lyricFollowing.numberOfLines=0; self.lyricFollowing.textAlignment=NSTextAlignmentCenter;
    UIStackView *lines = [[UIStackView alloc] initWithArrangedSubviews:@[self.lyricCurrent,self.lyricFollowing]];
    lines.axis=UILayoutConstraintAxisVertical;lines.spacing=12;
    self.lyricsCard = M3GlassPanel(24);
    lines.translatesAutoresizingMaskIntoConstraints=NO;[self.lyricsCard.contentView addSubview:lines];
    NSLayoutConstraint *top=[lines.topAnchor constraintEqualToAnchor:self.lyricsCard.contentView.topAnchor constant:18];
    NSLayoutConstraint *bottom=[lines.bottomAnchor constraintEqualToAnchor:self.lyricsCard.contentView.bottomAnchor constant:-18];
    top.priority=999;bottom.priority=999;
    [NSLayoutConstraint activateConstraints:@[top,bottom,[lines.leadingAnchor constraintEqualToAnchor:self.lyricsCard.contentView.leadingAnchor constant:18],[lines.trailingAnchor constraintEqualToAnchor:self.lyricsCard.contentView.trailingAnchor constant:-18]]];
    self.lyricsCard.hidden=YES;
    UIView *coverHost=[UIView new];
    self.coverBox.translatesAutoresizingMaskIntoConstraints=NO;[coverHost addSubview:self.coverBox];
    NSLayoutConstraint *coverWidth=[self.coverBox.widthAnchor constraintEqualToAnchor:coverHost.widthAnchor];coverWidth.priority=750;
    [NSLayoutConstraint activateConstraints:@[
        [self.coverBox.centerXAnchor constraintEqualToAnchor:coverHost.centerXAnchor],
        [self.coverBox.topAnchor constraintEqualToAnchor:coverHost.topAnchor],
        [self.coverBox.bottomAnchor constraintEqualToAnchor:coverHost.bottomAnchor],
        [self.coverBox.widthAnchor constraintLessThanOrEqualToAnchor:coverHost.widthAnchor],
        [self.coverBox.widthAnchor constraintLessThanOrEqualToConstant:self.embedded?288:460],
        coverWidth
    ]];
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[coverHost,self.titleLabel,self.artistLabel,card,self.lyricsButton,self.lyricsCard]];
    stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 13;
    stack.translatesAutoresizingMaskIntoConstraints = NO; [self.playerView addSubview:stack];
    // Centred and capped on iPad; scrolls on smaller phones.
    NSLayoutConstraint *width = [stack.widthAnchor constraintEqualToAnchor:self.playerView.frameLayoutGuide.widthAnchor constant:-16]; width.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.playerView.frameLayoutGuide.centerXAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:460],
        [stack.widthAnchor constraintLessThanOrEqualToAnchor:self.playerView.frameLayoutGuide.widthAnchor constant:-16],
        width,
        [stack.topAnchor constraintEqualToAnchor:self.playerView.contentLayoutGuide.topAnchor constant:10],
        [stack.bottomAnchor constraintEqualToAnchor:self.playerView.contentLayoutGuide.bottomAnchor constant:-10],
        [self.playerView.contentLayoutGuide.widthAnchor constraintEqualToAnchor:self.playerView.frameLayoutGuide.widthAnchor]
    ]];
}

- (void)createQueue {
    self.queueTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.queueTable.backgroundColor=UIColor.clearColor; self.queueTable.rowHeight=60;
    self.queueTable.dataSource=self; self.queueTable.delegate=self;
    self.queueTable.separatorColor=[UIColor colorWithWhite:1 alpha:0.13];
    [self.queueTable registerClass:UITableViewCell.class forCellReuseIdentifier:@"track"];
    UIButton *shuffle = [M3Button button:@"Перемешать" style:M3ButtonTonal symbol:@"shuffle"];
    [shuffle addTarget:self action:@selector(shuffleQueue) forControlEvents:UIControlEventTouchUpInside];
    self.queueEdit = [M3Button button:@"Порядок" style:M3ButtonOutlined symbol:@"line.3.horizontal"];
    [self.queueEdit addTarget:self action:@selector(editQueue) forControlEvents:UIControlEventTouchUpInside];
    UIButton *clear=[M3Button button:@"Очистить" style:M3ButtonOutlined symbol:@"trash"];
    [clear addTarget:self action:@selector(clearQueue) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *top=[[UIStackView alloc] initWithArrangedSubviews:@[shuffle,self.queueEdit]];top.axis=UILayoutConstraintAxisHorizontal;top.distribution=UIStackViewDistributionFillEqually;top.spacing=8;
    [top.heightAnchor constraintEqualToConstant:44].active=YES; [clear.heightAnchor constraintEqualToConstant:44].active=YES;
    UILabel *hint=Text(13,UIFontWeightMedium,M3(@"onSurfaceVariant"));hint.text=@"Порядок меняет только очередь, не медиатеку.";hint.numberOfLines=2;hint.textAlignment=NSTextAlignmentCenter;
    self.queueView=[[UIStackView alloc] initWithArrangedSubviews:@[top,clear,hint,self.queueTable]];
    self.queueView.axis=UILayoutConstraintAxisVertical;self.queueView.spacing=8;Put(self.queueView,self.body,0);
}
- (void)changeTab {
    NSInteger tab = self.tabs.selectedSegmentIndex;
    self.playerView.hidden = tab != 0; self.libraryView.hidden = tab != 1; self.queueView.hidden = tab != 2;
    if(tab!=1)[self.search resignFirstResponder];
    if(tab==2)[self.queueTable reloadData];
}
- (void)configureEmbeddedPage:(YMCLocalPage)page {
    self.embedded=YES; self.embeddedPage=page;
    if(!self.isViewLoaded)return;
    self.tabs.hidden=YES;
    self.closeButton.hidden=YES;
    self.headerStack.hidden=page!=YMCLocalPageLibrary;
    self.metaStack.hidden=page!=YMCLocalPageLibrary;
    self.rootStack.spacing=page==YMCLocalPageLibrary?10:4;
    self.tabs.selectedSegmentIndex=page;
    self.heading.text=page==YMCLocalPageLibrary?@"Мои файлы":page==YMCLocalPageQueue?@"Локальная очередь":@"Сейчас играет";
    self.importButton.hidden=page!=YMCLocalPageLibrary;
    self.settingsButton.hidden=YES;
    [self changeTab]; [self refresh];
}
// Selection in the host downloads page starts audio without jumping to a custom screen.
// The native Player and Queue pages offer corresponding local views.
- (void)openPlayer { if(self.embedded)return; self.tabs.selectedSegmentIndex = 0; [self changeTab]; }
- (NSArray<NSString *> *)idsForTracks:(NSArray<NSDictionary *> *)tracks {
    NSMutableArray *ids=[NSMutableArray array];for(NSDictionary *t in tracks)if(t[@"id"])[ids addObject:t[@"id"]];return ids.copy;
}
- (NSDictionary *)trackForID:(NSString *)identifier {
    if(!identifier)return nil;
    for(NSDictionary *t in self.allRows)if([t[@"id"] isEqual:identifier])return t;return nil;
}
- (void)refreshRows {
    NSArray *source=self.allRows ?: @[];
    NSString *name=@"Все треки";
    if(self.playlistID){
        NSMutableArray *list=[NSMutableArray array];
        for(NSString *idv in [self.lab tracksInPlaylist:self.playlistID]){NSDictionary *t=[self trackForID:idv];if(t)[list addObject:t];}source=list.copy;
        for(NSDictionary *p in self.lab.playlists)if([p[@"id"] isEqual:self.playlistID]){name=p[@"name"];break;}
    } else if(self.favoritesOnly) {
        NSMutableArray *list=[NSMutableArray array];for(NSDictionary *t in source)if([self.lab isFavorite:t[@"id"]])[list addObject:t];source=list.copy;name=@"Избранное";
    } else if(self.recentOnly) {
        NSDictionary *stats=self.lab.statistics;NSMutableArray *list=[NSMutableArray array];
        for(NSDictionary *t in source)if([stats[t[@"id"]][@"last"] doubleValue]>0)[list addObject:t];
        [list sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [stats[b[@"id"]][@"last"] compare:stats[a[@"id"]][@"last"]];}];
        source=list.copy;name=@"Недавние";
    }
    NSString *query=[self.search.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(query.length){NSMutableArray *matches=[NSMutableArray array];for(NSDictionary *t in source)if([t[@"title"] localizedCaseInsensitiveContainsString:query]||[t[@"artist"] localizedCaseInsensitiveContainsString:query])[matches addObject:t];source=matches.copy;}
    self.rows=source;
    [self.collectionButton setTitle:name forState:UIControlStateNormal];
    self.empty.hidden=self.rows.count>0;
    self.empty.text=query.length?@"Ничего не найдено.":(self.playlistID||self.favoritesOnly||self.recentOnly?@"Здесь пока нет треков. Добавь их из меню трека.":@"Здесь будут твои треки.\nНажми «+», чтобы импортировать музыку из Файлов.");
    [self.table reloadData];[self.queueTable reloadData];
}
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {[self refreshRows];}
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {[searchBar resignFirstResponder];}
- (void)refresh {
    self.allRows = self.store.tracks ?: @[];
    [self.playQueue retainIDs:[NSSet setWithArray:[self idsForTracks:self.allRows]]];
    [self refreshRows];
    NSDictionary *t = [self currentTrack];
    UIImage *art = CoverImage([self.store artworkURLForTrack:t ?: @{}]);
    self.currentArt=art;
    UIImage *fallback = [UIImage systemImageNamed:@"waveform" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:92 weight:UIImageSymbolWeightUltraLight]];
    self.coverView.image = art ?: fallback; self.coverView.contentMode = art ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    self.backdrop.image = art; self.miniCover.image = art ?: [UIImage systemImageNamed:@"waveform"];
    self.titleLabel.text = t[@"title"] ?: @"Выбери трек";
    self.artistLabel.text = [t[@"artist"] length] ? t[@"artist"] : (t ? @"Локальный файл" : @"Музыка из твоих Файлов");
    self.miniTitle.text = t[@"title"] ?: @"Ничего не играет";
    self.miniArtist.text = self.artistLabel.text;
    if (!self.importing && !self.exporting && self.store) self.status.text = [NSString stringWithFormat:@"Локальная медиатека · %lu",(unsigned long)self.allRows.count];
    self.exportButton.enabled = t != nil && !self.exporting; self.progress.enabled = t != nil; self.lyricsButton.enabled=t!=nil;
    self.lyrics=[[YMCLabLyrics alloc] initWithText:[self.lab lyricsForTrack:t[@"id"]]];self.activeLyric=-2;
    [self applyAppearance]; [self updatePlaybackUI];
}

- (void)updatePlaybackUI {
    [self updateCrossfade];
    BOOL playing = self.audio.isPlaying;
    NSString *symbol = playing ? @"pause.fill" : @"play.fill";
    NSString *verb = playing ? @"Пауза" : @"Воспроизвести";
    for (UIButton *button in @[self.playButton,self.miniPlayButton]) {
        [button setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        button.accessibilityLabel = verb; button.enabled = self.allRows.count > 0;
    }
    double position = self.audio.currentTime, duration = self.audio.duration;
    if (!self.scrubbing) self.progress.value = duration > 0 ? position / duration : 0;
    self.elapsedLabel.text = TimeText(self.scrubbing ? duration*self.progress.value : position);
    self.durationLabel.text = TimeText(duration);
    self.progress.accessibilityValue = self.elapsedLabel.text;
    [self updateLyricAt:position];
    double now=NSProcessInfo.processInfo.systemUptime;
    double delta=YMCLabListeningDelta(self.lastTick,now,playing&&self.lastPlaying&&self.lastTickID&&[self.lastTickID isEqual:self.currentID]);
    if(delta>0)[self.lab recordSeconds:delta forTrack:self.currentID];
    self.lastPlaying=playing;self.lastTickID=self.currentID;self.lastTick=now;
    if(now-self.lastFlush>15){[self.lab flush];self.lastFlush=now;}
}

// Only user-imported, already local audio. Default is off. Never touches the host's streaming audio pipeline.
- (void)cancelCrossfade {
    self.incomingAudio.delegate=nil;[self.incomingAudio stop];self.incomingAudio=nil;self.incomingID=nil;
    [self.pendingFadeAudio stop];self.pendingFadeAudio=nil;self.pendingFadeID=nil;self.failedFadeID=nil;
    self.audio.volume=1;self.fadeLength=0;
}
- (void)promoteCrossfade {
    AVAudioPlayer *incoming=self.incomingAudio;NSString *identifier=self.incomingID;
    if(!incoming||!identifier)return;
    self.audio.delegate=nil;[self.audio stop];self.audio=incoming;self.audio.delegate=self;self.audio.volume=1;
    self.currentID=identifier;[self.playQueue select:identifier];self.incomingAudio=nil;self.incomingID=nil;self.pendingFadeAudio=nil;self.pendingFadeID=nil;self.failedFadeID=nil;self.fadeLength=0;
    self.audio.numberOfLoops=self.repeatTrack?-1:0; self.lastPlaying=NO;[self.lab recordPlay:identifier];[self.lab flush];[self refresh];
}
- (void)updateCrossfade {
    if(self.updatingFade)return;
    self.updatingFade=YES;
    @try {
        if(self.incomingAudio){
            if(!self.audio.isPlaying){[self promoteCrossfade];return;}
            if(!self.incomingAudio.isPlaying){[self cancelCrossfade];return;}
            double progress=YMCLabFadeProgress(self.fadeStart,self.audio.currentTime,self.fadeLength);
            // Smooth equal-power-shaped gains with conservative headroom (sum <= 1).
            YMCLabFadeGains gains=YMCLabCrossfadeGains(progress);
            self.audio.volume=(float)gains.outgoing;self.incomingAudio.volume=(float)gains.incoming;
            if(progress>=0.999)[self promoteCrossfade];
            return;
        }
        NSInteger wanted=[self.lab.appearance[@"crossfade"] integerValue];
        if(!wanted||!self.audio.isPlaying||self.repeatTrack||self.scrubbing||!self.view.window)return;
        NSTimeInterval remaining=self.audio.duration-self.audio.currentTime;
        NSString *nextID=self.playQueue.next;if(!nextID||remaining>wanted||remaining<0.15)return;
        if([self.failedFadeID isEqual:nextID]||remaining>self.audio.duration/2)return;
        // Construct the next local player once; shorter incoming files may need a narrower window.
        if(![self.pendingFadeID isEqual:nextID]){
            [self.pendingFadeAudio stop];self.pendingFadeAudio=nil;self.pendingFadeID=nil;
            NSDictionary *track=[self trackForID:nextID];NSURL *url=track?[self.store fileURLForTrack:track]:nil;
            if(!url){self.failedFadeID=nextID;return;}
            self.pendingFadeAudio=[[AVAudioPlayer alloc]initWithContentsOfURL:url error:nil];
            if(!self.pendingFadeAudio){self.failedFadeID=nextID;return;}self.pendingFadeID=nextID;
        }
        AVAudioPlayer *candidate=self.pendingFadeAudio;
        double effective=YMCLabFadeDuration(self.audio.duration,candidate.duration,wanted);
        if(effective<=0||remaining>effective)return;
        candidate.volume=0;if(![candidate prepareToPlay]||![candidate play]){[candidate stop];self.pendingFadeAudio=nil;self.pendingFadeID=nil;self.failedFadeID=nextID;return;}
        self.incomingAudio=candidate;self.incomingID=nextID;self.pendingFadeAudio=nil;self.pendingFadeID=nil;self.fadeStart=self.audio.currentTime;
        self.fadeLength=MAX(0.1,remaining);candidate.delegate=self;
    } @finally {self.updatingFade=NO;}
}
- (BOOL)mayStart {
    // Separate local audio from Yandex playback rather than hijacking its remote commands or streams.
    NSNumber *rate = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate];
    if ([rate isKindOfClass:NSNumber.class] && rate.doubleValue > 0.01 && !self.audio.isPlaying) {
        [self alert:@"Пауза Яндекс Музыки" message:@"Сначала поставь текущую композицию Яндекса на паузу, затем запусти свой трек."];
        return NO;
    }
    return YES;
}
- (void)playTrack:(NSDictionary *)track {
    if (![self mayStart]) return;
    NSURL *url = [self.store fileURLForTrack:track];
    if (!url) { [self alert:@"Файл недоступен" message:@"Импортируй его заново из Файлов."]; return; }
    NSError *error = nil;
    AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&error];
    if (!player) { [self alert:@"Не удалось открыть" message:error.localizedDescription ?: @"Этот формат не поддерживается системой."]; return; }
    [self cancelCrossfade];[self.audio stop]; self.audio = player; self.audio.delegate = self;
    self.currentID = track[@"id"]; [self.playQueue append:self.currentID]; [self.playQueue select:self.currentID];
    self.lastPlaying=NO;self.audio.numberOfLoops = self.repeatTrack ? -1 : 0;
    // The host owns the audio session category and lock-screen controls; do not overwrite them.
    if (![AVAudioSession.sharedInstance setActive:YES error:&error] || ![self.audio play])
        [self alert:@"Не удалось начать" message:error.localizedDescription ?: @"Аудиосистема сейчас недоступна."];
    else {[self.lab recordPlay:self.currentID];[self.lab flush];}
    [self refresh];
}
- (void)togglePlay {
    if (self.audio.isPlaying) { [self cancelCrossfade];[self.audio pause]; }
    else if (!self.audio && self.allRows.count) {
        if(!self.playQueue.items.count)[self.playQueue resetWithIDs:[self idsForTracks:self.allRows] current:nil];
        NSDictionary *track=[self trackForID:self.playQueue.next ?: self.playQueue.items.firstObject];
        if(track)[self playTrack:track];
    }
    else if (self.audio && [self mayStart]) {
        NSError *error = nil;
        if (![AVAudioSession.sharedInstance setActive:YES error:&error] || ![self.audio play])
            [self alert:@"Не удалось начать" message:error.localizedDescription ?: @"Аудиосистема сейчас недоступна."];
    }
    [self updatePlaybackUI];
}
- (void)step:(NSInteger)offset {
    [self cancelCrossfade];if(!self.playQueue.items.count)[self.playQueue resetWithIDs:[self idsForTracks:self.allRows] current:self.currentID];
    NSString *identifier=offset>0?self.playQueue.next:self.playQueue.previous;
    NSDictionary *track=[self trackForID:identifier];if(track)[self playTrack:track];
}
- (void)shuffleQueue {[self cancelCrossfade];[self.playQueue shuffleUpcoming];[self.queueTable reloadData];}
- (void)clearQueue {[self cancelCrossfade];[self.playQueue clearUpcoming];[self.queueTable reloadData];}
- (void)editQueue {
    BOOL editing=!self.queueTable.editing;[self.queueTable setEditing:editing animated:YES];
    [self.queueEdit setTitle:editing?@"Готово":@"Порядок" forState:UIControlStateNormal];
}
- (void)previousTrack { [self cancelCrossfade];if (self.audio.currentTime > 3) { self.audio.currentTime = 0; [self updatePlaybackUI]; } else [self step:-1]; }
- (void)nextTrack { [self step:1]; }
- (void)toggleRepeat:(UIButton *)sender {
    [self cancelCrossfade];self.repeatTrack = !self.repeatTrack; self.audio.numberOfLoops = self.repeatTrack ? -1 : 0;
    sender.selected = self.repeatTrack;
    [sender setTitle:self.repeatTrack ? @"Повтор ✓" : @"Повтор" forState:UIControlStateNormal];
}
- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if(player==self.incomingAudio){[self cancelCrossfade];return;}
    if (player != self.audio) return;
    if(flag && self.incomingAudio){[self promoteCrossfade];return;}
    if(flag){NSDictionary *track=[self trackForID:self.playQueue.next];if(track)[self playTrack:track];}
    [self updatePlaybackUI];
}
- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    if(player==self.incomingAudio){[self cancelCrossfade];return;}
    if (player == self.audio) { [self cancelCrossfade];[player pause]; [self updatePlaybackUI]; [self alert:@"Ошибка звука" message:error.localizedDescription ?: @"Файл не читается."]; }
}
- (void)beginSeek { [self cancelCrossfade];self.scrubbing = YES; }
- (void)seekChanged { [self cancelCrossfade];if (self.audio) self.audio.currentTime = self.audio.duration*self.progress.value; [self updatePlaybackUI]; }
- (void)endSeek { self.scrubbing = NO; [self updatePlaybackUI]; }

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return table==self.queueTable?self.playQueue.items.count:self.rows.count; }
- (NSDictionary *)trackAt:(NSIndexPath *)indexPath table:(UITableView *)table {
    if(table==self.queueTable){NSArray *ids=self.playQueue.items;return indexPath.row<ids.count?[self trackForID:ids[indexPath.row]]:nil;}
    return indexPath.row<self.rows.count?self.rows[indexPath.row]:nil;
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"track" forIndexPath:indexPath];
    NSDictionary *t = [self trackAt:indexPath table:table] ?: @{};
    UIListContentConfiguration *c = [UIListContentConfiguration subtitleCellConfiguration];
    c.text = [self.lab isFavorite:t[@"id"]] ? [@"♥ " stringByAppendingString:t[@"title"]?:@""] : t[@"title"];
    c.secondaryText = [NSString stringWithFormat:@"%@%@%@",t[@"artist"]?:@"",[t[@"artist"] length]?@" · ":@"",TimeText([t[@"duration"] doubleValue])];
    c.textProperties.color = [t[@"id"] isEqual:self.currentID] ? self.accent : M3(@"onSurface");
    c.secondaryTextProperties.color = M3(@"onSurfaceVariant");
    c.image = CoverImage([self.store artworkURLForTrack:t]) ?: [UIImage systemImageNamed:@"music.note"];
    c.imageProperties.maximumSize = CGSizeMake(46,46); c.imageProperties.cornerRadius = 9; c.imageProperties.tintColor = self.accent;
    cell.contentConfiguration = c; cell.backgroundColor = UIColor.clearColor; cell.accessoryType = UITableViewCellAccessoryDetailButton; cell.tintColor = self.accent;
    cell.showsReorderControl=table==self.queueTable;
    return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [table deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *track=[self trackAt:indexPath table:table];if(!track||![self mayStart])return;
    if(table==self.table)[self.playQueue resetWithIDs:[self idsForTracks:self.rows] current:track[@"id"]];
    [self playTrack:track]; [self openPlayer];
}
- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)indexPath{return table==self.queueTable;}
- (UITableViewCellEditingStyle)tableView:(UITableView *)table editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath{return UITableViewCellEditingStyleNone;}
- (BOOL)tableView:(UITableView *)table shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath{return NO;}
- (void)tableView:(UITableView *)table moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {if(table==self.queueTable){[self cancelCrossfade];[self.playQueue moveFrom:from.row to:to.row];}}
- (void)tableView:(UITableView *)table accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *track=[self trackAt:indexPath table:table];if(!track)return;
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:track[@"title"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if(table==self.queueTable){
        [menu addAction:[UIAlertAction actionWithTitle:@"Убрать из очереди" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){
            [self cancelCrossfade];if([track[@"id"] isEqual:self.currentID]){[self.audio stop];self.audio=nil;self.currentID=nil;}
            [self.playQueue remove:track[@"id"]];[self refresh];
        }]];
    }else{
        [menu addAction:[UIAlertAction actionWithTitle:[self.lab isFavorite:track[@"id"]]?@"Убрать из избранного":@"В избранное" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){if(![self.lab toggleFavorite:track[@"id"]])[self alert:@"Не сохранено" message:@"Локальные метаданные недоступны."];[self refreshRows];}]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Играть следующим" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self cancelCrossfade];[self.playQueue playNext:track[@"id"]];[self.queueTable reloadData];}]];
        [menu addAction:[UIAlertAction actionWithTitle:@"В конец очереди" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self.playQueue append:track[@"id"]];[self.queueTable reloadData];}]];
        [menu addAction:[UIAlertAction actionWithTitle:@"Добавить в плейлист" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self afterDialog:^{[self choosePlaylistFor:track];}];}]];
        if(self.playlistID)[menu addAction:[UIAlertAction actionWithTitle:@"Убрать из этого плейлиста" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self.lab removeTrack:track[@"id"] fromPlaylist:self.playlistID];[self refreshRows];}]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"Экспортировать оригинал в Файлы" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self afterDialog:^{[self exportTrack:track];}];}]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Изменить название и исполнителя" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){[self afterDialog:^{[self editTrack:track];}];}]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Удалить локальную копию" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a){[self afterDialog:^{[self confirmRemove:track];}];}]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = [table cellForRowAtIndexPath:indexPath] ?: table;
    menu.popoverPresentationController.sourceRect = menu.popoverPresentationController.sourceView.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)afterDialog:(void (^)(void))action {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{if(self.view.window && !self.presentedViewController)action();});
}
- (void)showSheet:(UIAlertController *)sheet anchor:(UIView *)anchor {
    sheet.popoverPresentationController.sourceView=anchor ?: self.view;
    sheet.popoverPresentationController.sourceRect=sheet.popoverPresentationController.sourceView.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)showCollections {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Медиатека" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Все треки" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){self.playlistID=nil;self.favoritesOnly=NO;self.recentOnly=NO;[self refreshRows];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Избранное" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){self.playlistID=nil;self.favoritesOnly=YES;self.recentOnly=NO;[self refreshRows];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Недавние" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){self.playlistID=nil;self.favoritesOnly=NO;self.recentOnly=YES;[self refreshRows];}]];
    for(NSDictionary *p in self.lab.playlists){
        NSString *title=[NSString stringWithFormat:@"%@ (%lu)",p[@"name"],(unsigned long)[p[@"tracks"] count]];
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){self.playlistID=p[@"id"];self.favoritesOnly=NO;self.recentOnly=NO;[self refreshRows];}]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Новый плейлист" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self createPlaylistFor:nil];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Импорт локального M3U" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self importM3U];}];}]];
    if(self.playlistID)[a addAction:[UIAlertAction actionWithTitle:@"Экспорт M3U" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self exportM3U];}];}]];
    if(self.playlistID)[a addAction:[UIAlertAction actionWithTitle:@"Удалить выбранный плейлист" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self deleteSelectedPlaylist];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.collectionButton];
}

- (void)importM3U {
    if(self.importing||self.exporting||self.lyricsImportID)return;
    self.playlistImport=YES;
    UTType *m3u=[UTType typeWithFilenameExtension:@"m3u"], *m3u8=[UTType typeWithFilenameExtension:@"m3u8"];
    NSMutableArray *types=[NSMutableArray arrayWithObject:UTTypePlainText];if(m3u)[types addObject:m3u];if(m3u8)[types addObject:m3u8];
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:types asCopy:YES];
    picker.delegate=self;[self presentViewController:picker animated:YES completion:nil];
}
- (void)readM3UURL:(NSURL *)url {
    if(!url.isFileURL)return;
    NSArray *tracks=self.allRows.copy;YMCLabState *lab=self.lab;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSString *text=[self readLocalText:url];
        NSDictionary *result=text?[YMCLabPlaylist matchM3U:text tracks:tracks]:@{};
        NSArray *ids=result[@"ids"]?:@[];NSString *pid=nil;
        if(ids.count)pid=[lab createPlaylist:url.lastPathComponent.stringByDeletingPathExtension trackIDs:ids];
        dispatch_async(dispatch_get_main_queue(),^{
            if(pid){self.playlistID=pid;self.favoritesOnly=NO;self.recentOnly=NO;[self refreshRows];
                [self alert:@"Плейлист импортирован" message:[NSString stringWithFormat:@"Совпало: %lu\nНе найдено или неоднозначно: %@\nСетевые ссылки пропущены: %@",(unsigned long)ids.count,result[@"unmatched"],result[@"remote"]]];
            }else [self alert:@"Нет совпадений" message:@"Сначала импортируй свои аудиофайлы. M3U сопоставляет только имена уже добавленных файлов; ссылки на музыку не загружает."];
        });
    });
}
- (void)exportM3U {
    if(self.importing||self.exporting||!self.playlistID)return;
    NSMutableArray *tracks=[NSMutableArray array];for(NSString *identifier in [self.lab tracksInPlaylist:self.playlistID]){NSDictionary *t=[self trackForID:identifier];if(t)[tracks addObject:t];}
    NSURL *dir=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSError *error=nil;NSFileManager *fm=NSFileManager.defaultManager;
    if(![fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&error]){[self alert:@"Не сохранено" message:error.localizedDescription?:@"Ошибка папки."];return;}
    NSURL *url=[dir URLByAppendingPathComponent:@"YMcensure-playlist.m3u8"];
    if(![[YMCLabPlaylist exportM3U:tracks] writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:&error]){[fm removeItemAtURL:dir error:nil];[self alert:@"Не сохранено" message:error.localizedDescription?:@"Ошибка файла."];return;}
    self.exporting=YES;self.exportDirectory=dir;
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForExportingURLs:@[url] asCopy:YES];picker.delegate=self;[self presentViewController:picker animated:YES completion:nil];
}
- (void)createPlaylistFor:(NSDictionary *)track {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Новый плейлист" message:@"Локальная коллекция, файлы не дублируются." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Название";}];
    __weak UIAlertController *weakAlert=a;
    [a addAction:[UIAlertAction actionWithTitle:@"Создать" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){
        NSString *pid=[self.lab createPlaylist:weakAlert.textFields.firstObject.text ?: @""];
        if(!pid){[self afterDialog:^{[self alert:@"Не сохранено" message:@"Проверь название и свободное место."]; }];return;}
        if(track && ![self.lab addTrack:track[@"id"] toPlaylist:pid]){[self afterDialog:^{[self alert:@"Плейлист создан" message:@"Трек добавить не удалось."]; }];}
        self.playlistID=pid;self.favoritesOnly=NO;self.recentOnly=NO;[self refreshRows];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
- (void)deleteSelectedPlaylist {
    NSString *pid=self.playlistID;if(!pid)return;
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Удалить плейлист?" message:@"Треки и исходные файлы останутся в медиатеке." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Удалить" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x){
        if(![self.lab deletePlaylist:pid]){[self afterDialog:^{[self alert:@"Не удалено" message:@"Локальное хранилище недоступно."]; }];return;}
        self.playlistID=nil;[self refreshRows];
    }]];[self presentViewController:a animated:YES completion:nil];
}
- (void)choosePlaylistFor:(NSDictionary *)track {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"В плейлист" message:track[@"title"] preferredStyle:UIAlertControllerStyleActionSheet];
    for(NSDictionary *p in self.lab.playlists){
        [a addAction:[UIAlertAction actionWithTitle:p[@"name"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){
            if(![self.lab addTrack:track[@"id"] toPlaylist:p[@"id"]])[self afterDialog:^{[self alert:@"Не сохранено" message:@"Локальное хранилище недоступно."]; }];[self refreshRows];
        }]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Новый плейлист" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self createPlaylistFor:track];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.table];
}

- (void)applyAppearance {
    NSDictionary *look=self.lab.appearance;
    NSInteger bg=[look[@"background"] integerValue], shape=[look[@"cover"] integerValue], alignment=[look[@"alignment"] integerValue];
    UIColor *accent=[look[@"accent"] integerValue]==1?LabCoverAccent(self.currentArt):M3(@"primary");
    self.accent=accent;
    self.progress.minimumTrackTintColor=accent;self.playButton.tintColor=accent;self.coverView.tintColor=accent;
    self.miniCover.tintColor=accent;self.miniPlayButton.tintColor=accent;self.lyricCurrent.textColor=accent;
    UIColor *deep=[UIColor colorWithRed:0.04 green:0.06 blue:0.13 alpha:1];
    UIColor *other=[UIColor colorWithRed:0.13 green:0.06 blue:0.22 alpha:1];
    if(bg==1){
        other=[accent colorWithAlphaComponent:0.55];self.backdrop.hidden=YES;self.styleBlur.hidden=YES;
        self.shade.backgroundColor=[UIColor colorWithWhite:0 alpha:0.15];
    }else if(bg==2){
        self.backdrop.hidden=NO;self.styleBlur.hidden=YES;self.shade.backgroundColor=[UIColor colorWithWhite:0 alpha:0.62];
    }else if(bg==3){
        deep=UIColor.blackColor;other=UIColor.blackColor;self.backdrop.hidden=YES;self.styleBlur.hidden=YES;self.shade.backgroundColor=UIColor.clearColor;
    }else{
        self.backdrop.hidden=NO;self.styleBlur.hidden=NO;self.shade.backgroundColor=[UIColor colorWithWhite:0 alpha:0.50];
    }
    self.gradient.colors=@[(id)other.CGColor,(id)deep.CGColor];self.palette.backgroundColor=deep;
    self.coverBox.layer.cornerRadius=shape==1?10:shape==2?self.coverBox.bounds.size.width/2:26;
    self.titleLabel.textAlignment=alignment?NSTextAlignmentLeft:NSTextAlignmentCenter;
    self.artistLabel.textAlignment=self.titleLabel.textAlignment;
    [self.table reloadData];[self.queueTable reloadData];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.gradient.frame=self.palette.bounds;
    NSInteger shape=[self.lab.appearance[@"cover"] integerValue];
    self.coverBox.layer.cornerRadius=shape==1?10:shape==2?self.coverBox.bounds.size.width/2:26;
}
- (void)showLabMenu {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Настроить плеер" message:@"Оформление сохраняется только в локальной медиатеке." preferredStyle:UIAlertControllerStyleActionSheet];
    NSDictionary *options=@{@"background":@[@"Стекло",@"Северное сияние",@"Обложка",@"AMOLED"],@"cover":@[@"Скруглённая",@"Квадрат",@"Круг"],@"alignment":@[@"По центру",@"Слева"],@"accent":@[@"Золотой",@"От обложки"],@"crossfade":@[@"Выкл.",@"1 сек",@"2 сек",@"3 сек",@"4 сек",@"5 сек",@"6 сек"]};
    NSArray *keys=@[@"background",@"cover",@"alignment",@"accent",@"crossfade"];NSArray *names=@[@"Фон",@"Форма обложки",@"Выравнивание",@"Акцент",@"Плавный переход"];
    for(NSUInteger i=0;i<keys.count;i++){NSString *key=keys[i],*name=names[i];NSArray *choices=options[key];NSInteger index=[self.lab.appearance[key] integerValue];NSString *value=index<choices.count?choices[index]:choices[0];
        [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ · %@",name,value] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self showAppearanceChoices:key name:name choices:choices];}];}]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Пресеты оформления" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self showPresets];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Статистика прослушивания" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self showStats];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.view];
}
- (void)showAppearanceChoices:(NSString *)key name:(NSString *)name choices:(NSArray<NSString *> *)choices {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSInteger selected=[self.lab.appearance[key] integerValue];
    [choices enumerateObjectsUsingBlock:^(NSString *value, NSUInteger idx,__unused BOOL *stop){
        NSString *title=(NSInteger)idx==selected?[@"✓ " stringByAppendingString:value]:value;
        [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){
            if(![self.lab setAppearanceValue:(NSInteger)idx forKey:key]){[self afterDialog:^{[self alert:@"Не сохранено" message:@"Локальные метаданные недоступны."]; }];return;}
            if([key isEqual:@"crossfade"])[self cancelCrossfade];
            [self applyAppearance];
        }]];
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.view];
}
- (void)showPresets {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Мои пресеты" message:@"Локальные стили фона, обложки, акцента и текста." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить текущий стиль" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self savePreset];}];}]];
    for(NSDictionary *preset in self.lab.presets)[a addAction:[UIAlertAction actionWithTitle:preset[@"name"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self presetActions:preset];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.view];
}
- (void)savePreset {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Название пресета" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Например, Neon";}];
    __weak UIAlertController *weakA=a;
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){if(![self.lab saveAppearancePreset:weakA.textFields.firstObject.text?:@""])[self afterDialog:^{[self alert:@"Не сохранено" message:@"Укажи название и проверь свободное место."]; }];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
- (void)presetActions:(NSDictionary *)preset {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:preset[@"name"] message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Применить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){if([self.lab applyAppearancePreset:preset[@"id"]])[self applyAppearance];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Удалить пресет" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x){[self.lab deleteAppearancePreset:preset[@"id"]];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
- (NSString *)statsText {
    [self.lab flush];NSDictionary *stats=self.lab.statistics;
    double seconds=0;NSInteger plays=0;
    for(NSDictionary *v in stats.allValues){seconds+=[v[@"seconds"] doubleValue];plays+=[v[@"plays"] integerValue];}
    NSArray *keys=[stats.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){return [stats[b][@"seconds"] compare:stats[a][@"seconds"]];}];
    NSMutableString *message=[NSMutableString stringWithFormat:@"Время: %ld мин\nЗапусков треков: %ld",(long)(seconds/60),(long)plays];
    NSUInteger count=0;for(NSString *key in keys){NSDictionary *track=[self trackForID:key];if(!track)continue;[message appendFormat:@"\n%lu. %@ · %ld мин",(unsigned long)++count,track[@"title"],(long)([stats[key][@"seconds"] doubleValue]/60)];if(count>=5)break;}
    return message.copy;
}
- (void)showStats { [self alert:@"Твоя статистика" message:[self statsText]]; }

- (void)updateLyricAt:(double)position {
    if(!self.lyricsOpen||self.lyricsCard.hidden)return;
    NSInteger idx=[self.lyrics lineAtTime:position];
    if(idx==self.activeLyric)return;self.activeLyric=idx;
    NSArray *lines=self.lyrics.lines;
    if(!lines.count){
        NSString *text=self.lyrics.plainText;self.lyricCurrent.text=text.length?(text.length>360?[[text substringToIndex:360] stringByAppendingString:@"…"]:text):@"Добавь свой текст или LRC.";
        self.lyricFollowing.text=text.length?@"Обычный текст · без тайминга":@"";return;
    }
    self.lyricCurrent.text=idx>=0?lines[idx][@"text"]:@"♪";
    self.lyricFollowing.text=idx+1<(NSInteger)lines.count?lines[idx+1][@"text"]:@"";
}
- (void)reloadLyrics {
    self.lyrics=[[YMCLabLyrics alloc] initWithText:[self.lab lyricsForTrack:self.currentID]];
    self.activeLyric=-2;self.lyricsOpen=YES;self.lyricsCard.hidden=NO;[self updateLyricAt:self.audio.currentTime];
}
- (void)showLyricsMenu {
    if(!self.currentID)return;NSString *identifier=self.currentID;
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Текст этого трека" message:@"Текст и настоящие отметки LRC добавляются только из твоих файлов или буфера." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:self.lyricsOpen?@"Скрыть текст":@"Показать текст" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){
        self.lyricsOpen=!self.lyricsOpen;self.lyricsCard.hidden=!self.lyricsOpen;self.activeLyric=-2;[self updateLyricAt:self.audio.currentTime];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Импортировать LRC / TXT" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self importLyricsFor:identifier];}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Вставить с буфера" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){
        NSString *text=UIPasteboard.generalPasteboard.string;if(!text.length||![self.lab setLyrics:text forTrack:identifier]){[self afterDialog:^{[self alert:@"Не сохранено" message:@"Буфер пуст, текст слишком большой или хранилище недоступно."]; }];return;}[self reloadLyrics];
    }]];
    if([self.lab lyricsForTrack:identifier].length){
        [a addAction:[UIAlertAction actionWithTitle:@"Открыть текст целиком" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self showFullLyrics];}];}]];
        [a addAction:[UIAlertAction actionWithTitle:@"Убрать текст" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x){[self afterDialog:^{[self confirmClearLyrics:identifier];}];}]];
    }
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[self showSheet:a anchor:self.lyricsButton];
}
- (void)confirmClearLyrics:(NSString *)identifier {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Убрать локальный текст?" message:@"Аудио и исходный LRC не изменятся." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Убрать" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *x){if([self.lab setLyrics:@"" forTrack:identifier])[self reloadLyrics];}]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)closeTextPreview {[self dismissViewControllerAnimated:YES completion:nil];}
- (void)showFullLyrics {
    UIViewController *vc=[UIViewController new];vc.title=@"Локальный текст";vc.view.backgroundColor=M3(@"surface");
    UITextView *view=[UITextView new];view.text=self.lyrics.plainText;view.editable=NO;view.selectable=YES;view.font=M3Font(@"bodyLarge");view.textColor=M3(@"onSurface");view.backgroundColor=UIColor.clearColor;
    view.translatesAutoresizingMaskIntoConstraints=NO;[vc.view addSubview:view];
    [NSLayoutConstraint activateConstraints:@[[view.leadingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.leadingAnchor constant:8],[view.trailingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor constant:-8],[view.topAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.topAnchor],[view.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor]]];
    vc.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closeTextPreview)];
    [self presentViewController:[[UINavigationController alloc]initWithRootViewController:vc] animated:YES completion:nil];
}
- (void)importLyricsFor:(NSString *)identifier {
    if(self.importing||self.exporting||!identifier)return;
    self.lyricsImportID=identifier;
    UTType *lrc=[UTType typeWithFilenameExtension:@"lrc"];
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:lrc?@[UTTypePlainText,lrc]:@[UTTypePlainText] asCopy:YES];
    picker.delegate=self;[self presentViewController:picker animated:YES completion:nil];
}
- (NSString *)readLocalText:(NSURL *)url {
    if(!url.isFileURL)return nil;
    BOOL access=[url startAccessingSecurityScopedResource];NSNumber *size=nil;NSString *text=nil;
    @try {
        if([url getResourceValue:&size forKey:NSURLFileSizeKey error:nil]&&size.unsignedLongLongValue>0&&size.unsignedLongLongValue<=512000){
            NSData *data=[NSData dataWithContentsOfURL:url];
            if(data.length&&data.length<=512000){text=[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding];if(!text)text=[[NSString alloc]initWithData:data encoding:NSUnicodeStringEncoding];}
        }
    } @finally {if(access)[url stopAccessingSecurityScopedResource];}
    return text;
}
- (void)readLyricsURL:(NSURL *)url identifier:(NSString *)identifier {
    if(!url.isFileURL)return;
    YMCLabState *lab=self.lab;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSString *text=[self readLocalText:url];BOOL ok=text.length&&[lab setLyrics:text forTrack:identifier];
        dispatch_async(dispatch_get_main_queue(),^{if(ok){if([identifier isEqual:self.currentID])[self reloadLyrics];}else[self alert:@"Текст не импортирован" message:@"Нужен небольшой текстовый TXT или LRC в UTF-8/UTF-16."];});
    });
}
- (void)editTrack:(NSDictionary *)track {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Сведения о треке" message:@"Изменятся название и исполнитель в медиатеке. Исходный аудиофайл останется прежним." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Название"; f.text=track[@"title"];}];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Исполнитель"; f.text=track[@"artist"];}];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *aa){
        NSError *error = nil;
        if (![self.store updateTrack:track title:a.textFields[0].text ?: @"" artist:a.textFields[1].text ?: @"" error:&error])
            [self alert:@"Не удалось сохранить" message:error.localizedDescription ?: @"Проверь свободное место."];
        [self refresh];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)confirmRemove:(NSDictionary *)track {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Удалить локальную копию?" message:@"Исходный файл в приложении Файлы не изменится." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Удалить" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *aa){
        [self cancelCrossfade];if ([self.currentID isEqual:track[@"id"]]) { [self.audio stop]; self.audio = nil; self.currentID = nil; }
        NSError *error = nil; if (![self.store removeTrack:track error:&error]) [self alert:@"Не удалось удалить" message:error.localizedDescription ?: @"Попробуй ещё раз."];
        else { [self.lab removeMetadataForTrack:track[@"id"]]; [self.playQueue remove:track[@"id"]]; }
        [self refresh];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)importFiles {
    if (self.importing || self.exporting || !self.store) return;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    picker.allowsMultipleSelection = YES; picker.delegate = self; self.exporting = NO;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)exportCurrent { NSDictionary *t=[self currentTrack]; if (t) [self exportTrack:t]; }
- (void)exportTrack:(NSDictionary *)track {
    if (self.exporting || self.importing) return;
    NSURL *source = [self.store fileURLForTrack:track];
    if (!source) { [self alert:@"Файл недоступен" message:@"Импортируй его заново."]; return; }
    // Export only the bytes the user imported. Use a disposable staging directory
    // so the saved copy has its original filename rather than the internal UUID.
    NSString *original = [track[@"original"] isKindOfClass:NSString.class] ? [track[@"original"] lastPathComponent] : source.lastPathComponent;
    if (!original.length || [original isEqual:@"."] || [original isEqual:@".."]) original = source.lastPathComponent;
    NSURL *dir = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *file = [dir URLByAppendingPathComponent:original];
    self.exporting = YES; self.importButton.enabled = NO; self.exportButton.enabled = NO;
    self.status.text = @"Готовлю файл…"; [self.spinner startAnimating];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSError *error = nil; NSFileManager *fm = [NSFileManager defaultManager];
        BOOL ok = [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:&error] &&
                  [fm copyItemAtURL:source toURL:file error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.spinner stopAnimating];
            if (!ok || !self.view.window || self.presentedViewController) {
                [fm removeItemAtURL:dir error:nil]; self.exporting = NO;
                self.importButton.enabled = self.store != nil; [self refresh];
                if (!ok) [self alert:@"Не удалось экспортировать" message:error.localizedDescription ?: @"Проверь свободное место."];
                return;
            }
            self.exportDirectory = dir;
            UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[file] asCopy:YES];
            picker.delegate = self; [self presentViewController:picker animated:YES completion:nil];
        });
    });
}
- (void)clearExport {
    if (self.exportDirectory) [[NSFileManager defaultManager] removeItemAtURL:self.exportDirectory error:nil];
    self.exportDirectory = nil; self.exporting = NO;
    self.importButton.enabled = self.store != nil && !self.importing;
    self.exportButton.enabled = [self currentTrack] != nil;
    if (!self.importing && self.store) self.status.text = [NSString stringWithFormat:@"Локальная медиатека · %lu",(unsigned long)self.allRows.count];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller { self.lyricsImportID=nil;self.playlistImport=NO; [self clearExport]; }
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if(self.playlistImport){self.playlistImport=NO;[self readM3UURL:urls.firstObject];return;}
    if(self.lyricsImportID){NSString *identifier=self.lyricsImportID;self.lyricsImportID=nil;[self readLyricsURL:urls.firstObject identifier:identifier];return;}
    if (self.exporting) { [self clearExport]; return; }
    self.importing = YES; self.importButton.enabled = NO; self.status.text = @"Импортирую файлы…"; [self.spinner startAnimating];
    YMCLocalMediaStore *store = self.store;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSUInteger added = 0; NSMutableArray *errors = [NSMutableArray array];
        for (NSURL *url in urls) {
            @autoreleasepool {
                NSError *e = nil;
                if ([store importFile:url error:&e]) added++;
                else if (errors.count < 3) [errors addObject:[NSString stringWithFormat:@"%@: %@",url.lastPathComponent,e.localizedDescription ?: @"не получилось"]];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.importing = NO; self.importButton.enabled = YES; [self.spinner stopAnimating]; [self refresh];
            if (errors.count) [self alert:[NSString stringWithFormat:@"Добавлено: %lu",(unsigned long)added] message:[errors componentsJoinedByString:@"\n"]];
        });
    });
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.tick) {
        __weak typeof(self) weakSelf = self;
        self.tick = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *t){[weakSelf updatePlaybackUI];}];
    }
}
- (void)appBackground:(NSNotification *)notification { [self cancelCrossfade];[self.audio pause]; [self updatePlaybackUI];[self.lab flush]; }
- (void)interrupted:(NSNotification *)notification {
    if ([notification.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue] == AVAudioSessionInterruptionTypeBegan) {
        [self cancelCrossfade];[self.audio pause]; [self updatePlaybackUI];
    }
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || (!self.embedded && self.presentingViewController == nil)) { [self cancelCrossfade];[self.audio pause];[self.lab flush]; [self.tick invalidate]; self.tick = nil; }
}

- (void)close {
    if(self.embedded){if(self.returnToHost)self.returnToHost(); return;}
    [self cancelCrossfade];[self.audio pause]; [self.lab flush]; [self.tick invalidate]; self.tick = nil;
    UIWindow *previous = self.previousKeyWindow;
    [self dismissViewControllerAnimated:YES completion:^{[previous makeKeyWindow];}];
}
- (void)dealloc {
    [self.tick invalidate]; [_incomingAudio stop];[_pendingFadeAudio stop];[self.audio stop]; [_lab flush]; [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (_exportDirectory) [[NSFileManager defaultManager] removeItemAtURL:_exportDirectory error:nil];
}
@end

void YMCShowLocalPlayer(UIViewController *presenter) {
    if (!presenter || presenter.presentedViewController) return;
    YMCLocalPlayerVC *vc = [YMCLocalPlayerVC new]; vc.modalPresentationStyle = UIModalPresentationFullScreen;
    UIWindow *window = presenter.view.window;
    for (UIWindow *w in window.windowScene.windows) if (w.isKeyWindow && w != window) { vc.previousKeyWindow = w; break; }
    [window makeKeyWindow];
    [presenter presentViewController:vc animated:YES completion:nil];
}


// Embedded session is owned once; transfer only after detaching from the old host.
static YMCLocalPlayerVC *NativeSession(void) {
    static YMCLocalPlayerVC *vc;
    if(!vc){vc=[YMCLocalPlayerVC new];vc.embedded=YES;vc.embeddedPage=YMCLocalPageLibrary;}
    return vc;
}
UIViewController *YMCNativeLocalController(void){return NativeSession();}
void YMCNativeLocalConfigure(YMCLocalPage page, void (^returnToHost)(void)){
    YMCLocalPlayerVC *vc=NativeSession();vc.returnToHost=returnToHost;[vc configureEmbeddedPage:page];[vc loadViewIfNeeded];
}
void YMCNativeLocalPause(void) {
    YMCLocalPlayerVC *vc=NativeSession();if(!vc.isViewLoaded)return;
    [vc cancelCrossfade]; [vc.audio pause]; [vc updatePlaybackUI]; [vc.lab flush]; [vc.tick invalidate]; vc.tick=nil;
}
UIMenu *YMCNativeLocalSettingsMenu(UIViewController *presenter) {
    YMCLocalPlayerVC *vc=NativeSession();[vc loadViewIfNeeded];__weak UIViewController *weakPresenter=presenter;
    NSArray *keys=@[@"background",@"cover",@"alignment",@"accent",@"crossfade"];
    NSArray *names=@[@"Фон",@"Форма обложки",@"Выравнивание",@"Акцент",@"Плавный переход"];
    NSArray *choices=@[@[@"Стекло",@"Северное сияние",@"Обложка",@"AMOLED"],@[@"Скруглённая",@"Квадрат",@"Круг"],@[@"По центру",@"Слева"],@[@"Золотой",@"От обложки"],@[@"Выкл.",@"1 сек",@"2 сек",@"3 сек",@"4 сек",@"5 сек",@"6 сек"]];
    NSMutableArray *menus=[NSMutableArray array];
    for(NSUInteger i=0;i<keys.count;i++){
        NSString *key=keys[i];NSMutableArray *actions=[NSMutableArray array];
        for(NSUInteger j=0;j<[choices[i] count];j++){
            UIAction *a=[UIAction actionWithTitle:choices[i][j] image:nil identifier:nil handler:^(__unused UIAction *action){
                [vc.lab setAppearanceValue:j forKey:key];if([key isEqual:@"crossfade"])[vc cancelCrossfade];[vc applyAppearance];
            }];
            a.state=[vc.lab.appearance[key] integerValue]==j?UIMenuElementStateOn:UIMenuElementStateOff;[actions addObject:a];
        }
        [menus addObject:[UIMenu menuWithTitle:names[i] children:actions]];
    }
    NSMutableArray *presets=[NSMutableArray array];
    [presets addObject:[UIAction actionWithTitle:@"Сохранить текущий стиль" image:[UIImage systemImageNamed:@"plus"] identifier:nil handler:^(__unused UIAction *a){
        UIViewController *host=weakPresenter;if(!host||host.presentedViewController)return;
        UIAlertController *dialog=[UIAlertController alertControllerWithTitle:@"Название пресета" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [dialog addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Aurora";}];__weak UIAlertController *weakDialog=dialog;
        [dialog addAction:[UIAlertAction actionWithTitle:@"Сохранить" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x){[vc.lab saveAppearancePreset:weakDialog.textFields.firstObject.text?:@""];}]];
        [dialog addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];[host presentViewController:dialog animated:YES completion:nil];
    }]];
    for(NSDictionary *preset in vc.lab.presets){
        NSString *identifier=preset[@"id"];
        [presets addObject:[UIMenu menuWithTitle:preset[@"name"] children:@[
            [UIAction actionWithTitle:@"Применить" image:nil identifier:nil handler:^(__unused UIAction *a){[vc.lab applyAppearancePreset:identifier];[vc applyAppearance];}],
            [UIAction actionWithTitle:@"Удалить" image:nil identifier:nil handler:^(__unused UIAction *a){[vc.lab deleteAppearancePreset:identifier];}]
        ]]];
    }
    [menus addObject:[UIMenu menuWithTitle:@"Пресеты" children:presets]];
    [menus addObject:[UIAction actionWithTitle:@"Статистика прослушивания" image:[UIImage systemImageNamed:@"chart.bar"] identifier:nil handler:^(__unused UIAction *a){
        UIViewController *host=weakPresenter;if(!host||host.presentedViewController)return;
        UIAlertController *dialog=[UIAlertController alertControllerWithTitle:@"Твоя статистика" message:[vc statsText] preferredStyle:UIAlertControllerStyleAlert];
        [dialog addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];[host presentViewController:dialog animated:YES completion:nil];
    }]];
    return [UIMenu menuWithTitle:@"Оформление локальной музыки" children:menus];
}
