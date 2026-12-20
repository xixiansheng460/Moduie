#import "YGMSettingsSheetViewController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMManager.h"
#import "YGMGridViewController.h"

@interface YGMSettingsSheetViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong) UIButton *dimButton;
@property (nonatomic, strong) UIView *cardView;
@property (nonatomic, strong) UIView *headerView;
@property (nonatomic, strong) UIView *grabberView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *doneButton;
@property (nonatomic, strong) UIScrollView *scrollView;

@property (nonatomic, strong) UIButton *layoutButton;
@property (nonatomic, strong) UIButton *widgetButton;
@property (nonatomic, strong) UIButton *autoButton;
@property (nonatomic, strong) NSArray<UIButton *> *columnButtons;
@property (nonatomic, strong) UILabel *bgSectionLabel;
@property (nonatomic, strong) UIButton *pickBGButton;
@property (nonatomic, strong) UIButton *clearBGButton;
@property (nonatomic, strong) UILabel *scrimLabel;
@property (nonatomic, strong) UISlider *scrimSlider;

@property (nonatomic, assign) BOOL hasBackground;
@property (nonatomic, assign) BOOL dismissing;
@property (nonatomic, assign) BOOL appeared;
@property (nonatomic, assign) BOOL lastPad;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@end

@implementation YGMSettingsSheetViewController

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (BOOL)isPadLayout {
    CGSize s = self.view.bounds.size;
    return MIN(s.width, s.height) >= 600.0 && s.width > 0.0;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    // 半透明遮罩
    self.dimButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.dimButton.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    [self.dimButton addTarget:self action:@selector(onDimTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.dimButton];

    // 底部宣纸卡片
    self.cardView = [[UIView alloc] initWithFrame:CGRectZero];
    self.cardView.backgroundColor = YGMHexColor(kYGMPaperBG, 0.995);
    self.cardView.layer.cornerRadius = 26.0;
    self.cardView.layer.cornerCurve = kCACornerCurveContinuous;
    self.cardView.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    self.cardView.layer.borderWidth = 0.8;
    self.cardView.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    self.cardView.clipsToBounds = YES;
    [self.view addSubview:self.cardView];

    // 顶栏（抓手 + 标题 + 完成）
    self.headerView = [[UIView alloc] initWithFrame:CGRectZero];
    self.headerView.backgroundColor = [UIColor clearColor];
    [self.cardView addSubview:self.headerView];

    self.grabberView = [[UIView alloc] initWithFrame:CGRectZero];
    self.grabberView.backgroundColor = YGMHexColor(kYGMPaperSub, 0.38);
    self.grabberView.layer.cornerRadius = 2.5;
    [self.headerView addSubview:self.grabberView];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 设置", YGMConfigTitle()];
    self.titleLabel.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    self.titleLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.headerView addSubview:self.titleLabel];

    self.doneButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.doneButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [self.doneButton setTitle:@"完成" forState:UIControlStateNormal];
    [self.doneButton setTitleColor:YGMHexColor(kYGMPaperText, 1.0) forState:UIControlStateNormal];
    self.doneButton.backgroundColor = YGMHexColor(0xEFE3CE, 0.96);
    self.doneButton.layer.cornerRadius = 15.0;
    self.doneButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.doneButton.layer.borderWidth = 0.8;
    self.doneButton.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    [self.doneButton addTarget:self action:@selector(onDoneTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.headerView addSubview:self.doneButton];

    self.pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.headerView addGestureRecognizer:self.pan];

    // 内容滚动区
    self.scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.scrollView.backgroundColor = [UIColor clearColor];
    self.scrollView.showsVerticalScrollIndicator = NO;
    self.scrollView.alwaysBounceVertical = NO;
    self.scrollView.delaysContentTouches = NO;
    [self.cardView addSubview:self.scrollView];

    // 原有选项（竖向胶囊条）
    self.layoutButton = [self makeRowButtonWithTitle:@"恢复原生布局" action:@selector(onLayoutTapped)];
    self.widgetButton = [self makeRowButtonWithTitle:@"显示小挂件" action:@selector(onWidgetTapped)];
    self.autoButton = [self makeRowButtonWithTitle:@"自动（推荐）" action:@selector(onAutoTapped)];
    NSMutableArray<UIButton *> *cols = [NSMutableArray array];
    for (NSInteger n = 3; n <= 6; n++) {
        UIButton *b = [self makeRowButtonWithTitle:[NSString stringWithFormat:@"每排 %ld 个应用", (long)n]
                                            action:@selector(onColumnTapped:)];
        b.tag = n;
        [cols addObject:b];
    }
    self.columnButtons = cols;

    // 背景区
    self.bgSectionLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.bgSectionLabel.text = @"自定义背景";
    self.bgSectionLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightBold];
    self.bgSectionLabel.textColor = YGMHexColor(kYGMPaperSub, 1.0);
    self.pickBGButton = [self makeRowButtonWithTitle:@"选择背景…" action:@selector(onPickBackgroundTapped)];
    self.clearBGButton = [self makeRowButtonWithTitle:@"恢复宣纸背景" action:@selector(onClearBackgroundTapped)];

    self.scrimLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.scrimLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.scrimLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.scrimLabel.text = @"背景蒙版 35%";

    self.scrimSlider = [[UISlider alloc] initWithFrame:CGRectZero];
    self.scrimSlider.minimumValue = 0.0;
    self.scrimSlider.maximumValue = 0.8;
    self.scrimSlider.value = 0.35;
    self.scrimSlider.minimumTrackTintColor = YGMHexColor(kYGMGold, 1.0);
    self.scrimSlider.maximumTrackTintColor = YGMHexColor(0xD9CBB3, 1.0);
    self.scrimSlider.thumbTintColor = YGMHexColor(kYGMPaperText, 1.0);
    [self.scrimSlider addTarget:self action:@selector(onScrimChanged:) forControlEvents:UIControlEventValueChanged];

    NSMutableArray<UIView *> *all = [NSMutableArray arrayWithObjects:self.layoutButton, self.widgetButton, self.autoButton, nil];
    [all addObjectsFromArray:cols];
    [all addObject:self.bgSectionLabel];
    [all addObjectsFromArray:@[self.pickBGButton, self.clearBGButton, self.scrimLabel, self.scrimSlider]];
    for (UIView *v in all) {
        [self.scrollView addSubview:v];
    }

    [self refreshFromState];
}

