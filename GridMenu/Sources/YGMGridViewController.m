#import "YGMGridViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMTileCell.h"
#import "YGMAppScanner.h"
#import "YGMManager.h"

/// 根视图：在原生搜索框所在的透明条带内放行触摸，让点按直接落到下层 LC 原生搜索框上
@interface YGMGridRootView : UIView
@property (nonatomic, assign) CGFloat passThroughTop;
@property (nonatomic, assign) CGFloat passThroughBottom;
@end
@implementation YGMGridRootView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.passThroughBottom > self.passThroughTop) {
        if (point.y >= self.passThroughTop && point.y < self.passThroughBottom) {
            return nil;
        }
    }
    return [super hitTest:point withEvent:event];
}
@end

@interface YGMGridViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UIView *topMaskView;
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *settingsButton;
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UICollectionViewFlowLayout *flowLayout;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<YGMAppItem *> *apps;
@property (nonatomic, strong) NSArray<YGMAppItem *> *filteredApps;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) NSInteger scanGeneration;
@property (nonatomic, assign) CGFloat lastTileW;
@property (nonatomic, assign) CGSize lastLayoutSize;
@property (nonatomic, assign) NSUInteger lastColumns;
@end

@implementation YGMGridViewController

- (void)loadView {
    YGMGridRootView *v = [[YGMGridRootView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    v.backgroundColor = [UIColor clearColor];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.apps = @[];
    self.filteredApps = @[];
    self.query = @"";
    self.view.backgroundColor = [UIColor clearColor];

    // 宣纸底：原生搜索框上方用 topMask 遮住原生大标题，搜索框条带保持透明，
    // 搜索框下方用 backdrop 铺纸色，保证只露出 LC 原生搜索框。
    self.topMaskView = [[UIView alloc] init];
    self.topMaskView.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.topMaskView.hidden = YES;
    [self.view addSubview:self.topMaskView];

    self.backdropView = [[UIView alloc] init];
    self.backdropView.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    [self.view addSubview:self.backdropView];

    // 顶部标题
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 主题宫格", YGMConfigTitle()];
    self.titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightHeavy];
    self.titleLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.view addSubview:self.titleLabel];

    // 右上角唯一设置按钮（合并：恢复原生 / 显示·隐藏挂件 / 每排数量）
    self.settingsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.settingsButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [self.settingsButton setTitle:@"设置" forState:UIControlStateNormal];
    [self.settingsButton setTitleColor:YGMHexColor(kYGMPaperText, 1.0) forState:UIControlStateNormal];
    self.settingsButton.backgroundColor = YGMHexColor(0xEFE3CE, 0.96);
    self.settingsButton.layer.cornerRadius = 16.0;
    self.settingsButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.settingsButton.layer.borderWidth = 0.8;
    self.settingsButton.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    [self.settingsButton addTarget:self action:@selector(onSettingsTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.settingsButton];

    // 宫格
    self.flowLayout = [[UICollectionViewFlowLayout alloc] init];
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:self.flowLayout];
    self.grid.backgroundColor = [UIColor clearColor];
    self.grid.dataSource = self;
    self.grid.delegate = self;
    self.grid.scrollEnabled = YES;
    self.grid.showsVerticalScrollIndicator = NO;
    self.grid.alwaysBounceVertical = YES;
    self.grid.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.grid.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.grid.clipsToBounds = YES;
    [self.grid registerClass:[YGMTileCell class] forCellWithReuseIdentifier:@"YGMTileCell"];
    [self.view addSubview:self.grid];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.font = [UIFont systemFontOfSize:14.0];
    self.emptyLabel.textColor = YGMHexColor(kYGMPaperSub, 1.0);
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.text = @"加载中…";
    [self.view addSubview:self.emptyLabel];

    [self refreshState];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshState];
    [self reloadApps];
}

- (BOOL)isPadLayoutForSize:(CGSize)size {
    return MIN(size.width, size.height) >= 600.0;
}

