#import "YGMGridViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMTileCell.h"
#import "YGMAppScanner.h"
#import "YGMManager.h"

@interface YGMGridViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UITextFieldDelegate>
@property (nonatomic, strong) UISearchTextField *searchField;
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
    self.filteredApps = @[];
    self.query = @"";

    // 搜索框（补回被铺满后遮住的 LC 原生搜索框）
    self.searchField = [[UISearchTextField alloc] init];
    self.searchField.font = [UIFont systemFontOfSize:15.0];
    self.searchField.textColor = YGMHexColor(kYGMPaperText, 1.0);
    NSDictionary *placeholderAttrs = @{
        NSForegroundColorAttributeName: YGMHexColor(kYGMPaperSub, 0.95),
        NSFontAttributeName: [UIFont systemFontOfSize:15.0],
    };
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"搜索应用" attributes:placeholderAttrs];
    self.searchField.backgroundColor = YGMHexColor(0xF3E9D8, 1.0);
    self.searchField.layer.cornerRadius = 14.0;
    self.searchField.layer.cornerCurve = kCACornerCurveContinuous;
    self.searchField.layer.borderWidth = 0.8;
    self.searchField.layer.borderColor = YGMHexColor(kYGMGold, 0.45).CGColor;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchField.tintColor = YGMHexColor(kYGMGold, 1.0);
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(onSearchChanged:) forControlEvents:UIControlEventEditingChanged];
    [self.view addSubview:self.searchField];

    // 顶部标题
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 主题宫格", YGMConfigTitle()];
    self.titleLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightHeavy];
    self.titleLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.view addSubview:self.titleLabel];

    // 右上角唯一设置按钮（合并：恢复原生 / 显示·隐藏挂件 / 每排 3·4 个）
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

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat W = bounds.size.width;
    CGFloat H = bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat margin = 16.0;
    CGFloat top = safe.top + 6.0;
    CGFloat searchH = 40.0;
    CGFloat titleTop = top + searchH + 8.0;
    CGFloat titleH = 36.0;

    self.searchField.frame = CGRectMake(margin, top, MAX(40.0, W - margin * 2.0), searchH);

    CGFloat settingsW = 68.0;
    CGFloat settingsH = 32.0;
    self.settingsButton.frame = CGRectMake(W - margin - settingsW, titleTop + (titleH - settingsH) / 2.0, settingsW, settingsH);
    self.titleLabel.frame = CGRectMake(margin, titleTop, MAX(40.0, self.settingsButton.frame.origin.x - margin - 10.0), titleH);

    CGFloat gridTop = titleTop + titleH + 6.0;
    self.grid.frame = CGRectMake(0, gridTop, W, MAX(1.0, H - gridTop));
    self.grid.contentInset = UIEdgeInsetsMake(8.0, 14.0, safe.bottom + 18.0, 14.0);

    NSUInteger cols = (NSUInteger)MAX(2, MIN(5, (int)YGMConfigColumns()));
    BOOL showName = YGMConfigShowName();
    CGFloat spacing = (cols >= 4) ? 10.0 : 12.0;
    CGFloat lineSpacing = 14.0;
    CGFloat gridW = W - 28.0;
    CGFloat tileW = floor((gridW - spacing * (cols - 1)) / cols);
    tileW = MIN(tileW, MAX(72.0, MIN(150.0, YGMConfigTileSize())));
    tileW = MAX(tileW, 54.0);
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

    self.emptyLabel.frame = CGRectMake(24.0, gridTop + 90.0, W - 48.0, 40.0);
    [self updateEmptyState];
}

- (void)refreshState {
    // 顶部按钮已合并为「设置」，这里保留刷新钩子，便于管理器状态变化后统一调用
    self.titleLabel.text = [NSString stringWithFormat:@"%@ · 主题宫格", YGMConfigTitle()];
}

#pragma mark - 设置面板

- (void)onSettingsTapped {
    [self.searchField resignFirstResponder];
    YGMManager *manager = [YGMManager shared];
    BOOL native = [manager isNativeMode];
    BOOL hidden = [manager isWidgetHidden];
    NSInteger cols = YGMConfigColumns();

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

    [sheet addAction:[UIAlertAction actionWithTitle:(cols == 3 ? @"✓ 每排 3 个应用" : @"每排 3 个应用")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        YGMConfigSetColumns(3);
        [weakSelf applyColumnChange];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:(cols == 4 ? @"✓ 每排 4 个应用" : @"每排 4 个应用")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        YGMConfigSetColumns(4);
        [weakSelf applyColumnChange];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];

    sheet.popoverPresentationController.sourceView = self.settingsButton;
    sheet.popoverPresentationController.sourceRect = self.settingsButton.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)applyColumnChange {
    self.lastTileW = 0.0;
    self.lastLayoutSize = CGSizeZero;
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [self.flowLayout invalidateLayout];
    [self.grid reloadData];
    YGMLog(@"每排应用数量切换为 %ld", (long)YGMConfigColumns());
}

#pragma mark - 搜索

- (void)onSearchChanged:(UISearchTextField *)sender {
    [self applyFilter];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (BOOL)textFieldShouldClear:(UITextField *)textField {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyFilter];
    });
    return YES;
}

- (void)applyFilter {
    NSString *q = [self.searchField.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.query = q ?: @"";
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
            YGMLog(@"主题宫格刷新：%lu 个 App（搜索词=「%@」，匹配 %lu 个）",
                   (unsigned long)self.apps.count,
                   self.query ?: @"",
                   (unsigned long)self.filteredApps.count);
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
    [self.searchField resignFirstResponder];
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