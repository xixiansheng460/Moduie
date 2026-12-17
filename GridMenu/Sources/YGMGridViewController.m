#import "YGMGridViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMTileCell.h"
#import "YGMAppScanner.h"
#import "YGMManager.h"

@interface YGMGridViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *layoutButton;
@property (nonatomic, strong) UIButton *widgetButton;
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UICollectionViewFlowLayout *flowLayout;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<YGMAppItem *> *apps;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) NSInteger scanGeneration;
@property (nonatomic, assign) CGFloat lastTileW;
@property (nonatomic, assign) CGSize lastLayoutSize;
@end

@implementation YGMGridViewController

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    v.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.apps = @[];

    // 顶部标题
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 主题宫格", YGMConfigTitle()];
    self.titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightHeavy];
    self.titleLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.view addSubview:self.titleLabel];

    // 顶部：切换原版布局 / 隐藏挂件
    self.layoutButton = [self makeHeaderButtonWithAction:@selector(onLayoutTapped)];
    [self.view addSubview:self.layoutButton];

    self.widgetButton = [self makeHeaderButtonWithAction:@selector(onWidgetTapped)];
    [self.view addSubview:self.widgetButton];

    // 宫格
    self.flowLayout = [[UICollectionViewFlowLayout alloc] init];
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:self.flowLayout];
    self.grid.backgroundColor = [UIColor clearColor];
    self.grid.dataSource = self;
    self.grid.delegate = self;
    self.grid.scrollEnabled = YES;
    self.grid.showsVerticalScrollIndicator = NO;
    self.grid.alwaysBounceVertical = YES;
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

- (UIButton *)makeHeaderButtonWithAction:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [b setTitleColor:YGMHexColor(kYGMPaperText, 1.0) forState:UIControlStateNormal];
    b.backgroundColor = YGMHexColor(0xEFE3CE, 0.96);
    b.layer.cornerRadius = 16.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 0.8;
    b.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshState];
    [self reloadApps];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat W = bounds.size.width;
    CGFloat H = bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat top = safe.top + 6.0;
    CGFloat headerH = 36.0;
    CGFloat btnW = 82.0;
    CGFloat btnH = 32.0;
    CGFloat gap = 8.0;
    CGFloat margin = 16.0;

    self.layoutButton.frame = CGRectMake(W - margin - btnW * 2.0 - gap, top + (headerH - btnH) / 2.0, btnW, btnH);
    self.widgetButton.frame = CGRectMake(W - margin - btnW, top + (headerH - btnH) / 2.0, btnW, btnH);
    self.titleLabel.frame = CGRectMake(margin, top, MAX(40.0, self.layoutButton.frame.origin.x - margin - 10.0), headerH);

    CGFloat gridTop = top + headerH + 6.0;
    self.grid.frame = CGRectMake(0, gridTop, W, MAX(1.0, H - gridTop));
    self.grid.contentInset = UIEdgeInsetsMake(8.0, 14.0, safe.bottom + 18.0, 14.0);

    NSUInteger cols = (NSUInteger)MAX(2, MIN(5, (int)YGMConfigColumns()));
    BOOL showName = YGMConfigShowName();
    CGFloat spacing = 12.0;
    CGFloat lineSpacing = 14.0;
    CGFloat gridW = W - 28.0;
    CGFloat tileW = floor((gridW - spacing * (cols - 1)) / cols);
    tileW = MIN(tileW, MAX(72.0, MIN(150.0, YGMConfigTileSize())));
    tileW = MAX(tileW, 60.0);
    CGFloat tileH = tileW + (showName ? 23.0 : 2.0);

    if (fabs(tileW - self.lastTileW) > 0.5 || !CGSizeEqualToSize(bounds.size, self.lastLayoutSize)) {
        self.lastTileW = tileW;
        self.lastLayoutSize = bounds.size;
        self.flowLayout.itemSize = CGSizeMake(tileW, tileH);
        self.flowLayout.minimumInteritemSpacing = spacing;
        self.flowLayout.minimumLineSpacing = lineSpacing;
        self.flowLayout.sectionInset = UIEdgeInsetsZero;
        [self.flowLayout invalidateLayout];
    }

    self.emptyLabel.frame = CGRectMake(24.0, gridTop + 80.0, W - 48.0, 40.0);
    self.emptyLabel.hidden = self.apps.count > 0 && !self.loading;
}

- (void)refreshState {
    BOOL native = [[YGMManager shared] isNativeMode];
    [self.layoutButton setTitle:(native ? @"主题宫格" : @"恢复原生") forState:UIControlStateNormal];
    BOOL hidden = [[YGMManager shared] isWidgetHidden];
    [self.widgetButton setTitle:(hidden ? @"显示挂件" : @"隐藏挂件") forState:UIControlStateNormal];
}

- (void)onLayoutTapped {
    [[YGMManager shared] toggleLayout];
    [self refreshState];
}

- (void)onWidgetTapped {
    [[YGMManager shared] toggleWidgetVisibility];
    [self refreshState];
}

#pragma mark - 数据加载

- (void)reloadApps {
    self.loading = YES;
    if (self.apps.count == 0) {
        self.emptyLabel.text = @"加载中…";
        self.emptyLabel.hidden = NO;
    }
    NSInteger gen = ++self.scanGeneration;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<YGMAppItem *> *apps = [YGMAppScanner scanApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.scanGeneration) {
                return;
            }
            self.loading = NO;
            self.apps = apps ?: @[];
            if (self.apps.count == 0) {
                self.emptyLabel.text = @"未找到已安装的 App";
            }
            self.emptyLabel.hidden = (self.apps.count > 0);
            [self.grid reloadData];
            [self.view setNeedsLayout];
            YGMLog(@"主题宫格刷新：%lu 个 App", (unsigned long)self.apps.count);
        });
    });
}

#pragma mark - UICollectionView

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.apps.count;
}

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    YGMTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"YGMTileCell" forIndexPath:indexPath];
    YGMAppItem *app = self.apps[indexPath.item];
    NSUInteger assetCount = MAX((NSUInteger)1, YGMAssetCount());
    [cell configureWithApp:app characterIndex:(NSUInteger)indexPath.item % assetCount showName:YGMConfigShowName()];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.item >= self.apps.count) {
        return;
    }
    YGMAppItem *app = self.apps[indexPath.item];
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