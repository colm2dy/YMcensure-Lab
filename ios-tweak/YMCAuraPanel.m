// SPDX-License-Identifier: MIT
#import "YMCAuraPanel.h"
#import "YMCTheme.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>

@interface YMCAuraPage : UIViewController <UIDocumentPickerDelegate>
@property(nonatomic, strong) UIStackView *stack;
@property(nonatomic, strong) UILabel *status;
@property(nonatomic, weak) UIDocumentPickerViewController *picker;
@property(nonatomic, copy) void (^closed)(void);
@end

@implementation YMCAuraPage
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = [UIColor colorWithWhite:.075 alpha:1];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePage)];
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    self.stack = [UIStackView new];
    self.stack.axis = UILayoutConstraintAxisVertical;
    self.stack.spacing = 16;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:self.stack];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [self.stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
        [self.stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [self.stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:18],
        [self.stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-28],
        [self.stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40]
    ]];
    self.status = M3SettingsLabel(@"bodyMedium", @"onSurface", @"");
    self.status.accessibilityTraits |= UIAccessibilityTraitUpdatesFrequently;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.stack.bounds.size.width;
    if (width <= 0) return;
    for (UIView *view in self.stack.arrangedSubviews)
        if ([view isKindOfClass:M3Button.class])
            [(M3Button *)view fitSettingsWidth:width traits:self.traitCollection];
}
- (void)addNote:(NSString *)note {
    [self.stack addArrangedSubview:M3SettingsLabel(@"bodySmall", @"onSurfaceVariant", note)];
}
- (M3Button *)button:(NSString *)title icon:(NSString *)symbol action:(SEL)action identifier:(NSString *)identifier {
    M3Button *button = [M3Button button:title style:M3ButtonTonal symbol:symbol];
    button.accessibilityIdentifier = identifier;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [self.stack addArrangedSubview:button];
    return button;
}
- (void)selectTypes:(NSArray<UTType *> *)types {
    if (self.presentedViewController || !self.view.window) return;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForOpeningContentTypes:types asCopy:NO];
    picker.allowsMultipleSelection = NO;
    self.picker = picker;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    if (controller == self.picker) self.picker = nil;
}
- (void)closePage {
    if (self.presentedViewController) return;
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.navigationController.isBeingDismissed || !self.navigationController.presentingViewController) {
        void (^block)(void) = self.closed;
        self.closed = nil;
        if (block) dispatch_async(dispatch_get_main_queue(), block);
    }
}
@end

@interface YMCAuraHero : UIView
@end
@implementation YMCAuraHero
+ (Class)layerClass { return CAGradientLayer.class; }
@end

@interface YMCAuraCoverPage : YMCAuraPage
@property(nonatomic, strong) YMCAuraHero *hero;
@property(nonatomic, strong) YMCAuraCoverView *cover;
@property(nonatomic, strong) UILabel *placeholder;
@property(nonatomic, strong) M3Button *chooseButton, *removeButton;
@property(nonatomic, strong) UISwitch *motion, *colors;
@end