- (UIButton *)makeRowButtonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:YGMHexColor(kYGMPaperText, 1.0) forState:UIControlStateNormal];
    b.backgroundColor = YGMHexColor(0xEFE3CE, 0.96);
    b.layer.cornerRadius = 22.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 0.8;
    b.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

#pragma mark - 状态刷新

- (void)refreshFromState {
    if (!self.isViewLoaded) {
        return;
    }
    YGMManager *manager = [YGMManager shared];
    BOOL native = [manager isNativeMode];
    BOOL hidden = [manager isWidgetHidden];
    [self.layoutButton setTitle:(native ? @"切换到主题宫格" : @"恢复原生布局") forState:UIControlStateNormal];
    [self.widgetButton setTitle:(hidden ? @"显示小挂件" : @"隐藏小挂件") forState:UIControlStateNormal];

    BOOL pad = [self isPadLayout];
    self.lastPad = pad;
    NSInteger mode = YGMConfigColumns();
    NSString *autoTitle = pad ? @"自动（横屏 6 / 竖屏 5）" : @"自动（推荐）";
    [self.autoButton setTitle:((mode == 0) ? [@"✓ " stringByAppendingString:autoTitle] : autoTitle) forState:UIControlStateNormal];
    for (UIButton *b in self.columnButtons) {
        NSString *title = [NSString stringWithFormat:@"每排 %ld 个应用", (long)b.tag];
        if (mode == b.tag) {
            title = [@"✓ " stringByAppendingString:title];
        }
        [b setTitle:title forState:UIControlStateNormal];
    }

    self.hasBackground = YGMConfigHasBackground();
    [self.pickBGButton setTitle:(self.hasBackground ? @"更换背景…" : @"选择背景…") forState:UIControlStateNormal];
    self.clearBGButton.hidden = !self.hasBackground;
    self.scrimLabel.hidden = !self.hasBackground;
    self.scrimSlider.hidden = !self.hasBackground;
    if (self.hasBackground) {
        CGFloat scrim = YGMConfigBackgroundScrim();
        self.scrimSlider.value = scrim;
        self.scrimLabel.text = [NSString stringWithFormat:@"背景蒙版 %.0f%%", scrim * 100.0];
    }
    [self.view setNeedsLayout];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshFromState];
    [self.view layoutIfNeeded];
    if (!self.appeared) {
        CGFloat h = self.cardView.bounds.size.height;
        self.cardView.transform = CGAffineTransformMakeTranslation(0, h + 40.0);
        self.dimButton.alpha = 0.0;
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.appeared) {
        return;
    }
    self.appeared = YES;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.16 animations:^{
            self.cardView.transform = CGAffineTransformIdentity;
            self.dimButton.alpha = 1.0;
        }];
        return;
    }
    [UIView animateWithDuration:0.36 delay:0.0 usingSpringWithDamping:0.88 initialSpringVelocity:0.25
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.cardView.transform = CGAffineTransformIdentity;
        self.dimButton.alpha = 1.0;
    } completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat W = bounds.size.width;
    CGFloat H = bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL pad = [self isPadLayout];
    if (pad != self.lastPad) {
        self.lastPad = pad;
        NSInteger mode = YGMConfigColumns();
        NSString *autoTitle = pad ? @"自动（横屏 6 / 竖屏 5）" : @"自动（推荐）";
        [self.autoButton setTitle:((mode == 0) ? [@"✓ " stringByAppendingString:autoTitle] : autoTitle) forState:UIControlStateNormal];
    }

    self.dimButton.frame = bounds;
    CGFloat cardW = pad ? MIN(520.0, W - 32.0) : W;
    CGFloat headerH = 58.0;
    CGFloat rowX = 16.0;
    CGFloat rowW = MAX(40.0, cardW - rowX * 2.0);
    CGFloat rowH = 44.0;
    CGFloat gap = 8.0;

    // 先排滚动内容，得到自然高度
    CGFloat y = 4.0;
    NSMutableArray<UIButton *> *topRows = [NSMutableArray arrayWithObjects:self.layoutButton, self.widgetButton, self.autoButton, nil];
    [topRows addObjectsFromArray:self.columnButtons];
    for (UIButton *b in topRows) {
        b.frame = CGRectMake(rowX, y, rowW, rowH);
        y += rowH + gap;
    }

    y += 4.0;
    self.bgSectionLabel.frame = CGRectMake(rowX + 6.0, y, rowW - 12.0, 22.0);
    y += 22.0 + gap;
    self.pickBGButton.frame = CGRectMake(rowX, y, rowW, rowH);
    y += rowH + gap;
    if (!self.clearBGButton.hidden) {
        self.clearBGButton.frame = CGRectMake(rowX, y, rowW, rowH);
        y += rowH + gap;
    }
    if (!self.scrimSlider.hidden) {
        self.scrimLabel.frame = CGRectMake(rowX + 6.0, y, 118.0, rowH);
        CGFloat sliderX = rowX + 6.0 + 118.0 + 6.0;
        self.scrimSlider.frame = CGRectMake(sliderX, y, MAX(60.0, rowX + rowW - 6.0 - sliderX), rowH);
        y += rowH + gap;
    }
    CGFloat contentH = y + 4.0;

    CGFloat maxCardH = MAX(240.0, H - MAX(safe.top, 12.0) - (pad ? 24.0 : 0.0));
    CGFloat cardH = MIN(headerH + contentH + safe.bottom + 10.0, maxCardH);
    self.cardView.frame = CGRectMake(floor((W - cardW) / 2.0), H - cardH, cardW, cardH);

    self.headerView.frame = CGRectMake(0, 0, cardW, headerH);
    self.grabberView.frame = CGRectMake(floor((cardW - 38.0) / 2.0), 8.0, 38.0, 5.0);
    self.doneButton.frame = CGRectMake(cardW - 14.0 - 56.0, 20.0, 56.0, 30.0);
    self.titleLabel.frame = CGRectMake(76.0, 16.0, MAX(40.0, cardW - 152.0), 40.0);

    self.scrollView.frame = CGRectMake(0, headerH, cardW, MAX(0.0, cardH - headerH));
    self.scrollView.contentSize = CGSizeMake(cardW, contentH);
    self.scrollView.contentInset = UIEdgeInsetsMake(0, 0, safe.bottom + 8.0, 0);
}