- (NSUInteger)effectiveColumnsForSize:(CGSize)size {
    NSInteger mode = YGMConfigColumns();
    if (mode >= 2 && mode <= 6) {
        return (NSUInteger)mode;
    }
    if ([self isPadLayoutForSize:size]) {
        return (size.width > size.height) ? 6 : 5; // iPad 横屏 6 个 / 竖屏 5 个
    }
    NSInteger conf = YGMConfigFileColumns();
    return (NSUInteger)MAX(2, MIN(5, (int)conf));
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat W = bounds.size.width;
    CGFloat H = bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    BOOL pad = [self isPadLayoutForSize:bounds.size];

    // 原生搜索框条带（找不到时为 0）
    CGFloat sTop = MAX(0.0, MIN(self.nativeSearchTop, H));
    CGFloat sBottom = MAX(0.0, MIN(self.nativeSearchBottom, H));
    if (sBottom <= sTop + 1.0) {
        sTop = 0.0;
        sBottom = 0.0;
    }
    YGMGridRootView *root = (YGMGridRootView *)self.view;
    if ([root isKindOfClass:[YGMGridRootView class]]) {
        root.passThroughTop = sTop;
        root.passThroughBottom = sBottom;
    }
    if (sTop > 0.0) {
        self.topMaskView.hidden = NO;
        self.topMaskView.frame = CGRectMake(0, 0, W, sTop);
    } else {
        self.topMaskView.hidden = YES;
        self.topMaskView.frame = CGRectZero;
    }
    self.backdropView.frame = CGRectMake(0, sBottom, W, MAX(0.0, H - sBottom));

    CGFloat margin = pad ? 32.0 : 16.0;
    CGFloat headerH = pad ? 44.0 : 36.0;
    CGFloat contentTop = MAX(safe.top + 6.0, sBottom + 6.0);
    CGFloat titleTop = contentTop;

    self.titleLabel.font = [UIFont systemFontOfSize:(pad ? 22.0 : 19.0) weight:UIFontWeightHeavy];
    self.settingsButton.titleLabel.font = [UIFont systemFontOfSize:(pad ? 15.0 : 13.0) weight:UIFontWeightSemibold];
    CGFloat settingsW = pad ? 78.0 : 68.0;
    CGFloat settingsH = pad ? 36.0 : 32.0;
    self.settingsButton.layer.cornerRadius = settingsH / 2.0;
    self.settingsButton.frame = CGRectMake(W - margin - settingsW, titleTop + (headerH - settingsH) / 2.0, settingsW, settingsH);
    self.titleLabel.frame = CGRectMake(margin, titleTop, MAX(40.0, self.settingsButton.frame.origin.x - margin - 10.0), headerH);

    CGFloat gridTop = titleTop + headerH + (pad ? 10.0 : 6.0);
    self.grid.frame = CGRectMake(0, gridTop, W, MAX(1.0, H - gridTop));

    NSUInteger cols = [self effectiveColumnsForSize:bounds.size];
    BOOL showName = YGMConfigShowName();
    CGFloat sideMargin = pad ? 32.0 : 14.0;
    CGFloat spacing = pad ? 18.0 : ((cols >= 4) ? 10.0 : 12.0);
    CGFloat lineSpacing = pad ? 24.0 : 14.0;
    CGFloat gridW = W - sideMargin * 2.0;
    CGFloat tileW = floor((gridW - spacing * (CGFloat)(cols - 1)) / (CGFloat)cols);
    if (pad) {
        tileW = MIN(tileW, 280.0);
    } else {
        tileW = MIN(tileW, MAX(72.0, MIN(150.0, YGMConfigTileSize())));
    }
    tileW = MAX(tileW, 48.0);
    CGFloat usedW = tileW * (CGFloat)cols + spacing * (CGFloat)(cols - 1);
    CGFloat horizontalInset = MAX(sideMargin, floor((W - usedW) / 2.0));
    CGFloat tileH = tileW + (showName ? (pad ? 27.0 : 23.0) : 2.0);

    self.grid.contentInset = UIEdgeInsetsMake(pad ? 12.0 : 8.0, horizontalInset, safe.bottom + 18.0, horizontalInset);

    if (fabs(tileW - self.lastTileW) > 0.5 || cols != self.lastColumns || !CGSizeEqualToSize(bounds.size, self.lastLayoutSize)) {
        self.lastTileW = tileW;
        self.lastColumns = cols;
        self.lastLayoutSize = bounds.size;
        self.flowLayout.itemSize = CGSizeMake(tileW, tileH);
        self.flowLayout.minimumInteritemSpacing = spacing;
        self.flowLayout.minimumLineSpacing = lineSpacing;
        self.flowLayout.sectionInset = UIEdgeInsetsZero;
        [self.flowLayout invalidateLayout];
    }

    self.emptyLabel.font = [UIFont systemFontOfSize:(pad ? 16.0 : 14.0)];
    self.emptyLabel.frame = CGRectMake(24.0, gridTop + (pad ? 120.0 : 90.0), W - 48.0, 44.0);
    [self updateEmptyState];
}

- (void)refreshState {
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 主题宫格", YGMConfigTitle()];
}

#pragma mark - 设置面板