@implementation YMCAuraCoverPage
- (UISwitch *)toggle:(NSString *)name identifier:(NSString *)identifier {
    UILabel *label = M3SettingsLabel(@"bodyMedium", @"onSurface", name);
    label.isAccessibilityElement = NO;
    UISwitch *toggle = [UISwitch new];
    toggle.accessibilityLabel = name;
    toggle.accessibilityIdentifier = identifier;
    [toggle addTarget:self action:@selector(updateToggle:) forControlEvents:UIControlEventValueChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label, toggle]];
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentCenter;
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    [self.stack addArrangedSubview:row];
    return toggle;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Обложка меню";
    self.view.accessibilityIdentifier = @"ymc.cover.page";
    self.hero = [YMCAuraHero new];
    self.hero.layer.cornerRadius = 28;
    self.hero.clipsToBounds = YES;
    [self.stack addArrangedSubview:self.hero];
    CAGradientLayer *gradient = (CAGradientLayer *)self.hero.layer;
    gradient.startPoint = CGPointMake(0, 0); gradient.endPoint = CGPointMake(1, 1);
    UIView *frame = [UIView new];
    frame.layer.cornerRadius = 20;
    frame.clipsToBounds = YES;
    frame.backgroundColor = [UIColor colorWithWhite:1 alpha:.08];
    frame.translatesAutoresizingMaskIntoConstraints = NO;
    [self.hero addSubview:frame];
    self.cover = [YMCAuraCoverView new];
    self.cover.contentMode = UIViewContentModeScaleAspectFill;
    self.cover.translatesAutoresizingMaskIntoConstraints = NO;
    self.cover.isAccessibilityElement = NO;
    [frame addSubview:self.cover];
    self.placeholder = M3SettingsLabel(@"headlineSmall", @"primary", @"YMc");
    self.placeholder.translatesAutoresizingMaskIntoConstraints = NO;
    self.placeholder.isAccessibilityElement = NO;
    [frame addSubview:self.placeholder];
    NSLayoutConstraint *ideal = [frame.widthAnchor constraintEqualToConstant:196];
    ideal.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [frame.topAnchor constraintEqualToAnchor:self.hero.topAnchor constant:22],
        [frame.bottomAnchor constraintEqualToAnchor:self.hero.bottomAnchor constant:-22],
        [frame.centerXAnchor constraintEqualToAnchor:self.hero.centerXAnchor], ideal,
        [frame.widthAnchor constraintLessThanOrEqualToAnchor:self.hero.widthAnchor constant:-24],
        [frame.heightAnchor constraintEqualToAnchor:frame.widthAnchor],
        [self.cover.leadingAnchor constraintEqualToAnchor:frame.leadingAnchor],
        [self.cover.trailingAnchor constraintEqualToAnchor:frame.trailingAnchor],
        [self.cover.topAnchor constraintEqualToAnchor:frame.topAnchor],
        [self.cover.bottomAnchor constraintEqualToAnchor:frame.bottomAnchor],
        [self.placeholder.centerXAnchor constraintEqualToAnchor:frame.centerXAnchor],
        [self.placeholder.centerYAnchor constraintEqualToAnchor:frame.centerYAnchor]
    ]];
    [self.stack addArrangedSubview:self.status];
    self.chooseButton = [self button:@"Выбрать обложку" icon:@"photo" action:@selector(choose)
                          identifier:@"ymc.cover.choose"];
    [self addNote:@"JPEG, PNG или HEIC до 20 МиБ и 36 Мп. В меню сохраняется только миниатюра. Исходный файл остаётся у тебя."];
    self.motion = [self toggle:@"Плавное приближение" identifier:@"ymc.cover.motion"];
    self.colors = [self toggle:@"Цвета обложки" identifier:@"ymc.cover.colors"];
    [self addNote:@"Движение приостанавливается при экономии энергии, нагреве и системном ограничении движения. Цвета меняют акценты меню."];
    self.removeButton = [self button:@"Убрать обложку" icon:@"trash" action:@selector(removeCover)
                          identifier:@"ymc.cover.remove"];
    [self addNote:@"Соавтор идеи живых обложек — fuckmmw.\nAura for Spotify\nCopyright © 2026 fuckmmw\nOriginal source https://github.com/fuckmmw-afk/aura-spotify"];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(lookChanged:)
                                      name:YMCAuraLookChanged object:YMCAuraLook.shared];
    [YMCAuraLook.shared restore];
    [self update];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.cover.presentationActive = !self.presentedViewController;
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.cover.presentationActive = NO;
}
- (void)lookChanged:(NSNotification *)note { [self update]; }
- (void)update {
    YMCAuraLook *look = YMCAuraLook.shared;
    YMCAuraPalette p = look.colors ? look.palette : YMCAuraGold();
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    ((CAGradientLayer *)self.hero.layer).colors = @[(id)YMCAuraColor(p.top).CGColor, (id)YMCAuraColor(p.bottom).CGColor];
    [CATransaction commit];
    self.cover.image = look.image;
    self.placeholder.hidden = look.image != nil;
    self.cover.motionEnabled = look.motion;
    self.status.text = look.status;
    self.status.textColor = YMCAuraColor(p.accent);
    self.motion.on = look.motion;
    self.colors.on = look.colors;
    self.chooseButton.enabled = !look.busy;
    self.removeButton.enabled = self.motion.enabled = self.colors.enabled = !look.busy && look.image != nil;
    self.hero.isAccessibilityElement = YES;
    self.hero.accessibilityLabel = look.image ? @"Своя обложка меню" : @"Стандартный знак YMc";
}
- (void)updateToggle:(UISwitch *)sender {
    if (sender == self.motion) YMCAuraLook.shared.motion = sender.on;
    if (sender == self.colors) YMCAuraLook.shared.colors = sender.on;
}
- (void)choose {
    if (!YMCAuraLook.shared.busy) [self selectTypes:@[UTTypeJPEG, UTTypePNG, UTTypeHEIC]];
}
- (void)removeCover { [YMCAuraLook.shared remove]; }
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller != self.picker) return;
    self.picker = nil;
    if (urls.count == 1) [YMCAuraLook.shared choose:urls.firstObject];
}
@end