#pragma mark - 关闭动画

- (void)dismissSheetWithCompletion:(void (^)(void))completion {
    if (self.dismissing) {
        return;
    }
    self.dismissing = YES;
    [self.view endEditing:YES];
    CGFloat h = self.cardView.bounds.size.height + 60.0;
    NSTimeInterval dur = UIAccessibilityIsReduceMotionEnabled() ? 0.14 : 0.24;
    [UIView animateWithDuration:dur delay:0.0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.cardView.transform = CGAffineTransformMakeTranslation(0, h);
        self.dimButton.alpha = 0.0;
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

- (void)onDimTapped {
    [self dismissSheetWithCompletion:nil];
}

- (void)onDoneTapped {
    [self dismissSheetWithCompletion:nil];
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    CGPoint trans = [pan translationInView:self.view];
    if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = MAX(0.0, trans.y);
        self.cardView.transform = CGAffineTransformMakeTranslation(0, dy);
        CGFloat h = MAX(1.0, self.cardView.bounds.size.height);
        self.dimButton.alpha = MAX(0.12, 1.0 - dy / (h * 1.1));
        return;
    }
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        CGFloat dy = trans.y;
        CGFloat vy = [pan velocityInView:self.view].y;
        CGFloat h = MAX(1.0, self.cardView.bounds.size.height);
        if (pan.state == UIGestureRecognizerStateEnded && (dy > h * 0.25 || (vy > 600.0 && dy > 24.0))) {
            [self dismissSheetWithCompletion:nil];
        } else {
            [UIView animateWithDuration:0.24 delay:0.0 usingSpringWithDamping:0.9 initialSpringVelocity:0.2
                                options:UIViewAnimationOptionAllowUserInteraction animations:^{
                self.cardView.transform = CGAffineTransformIdentity;
                self.dimButton.alpha = 1.0;
            } completion:nil];
        }
    }
}