- (void)onSettingsTapped {
    [self.view endEditing:YES];
    YGMManager *manager = [YGMManager shared];
    BOOL native = [manager isNativeMode];
    BOOL hidden = [manager isWidgetHidden];
    NSInteger mode = YGMConfigColumns();

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%@ · 设置", YGMConfigTitle()]
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:(native ? @"切换到主题宫格" : @"恢复原生布局")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        [[YGMManager shared] toggleLayout];
        [weakSelf refreshState];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:(hidden ? @"显示小挂件" : @"隐藏小挂件")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        [[YGMManager shared] toggleWidgetVisibility];
        [weakSelf refreshState];
    }]];

    NSString *autoTitle = [self isPadLayoutForSize:self.view.bounds.size] ? @"自动（横屏 6 / 竖屏 5）" : @"自动（推荐）";
    [sheet addAction:[UIAlertAction actionWithTitle:((mode == 0) ? [@"✓ " stringByAppendingString:autoTitle] : autoTitle)
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        YGMConfigSetColumns(0);
        [weakSelf applyColumnChange];
    }]];
    for (NSInteger n = 3; n <= 6; n++) {
        NSString *title = [NSString stringWithFormat:@"每排 %ld 个应用", (long)n];
        if (mode == n) {
            title = [@"✓ " stringByAppendingString:title];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:title
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            YGMConfigSetColumns(n);
            [weakSelf applyColumnChange];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];

    sheet.popoverPresentationController.sourceView = self.settingsButton;
    sheet.popoverPresentationController.sourceRect = self.settingsButton.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)applyColumnChange {
    self.lastTileW = 0.0;
    self.lastColumns = 0;
    self.lastLayoutSize = CGSizeZero;
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [self.flowLayout invalidateLayout];
    [self.grid reloadData];
    NSInteger mode = YGMConfigColumns();
    YGMLog(@"每排应用数量切换为 %@（当前 %lu 列，视图 %.0fx%.0f）",
           mode == 0 ? @"自动" : [NSString stringWithFormat:@"固定 %ld", (long)mode],
           (unsigned long)self.lastColumns,
           self.view.bounds.size.width, self.view.bounds.size.height);
}

#pragma mark - 搜索（由 LC 原生搜索框驱动）

- (void)setSearchQuery:(NSString *)query {
    NSString *q = [query ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if ([q isEqualToString:self.query ?: @""]) {
        return;
    }
    self.query = q;
    if (self.isViewLoaded) {
        [self applyFilter];
    }
}

- (NSString *)searchQuery {
    return self.query ?: @"";
}

- (void)applyFilter {
    if (self.query.length == 0) {
        self.filteredApps = self.apps;
    } else {
        NSMutableArray<YGMAppItem *> *matched = [NSMutableArray array];
        for (YGMAppItem *app in self.apps) {
            BOOL hitName = [app.name localizedCaseInsensitiveContainsString:self.query];
            BOOL hitID = app.bundleID.length > 0 && [app.bundleID localizedCaseInsensitiveContainsString:self.query];
            if (hitName || hitID) {
                [matched addObject:app];
            }
        }
        self.filteredApps = matched;
    }
    [self updateEmptyState];
    [self.grid reloadData];
}

- (void)updateEmptyState {
    if (self.loading) {
        self.emptyLabel.text = @"加载中…";
        self.emptyLabel.hidden = NO;
        return;
    }
    if (self.apps.count == 0) {
        self.emptyLabel.text = @"未找到已安装的 App";
        self.emptyLabel.hidden = NO;
        return;
    }
    if (self.filteredApps.count == 0) {
        self.emptyLabel.text = @"没有匹配的应用";
        self.emptyLabel.hidden = NO;
        return;
    }
    self.emptyLabel.hidden = YES;
}

#pragma mark - 数据加载

- (void)reloadApps {
    self.loading = YES;
    [self updateEmptyState];
    NSInteger gen = ++self.scanGeneration;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<YGMAppItem *> *apps = [YGMAppScanner scanApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.scanGeneration) {
                return;
            }
            self.loading = NO;
            self.apps = apps ?: @[];
            [self applyFilter];
            [self.view setNeedsLayout];
            YGMLog(@"主题宫格刷新：%lu 个 App（搜索词=「%@」，匹配 %lu 个；%lu 列）",
                   (unsigned long)self.apps.count,
                   self.query ?: @"",
                   (unsigned long)self.filteredApps.count,
                   (unsigned long)self.lastColumns);
        });
    });
}

#pragma mark - UICollectionView

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.filteredApps.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    YGMTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"YGMTileCell" forIndexPath:indexPath];
    YGMAppItem *app = self.filteredApps[indexPath.item];
    NSUInteger assetCount = MAX((NSUInteger)1, YGMAssetCount());
    [cell configureWithApp:app characterIndex:(NSUInteger)indexPath.item % assetCount showName:YGMConfigShowName()];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.item >= self.filteredApps.count) {
        return;
    }
    YGMAppItem *app = self.filteredApps[indexPath.item];
    [self.view endEditing:YES];
    YGMLog(@"点击格子：%@（%@）", app.name, app.bundleID);
    __weak typeof(self) weakSelf = self;
    [YGMAppScanner launchApp:app completion:^(BOOL success, NSString *message) {
        if (success) {
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            UIViewController *top = YGMNewTopViewController();
            if (!top) {
                top = weakSelf;
            }
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"启动失败"
                                                                           message:message ?: @"未知错误"
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
            [top presentViewController:alert animated:YES completion:nil];
        });
    }];
}

@end