@interface YMCAuraEQPage : YMCAuraPage
@property(nonatomic, strong) NSArray<UISlider *> *sliders;
@property(nonatomic, strong) NSArray<UILabel *> *labels;
@property(nonatomic, strong) M3Button *renderButton, *exportButton, *useButton, *resetButton, *cancelButton;
@property(nonatomic, strong) NSURL *imported;
@property(nonatomic, strong) YMCAuraRenderJob *job;
@property(nonatomic, strong) YMCAuraRenderedFile *result;
@property(nonatomic, copy) BOOL (^apply)(YMCAuraRenderedFile *);
@property(nonatomic) BOOL exporting;
@end

@implementation YMCAuraEQPage
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Эквалайзер файла";
    self.view.accessibilityIdentifier = @"ymc.eq.page";
    [self addNote:@"Обработка своей записи на устройстве. Стриминг и оригинал не меняются. Результат — отдельная копия WAV 16 бит без тегов."];
    NSArray *names = @[@"Низкие · 120 Гц", @"Средние · 1 кГц", @"Высокие · 6 кГц"];
    NSMutableArray *sliders = [NSMutableArray array], *labels = [NSMutableArray array];
    for (NSInteger i = 0; i < YMCAuraBands; ++i) {
        UILabel *label = M3SettingsLabel(@"labelLarge", @"onSurface", @"");
        label.isAccessibilityElement = NO;
        UISlider *slider = [UISlider new];
        slider.minimumValue = -6; slider.maximumValue = 6; slider.value = 0;
        slider.tintColor = M3(@"primary");
        slider.accessibilityLabel = names[i];
        slider.accessibilityIdentifier = [NSString stringWithFormat:@"ymc.eq.band.%ld", (long)i];
        [slider.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
        [slider addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        [labels addObject:label]; [sliders addObject:slider];
        [self.stack addArrangedSubview:label]; [self.stack addArrangedSubview:slider];
        [self.stack setCustomSpacing:2 afterView:label];
    }
    self.sliders = sliders.copy; self.labels = labels.copy;
    self.resetButton = [self button:@"Сбросить полосы" icon:@"arrow.counterclockwise" action:@selector(resetBands)
                         identifier:@"ymc.eq.reset"];
    [self.stack addArrangedSubview:self.status];
    self.renderButton = [self button:self.imported ? @"Обработать этот трек" : @"Выбрать свой аудиофайл"
        icon:@"waveform" action:@selector(render) identifier:@"ymc.eq.render"];
    self.cancelButton = [self button:@"Остановить обработку" icon:@"stop" action:@selector(cancel)
                          identifier:@"ymc.eq.cancel"];
    self.exportButton = [self button:@"Сохранить WAV в «Файлы»" icon:@"square.and.arrow.up"
                          action:@selector(save) identifier:@"ymc.eq.save"];
    if (self.imported && self.apply)
        self.useButton = [self button:@"Подключить к треку на паузе" icon:@"headphones"
                           action:@selector(use) identifier:@"ymc.eq.use"];
    [self addNote:@"WAV, MP3, M4A, AAC, AIFF, CAF или FLAC без защиты, если формат поддерживает iOS. Моно или стерео, 22,05–96 кГц. До 15 минут и 128 МиБ для каждого файла. При необходимости уровень понижается для защиты от перегрузки."];
    [self resetBands];
}
- (YMCAuraGains)gains {
    YMCAuraGains gains = {{0}};
    for (NSUInteger i = 0; i < YMCAuraBands; ++i) gains.db[i] = self.sliders[i].value;
    return gains;
}
- (void)controls {
    BOOL busy = self.job != nil, changed = NO;
    for (UISlider *slider in self.sliders) {
        slider.enabled = !busy;
        changed |= slider.value != 0;
    }
    self.renderButton.enabled = !busy && changed;
    self.resetButton.enabled = !busy && changed;
    // M3Button owns a required height constraint. Detach conditional rows so
    // UIStackView never adds a conflicting zero-height hiding constraint.
    for (M3Button *button in self.useButton ? @[self.useButton, self.exportButton, self.cancelButton] :
                                           @[self.exportButton, self.cancelButton]) {
        BOOL show = button == self.cancelButton ? busy : self.result != nil && !busy;
        if (!show && button.superview) {
            [self.stack removeArrangedSubview:button]; [button removeFromSuperview];
        } else if (show && !button.superview) {
            NSUInteger index = [self.stack.arrangedSubviews indexOfObjectIdenticalTo:self.renderButton];
            [self.stack insertArrangedSubview:button atIndex:index+1];
        }
    }
    self.renderButton.alpha = self.renderButton.enabled ? 1 : .55;
    self.resetButton.alpha = self.resetButton.enabled ? 1 : .55;
}
- (void)changed:(UISlider *)sender {
    if (self.job) return;
    self.result = nil;
    BOOL changed = NO;
    for (NSUInteger i = 0; i < self.sliders.count; ++i) {
        UISlider *band = self.sliders[i];
        band.value = roundf(band.value);
        changed |= band.value != 0;
        NSString *value = [NSString stringWithFormat:@"%+ld дБ", (long)band.value];
        band.accessibilityValue = value;
        self.labels[i].text = [NSString stringWithFormat:@"%@   %@", band.accessibilityLabel, value];
    }
    self.status.text = changed ? @"Можно обработать файл с выбранными настройками." : @"Измени хотя бы одну полосу.";
    [self controls];
}
- (void)resetBands {
    if (self.job) return;
    for (UISlider *slider in self.sliders) slider.value = 0;
    [self changed:nil];
}
- (void)startFile:(NSURL *)file {
    if (self.job || !file.isFileURL || !self.renderButton.enabled) return;
    self.result = nil;
    self.job = [YMCAuraRenderJob new];
    self.status.text = @"Проверяю пики и готовлю копию…";
    [self controls];
    __weak YMCAuraEQPage *weakSelf = self;
    YMCAuraRenderJob *job = self.job;
    [job start:file gains:self.gains completion:^(YMCAuraRenderedFile *result) {
        YMCAuraEQPage *page = weakSelf;
        if (!page || page.job != job) return;
        page.job = nil;
        page.result = result;
        page.status.text = job.cancelled ? @"Обработка отменена." : result ?
            @"Временная копия готова. Сохрани её перед закрытием." :
            @"Не удалось подготовить копию. Проверь доступ, формат, длительность и свободное место.";
        [page controls];
        if (page.view.window && UIAccessibilityIsVoiceOverRunning())
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, page.status.text);
    }];
}
- (void)render {
    if (self.job || !self.renderButton.enabled) return;
    if (self.imported) [self startFile:self.imported];
    else { self.exporting = NO; [self selectTypes:@[UTTypeAudio]]; }
}
- (void)cancel {
    self.job.cancelled = YES;
    self.status.text = @"Останавливаю обработку…";
}
- (void)save {
    if (!self.result || self.presentedViewController || !self.view.window) return;
    self.exporting = YES;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc]
        initForExportingURLs:@[self.result.file] asCopy:YES];
    self.picker = picker;
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)use {
    if (self.result && self.apply) {
        self.status.text = self.apply(self.result) ? @"Копия подключена. Нажми «Воспроизвести» в плеере." :
            @"Поставь исходный трек на паузу и проверь, что он по-прежнему выбран.";
    }
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (controller != self.picker) return;
    self.picker = nil;
    if (self.exporting) {
        self.exporting = NO;
        if (urls.count) self.status.text = @"«Файлы» подтвердили сохранение копии.";
    } else if (urls.count == 1) [self startFile:urls.firstObject];
}
- (void)dealloc { _job.cancelled = YES; }
@end

static void PresentPage(UIViewController *presenter, YMCAuraPage *page, void (^closed)(void)) {
    if (!presenter.view.window || presenter.presentedViewController) {
        if (closed) closed();
        return;
    }
    page.closed = closed;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
    nav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    nav.navigationBar.tintColor = M3(@"primary");
    [presenter presentViewController:nav animated:!UIAccessibilityIsReduceMotionEnabled() completion:nil];
}
void YMCOpenCoverSettings(UIViewController *presenter, void (^closed)(void)) {
    PresentPage(presenter, [YMCAuraCoverPage new], closed);
}
void YMCOpenFileEqualizer(UIViewController *presenter, NSURL *imported,
                          BOOL (^apply)(YMCAuraRenderedFile *), void (^closed)(void)) {
    YMCAuraEQPage *page = [YMCAuraEQPage new];
    page.imported = imported;
    page.apply = apply;
    PresentPage(presenter, page, closed);
}