#pragma mark - 选项动作

- (void)onLayoutTapped {
    // 先收起面板再切布局，避免隐藏宫格时把弹层一起藏掉
    [self dismissSheetWithCompletion:^{
        [[YGMManager shared] toggleLayout];
    }];
}

- (void)onWidgetTapped {
    [[YGMManager shared] toggleWidgetVisibility];
    [self dismissSheetWithCompletion:nil];
}

- (void)onAutoTapped {
    YGMConfigSetColumns(0);
    if ([self.delegate respondsToSelector:@selector(settingsSheetDidSelectColumns:mode:)]) {
        [self.delegate settingsSheetDidSelectColumns:self mode:0];
    }
    [self refreshFromState];
}

- (void)onColumnTapped:(UIButton *)sender {
    NSInteger n = sender.tag;
    YGMConfigSetColumns(n);
    if ([self.delegate respondsToSelector:@selector(settingsSheetDidSelectColumns:mode:)]) {
        [self.delegate settingsSheetDidSelectColumns:self mode:n];
    }
    [self refreshFromState];
}

- (void)onPickBackgroundTapped {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage, UTTypeMovie]
                                                                                                         asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    picker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)onClearBackgroundTapped {
    if ([self.delegate respondsToSelector:@selector(settingsSheetDidRequestClearBackground:)]) {
        [self.delegate settingsSheetDidRequestClearBackground:self];
    }
}

- (void)onScrimChanged:(UISlider *)slider {
    CGFloat v = slider.value;
    self.scrimLabel.text = [NSString stringWithFormat:@"背景蒙版 %.0f%%", v * 100.0];
    if ([self.delegate respondsToSelector:@selector(settingsSheet:didChangeBackgroundScrim:)]) {
        [self.delegate settingsSheet:self didChangeBackgroundScrim:v];
    }
}

#pragma mark - UIDocumentPickerDelegate

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) {
        return;
    }
    if ([self.delegate respondsToSelector:@selector(settingsSheetDidPickBackgroundURL:url:)]) {
        [self.delegate settingsSheetDidPickBackgroundURL:self url:url];
    }
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    YGMLog(@"背景选择已取消");
}

@end