#import "YGMGridViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMTileCell.h"
#import "YGMAppScanner.h"
#import "YGMManager.h"
#import "YGMBackgroundView.h"
#import "YGMSettingsSheetViewController.h"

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

@interface YGMGridViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UIContextMenuInteractionDelegate, YGMSettingsSheetDelegate>
@property (nonatomic, strong) UIView *topMaskView;
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) YGMBackgroundView *backgroundView;
@property (nonatomic, copy) NSString *loadedBackgroundSignature;
@property (nonatomic, assign) BOOL playbackActive;
@property (nonatomic, assign) BOOL hasNativeSearch;
@property (nonatomic, strong) UISearchTextField *fallbackSearchField;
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

static NSString *YGMBackgroundKindForExtension(NSString *ext) {
    NSString *e = ext.lowercaseString ?: @"";
    if ([e isEqualToString:@"gif"]) {
        return @"gif";
    }
    if ([e isEqualToString:@"jpg"] || [e isEqualToString:@"jpeg"] || [e isEqualToString:@"png"] ||
        [e isEqualToString:@"heic"] || [e isEqualToString:@"heif"] || [e isEqualToString:@"webp"] ||
        [e isEqualToString:@"bmp"] || [e isEqualToString:@"tif"] || [e isEqualToString:@"tiff"]) {
        return @"image";
    }
    if ([e isEqualToString:@"mp4"] || [e isEqualToString:@"mov"] || [e isEqualToString:@"m4v"]) {
        return @"video";
    }
    return nil;
}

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
    self.hasNativeSearch = YES;
    self.playbackActive = YES;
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

    // 自定义背景层：位于宣纸底之上、标题/宫格之下
    self.backgroundView = [[YGMBackgroundView alloc] initWithFrame:CGRectZero];
    self.backgroundView.hidden = YES;
    self.backgroundView.scrimAlpha = YGMConfigBackgroundScrim();
    [self.view addSubview:self.backgroundView];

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

    // 兜底搜索条：仅当没有检测到可用的 LC 原生搜索框时显示
    self.fallbackSearchField = [[UISearchTextField alloc] initWithFrame:CGRectZero];
    self.fallbackSearchField.hidden = YES;
    self.fallbackSearchField.placeholder = @"搜索应用";
    self.fallbackSearchField.font = [UIFont systemFontOfSize:15.0];
    self.fallbackSearchField.textColor = YGMHexColor(kYGMPaperText, 1.0);
    self.fallbackSearchField.backgroundColor = YGMHexColor(0xEFE3CE, 0.96);
    self.fallbackSearchField.layer.cornerRadius = 19.0;
    self.fallbackSearchField.layer.cornerCurve = kCACornerCurveContinuous;
    self.fallbackSearchField.layer.borderWidth = 0.8;
    self.fallbackSearchField.layer.borderColor = YGMHexColor(kYGMGold, 0.85).CGColor;
    self.fallbackSearchField.layer.masksToBounds = YES;
    self.fallbackSearchField.returnKeyType = UIReturnKeySearch;
    self.fallbackSearchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.fallbackSearchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.fallbackSearchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.fallbackSearchField.leftViewMode = UITextFieldViewModeAlways;
    UIImageView *magnifier = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    magnifier.tintColor = YGMHexColor(kYGMPaperSub, 1.0);
    magnifier.contentMode = UIViewContentModeScaleAspectFit;
    magnifier.frame = CGRectMake(12.0, 7.0, 18.0, 18.0);
    UIView *leftWrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 38.0, 32.0)];
    [leftWrap addSubview:magnifier];
    self.fallbackSearchField.leftView = leftWrap;
    [self.fallbackSearchField addTarget:self action:@selector(onFallbackSearchChanged:) forControlEvents:UIControlEventEditingChanged];
    [self.view addSubview:self.fallbackSearchField];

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
    [self refreshBackground];
}

- (void)dealloc {
    [self.backgroundView teardown];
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
    self.backgroundView.frame = self.backdropView.frame;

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
    if (!self.hasNativeSearch) {
        CGFloat searchW = MIN(W - margin * 2.0, pad ? 520.0 : (W - margin * 2.0));
        searchW = MAX(120.0, searchW);
        CGFloat searchY = titleTop + headerH + (pad ? 6.0 : 4.0);
        self.fallbackSearchField.hidden = NO;
        self.fallbackSearchField.frame = CGRectMake(floor((W - searchW) / 2.0), searchY, searchW, 38.0);
        gridTop = CGRectGetMaxY(self.fallbackSearchField.frame) + (pad ? 10.0 : 8.0);
    } else {
        self.fallbackSearchField.hidden = YES;
        self.fallbackSearchField.frame = CGRectZero;
    }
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
    YGMSettingsSheetViewController *sheet = [[YGMSettingsSheetViewController alloc] init];
    sheet.delegate = self;
    sheet.modalPresentationStyle = UIModalPresentationOverFullScreen;
    sheet.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:sheet animated:NO completion:nil];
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

#pragma mark - 设置面板回调

- (void)settingsSheetDidSelectColumns:(YGMSettingsSheetViewController *)sheet mode:(NSInteger)mode {
    [self applyColumnChange];
}

- (void)settingsSheet:(YGMSettingsSheetViewController *)sheet didChangeBackgroundScrim:(CGFloat)scrim {
    YGMConfigSetBackgroundScrim(scrim);
    self.backgroundView.scrimAlpha = scrim;
}

- (void)settingsSheetDidRequestClearBackground:(YGMSettingsSheetViewController *)sheet {
    YGMConfigClearBackground();
    YGMLog(@"已恢复宣纸背景");
    [self refreshBackground];
    [sheet refreshFromState];
}

- (void)settingsSheetDidPickBackgroundURL:(YGMSettingsSheetViewController *)sheet url:(NSURL *)url {
    if (!url) {
        return;
    }
    YGMLog(@"选择自定义背景：%@", url.lastPathComponent);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL scoped = [url startAccessingSecurityScopedResource];
        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *ext = url.pathExtension.lowercaseString ?: @"";
        NSString *kind = YGMBackgroundKindForExtension(ext);
        NSString *errMsg = nil;
        BOOL ok = NO;
        if (!kind) {
            errMsg = @"不支持的背景格式（支持图片 / GIF / MP4 / MOV）";
        } else {
            NSNumber *size = nil;
            [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
            if (size && size.longLongValue > 400LL * 1024LL * 1024LL) {
                errMsg = @"背景文件超过 400MB，请换小一点的素材";
            }
        }
        if (!errMsg) {
            NSString *dir = YGMConfigBackgroundDir();
            NSError *err = nil;
            [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
            for (NSString *f in [fm contentsOfDirectoryAtPath:dir error:nil]) {
                if ([f hasPrefix:@"background."]) {
                    [fm removeItemAtPath:[dir stringByAppendingPathComponent:f] error:NULL];
                }
            }
            NSString *dst = [dir stringByAppendingPathComponent:[NSString stringWithFormat:@"background.%@", ext]];
            ok = [fm copyItemAtPath:url.path toPath:dst error:&err];
            if (!ok) {
                [fm removeItemAtPath:dst error:NULL];
                ok = [fm copyItemAtPath:url.path toPath:dst error:&err];
            }
            if (ok) {
                YGMConfigSetBackgroundWithPath(dst kind:kind);
            } else {
                errMsg = err.localizedDescription ?: @"复制背景文件失败";
            }
        }
        if (scoped) {
            [url stopAccessingSecurityScopedResource];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            YGMGridViewController *strongSelf = weakSelf;
            if (!strongSelf) {
                return;
            }
            if (ok) {
                [strongSelf refreshBackground];
                YGMLog(@"自定义背景已应用：kind=%@", kind);
            } else {
                YGMLog(@"自定义背景导入失败：%@", errMsg ?: @"未知错误");
                [strongSelf showAlertWithTitle:@"背景导入失败" message:errMsg ?: @"未知错误"];
            }
            if ([strongSelf.presentedViewController isKindOfClass:[YGMSettingsSheetViewController class]]) {
                [(YGMSettingsSheetViewController *)strongSelf.presentedViewController refreshFromState];
            }
        });
    });
}

#pragma mark - 自定义背景与搜索兜底

- (void)refreshBackground {
    if (!self.isViewLoaded) {
        return;
    }
    NSString *path = YGMConfigBackgroundPath();
    NSString *kind = path ? YGMConfigBackgroundKind() : nil;
    NSTimeInterval modTime = 0.0;
    if (path) {
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        modTime = [attrs[NSFileModificationDate] timeIntervalSince1970];
    }
    NSString *sig = path ? [NSString stringWithFormat:@"%@|%@|%.0f", path, kind ?: @"", modTime] : @"";
    if (self.loadedBackgroundSignature == nil || ![self.loadedBackgroundSignature isEqualToString:sig]) {
        self.loadedBackgroundSignature = sig;
        if (path && kind) {
            self.backgroundView.scrimAlpha = YGMConfigBackgroundScrim();
            BOOL ok = [self.backgroundView loadBackgroundAtPath:path kind:kind];
            if (ok) {
                self.backgroundView.hidden = NO;
                self.backdropView.backgroundColor = [UIColor clearColor];
                [self.backgroundView setPlaybackActive:self.playbackActive];
            } else {
                [self.backgroundView teardown];
                self.backgroundView.hidden = YES;
                self.backdropView.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
            }
        } else {
            [self.backgroundView teardown];
            self.backgroundView.hidden = YES;
            self.backdropView.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
        }
        [self.view setNeedsLayout];
    } else {
        self.backgroundView.scrimAlpha = YGMConfigBackgroundScrim();
    }
}

- (void)setBackgroundPlaybackActive:(BOOL)active {
    self.playbackActive = active;
    [self.backgroundView setPlaybackActive:active];
}

- (void)setHasNativeSearch:(BOOL)available {
    if (self.hasNativeSearch == available) {
        return;
    }
    self.hasNativeSearch = available;
    if (available) {
        self.fallbackSearchField.hidden = YES;
        YGMLog(@"已对接可见的 LC 原生搜索框，隐藏宫格自带搜索条");
    } else {
        self.fallbackSearchField.hidden = NO;
        if (self.fallbackSearchField.text.length == 0 && self.query.length > 0) {
            self.fallbackSearchField.text = self.query;
        }
        YGMLog(@"未检测到可见的原生搜索框，启用宫格自带搜索条");
    }
    [self.view setNeedsLayout];
}

- (void)onFallbackSearchChanged:(UISearchTextField *)field {
    [self setSearchQuery:field.text ?: @""];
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

#pragma mark - 长按上下文菜单（复刻 LC 原生菜单）

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    UIView *v = interaction.view;
    YGMTileCell *cell = nil;
    NSInteger guard = 0;
    while (v && guard++ < 6) {
        if ([v isKindOfClass:[YGMTileCell class]]) {
            cell = (YGMTileCell *)v;
            break;
        }
        v = v.superview;
    }
    YGMAppItem *app = cell.appItem;
    if (!app) {
        return nil;
    }
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> * _Nonnull suggestedActions) {
        return [weakSelf buildMenuForApp:app];
    }];
}

- (BOOL)shouldLaunchInMultitaskForApp:(YGMAppItem *)app {
    if (@available(iOS 16.0, *)) {
        if (app.multitaskSpecified == 2) {
            return YES;
        }
        if (app.multitaskSpecified == 0 && [[NSUserDefaults standardUserDefaults] boolForKey:@"LCLaunchInMultitaskMode"]) {
            return YES;
        }
    }
    return NO;
}

- (UIMenu *)buildMenuForApp:(YGMAppItem *)app {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement *> *top = [NSMutableArray array];

    // 1) 多容器选择（Containers）
    NSArray<NSDictionary *> *containers = app.containers ?: @[];
    NSString *selected = app.selectedContainer.length ? app.selectedContainer : app.dataUUID;
    if (containers.count > 1) {
        NSMutableArray<UIMenuElement *> *containerActions = [NSMutableArray array];
        for (NSDictionary *c in containers) {
            NSString *folderName = c[@"folderName"];
            if (![folderName isKindOfClass:[NSString class]] || folderName.length == 0) {
                continue;
            }
            NSString *cname = [c[@"name"] isKindOfClass:[NSString class]] && [c[@"name"] length] ? c[@"name"] : folderName;
            UIAction *a = [UIAction actionWithTitle:cname image:nil identifier:nil handler:^(__kindof UIAction *action) {
                app.selectedContainer = folderName;
                YGMLog(@"切换容器：%@ -> %@", app.name, folderName);
            }];
            if ([folderName isEqualToString:selected]) {
                a.state = UIMenuElementStateOn;
            }
            [containerActions addObject:a];
        }
        if (containerActions.count > 0) {
            [top addObject:[UIMenu menuWithTitle:@"Containers"
                                           image:nil
                                      identifier:nil
                                         options:UIMenuOptionsDisplayInline
                                        children:containerActions]];
        }
    }

    // 2) 主菜单区（标题 = relativeBundlePath）
    NSMutableArray<UIMenuElement *> *section = [NSMutableArray array];

    // 打开数据文件夹
    if (!app.isShared && selected.length > 0) {
        [section addObject:[UIAction actionWithTitle:@"打开数据文件夹"
                                               image:[UIImage systemImageNamed:@"folder"]
                                          identifier:nil
                                             handler:^(__kindof UIAction *action) {
            [weakSelf openDataFolderForApp:app folder:selected];
        }]];
    }

    // 启动 / 多任务（与 LC 原版相反模式切换）
    BOOL shouldLaunchMultitask = [self shouldLaunchInMultitaskForApp:app];
    NSString *launchTitle = shouldLaunchMultitask ? @"启动" : @"多任务";
    UIImage *launchIcon = [UIImage systemImageNamed:(shouldLaunchMultitask ? @"play.fill" : @"macwindow.badge.plus")];
    [section addObject:[UIAction actionWithTitle:launchTitle
                                           image:launchIcon
                                      identifier:nil
                                         handler:^(__kindof UIAction *action) {
        YGMLog(@"长按菜单：%@ (%@)", launchTitle, app.name);
        [weakSelf launchApp:app multitaskOverride:@(!shouldLaunchMultitask)];
    }]];

    // 添加到主屏幕子菜单
    UIAction *copyAction = [UIAction actionWithTitle:@"复制启动链接"
                                               image:[UIImage systemImageNamed:@"link"]
                                          identifier:nil
                                             handler:^(__kindof UIAction *action) {
        NSURL *url = [YGMAppScanner launchURLForApp:app];
        if (url) {
            [UIPasteboard generalPasteboard].string = url.absoluteString;
            YGMLog(@"已复制启动链接：%@", url.absoluteString);
            [weakSelf showToastMessage:@"已复制启动链接"];
        }
    }];
    UIAction *saveIconAction = [UIAction actionWithTitle:@"保存应用图标"
                                                   image:[UIImage systemImageNamed:@"square.and.arrow.down"]
                                              identifier:nil
                                                 handler:^(__kindof UIAction *action) {
        [weakSelf saveIconForApp:app];
    }];
    UIAction *appClipAction = [UIAction actionWithTitle:@"创建 App Clip"
                                                  image:[UIImage systemImageNamed:@"appclip"]
                                             identifier:nil
                                                handler:^(__kindof UIAction *action) {
        [weakSelf showAlertWithTitle:@"创建 App Clip"
                             message:@"当前版本先验证长按菜单弹出；App Clip 描述文件安装流程将在后续版本接入。"];
    }];
    UIMenu *addToHome = [UIMenu menuWithTitle:@"添加到主屏幕"
                                        image:[UIImage systemImageNamed:@"plus.app"]
                                   identifier:nil
                                      options:0
                                     children:@[copyAction, saveIconAction, appClipAction]];
    [section addObject:addToHome];

    // 设置（LC 原生设置页为 SwiftUI 内部页面，先提供切回原版 layout 的入口）
    [section addObject:[UIAction actionWithTitle:@"设置"
                                           image:[UIImage systemImageNamed:@"gear"]
                                      identifier:nil
                                         handler:^(__kindof UIAction *action) {
        YGMLog(@"长按菜单：设置 %@", app.name);
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"应用设置"
                                                                       message:@"LC 原生应用设置页是内部页面，先切回原版布局后长按该应用即可进入设置。"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"切回原版布局" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [[YGMManager shared] setNativeMode:YES];
        }]];
        [weakSelf presentViewController:alert animated:YES completion:nil];
    }]];

    // 卸载
    if (!app.isShared) {
        UIAction *uninstall = [UIAction actionWithTitle:@"卸载"
                                                  image:[UIImage systemImageNamed:@"trash"]
                                             identifier:nil
                                                handler:^(__kindof UIAction *action) {
            [weakSelf confirmUninstallForApp:app];
        }];
        uninstall.attributes = UIMenuElementAttributesDestructive;
        [section addObject:uninstall];
    }

    [top addObject:[UIMenu menuWithTitle:app.relativePath ?: @""
                                   image:nil
                              identifier:nil
                                 options:UIMenuOptionsDisplayInline
                                children:section]];
    return [UIMenu menuWithTitle:@"" children:top];
}

- (void)openDataFolderForApp:(YGMAppItem *)app folder:(NSString *)folder {
    NSString *docs = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
    NSString *dataPath = [[docs stringByAppendingPathComponent:@"Data"] stringByAppendingPathComponent:@"Application"];
    NSString *folderPath = [dataPath stringByAppendingPathComponent:folder];
    NSString *urlString = [NSString stringWithFormat:@"shareddocuments://%@", folderPath];
    NSURL *url = [NSURL URLWithString:urlString];
    YGMLog(@"打开数据文件夹：%@ -> %@", app.name, urlString);
    if (!url) {
        [self showAlertWithTitle:@"打开失败" message:@"数据文件夹路径无效"];
        return;
    }
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
        if (!success) {
            YGMLog(@"打开数据文件夹失败：%@", urlString);
        }
    }];
}

- (void)launchApp:(YGMAppItem *)app multitaskOverride:(NSNumber *)multitask {
    __weak typeof(self) weakSelf = self;
    [YGMAppScanner launchApp:app multitaskOverride:multitask completion:^(BOOL success, NSString *message) {
        if (!success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showAlertWithTitle:@"启动失败" message:message ?: @"未知错误"];
            });
        }
    }];
}

- (void)saveIconForApp:(YGMAppItem *)app {
    UIImage *image = [YGMAppScanner wrappedIconForApp:app style:0];
    if (!image) {
        [self showAlertWithTitle:@"保存失败" message:@"无法生成该应用图标"];
        return;
    }
    NSData *data = UIImagePNGRepresentation(image);
    if (!data) {
        [self showAlertWithTitle:@"保存失败" message:@"图标编码失败"];
        return;
    }
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID UUID].UUIDString];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
    NSString *safeName = [app.name stringByReplacingOccurrencesOfString:@"/" withString:@"_"] ?: @"App";
    NSString *path = [dir stringByAppendingPathComponent:[safeName stringByAppendingString:@" Icon.png"]];
    NSError *err = nil;
    if (![data writeToFile:path options:NSDataWritingAtomic error:&err]) {
        [self showAlertWithTitle:@"保存失败" message:err.localizedDescription ?: @"写入临时文件失败"];
        return;
    }
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForExportingURLs:@[[NSURL fileURLWithPath:path]] asCopy:YES];
    [self presentViewController:picker animated:YES completion:nil];
    YGMLog(@"保存应用图标：%@ -> %@", app.name, path);
}

- (void)confirmUninstallForApp:(YGMAppItem *)app {
    __weak typeof(self) weakSelf = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"确认卸载"
                                                                   message:[NSString stringWithFormat:@"确定要卸载「%@」吗？", app.name]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"卸载" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf confirmDeleteDataForApp:app];
        });
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)confirmDeleteDataForApp:(YGMAppItem *)app {
    NSArray<NSDictionary *> *containers = app.containers ?: @[];
    if (containers.count == 0) {
        [self performUninstallForApp:app removeData:NO];
        return;
    }
    __weak typeof(self) weakSelf = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"删除应用数据？"
                                                                   message:[NSString stringWithFormat:@"是否同时删除「%@」的数据文件夹？", app.name]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"保留数据" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf performUninstallForApp:app removeData:NO];
        });
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"删除数据" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf performUninstallForApp:app removeData:YES];
        });
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)performUninstallForApp:(YGMAppItem *)app removeData:(BOOL)removeData {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    BOOL ok = [fm removeItemAtPath:app.bundlePath error:&err];
    if (!ok && err) {
        YGMLog(@"卸载失败 %@：%@", app.name, err.localizedDescription);
        [self showAlertWithTitle:@"卸载失败" message:err.localizedDescription ?: @"无法删除应用"];
        return;
    }
    if (removeData) {
        NSMutableSet<NSString *> *folders = [NSMutableSet set];
        if (app.dataUUID.length) [folders addObject:app.dataUUID];
        for (NSDictionary *c in app.containers) {
            NSString *fn = c[@"folderName"];
            if ([fn isKindOfClass:[NSString class]] && fn.length) [folders addObject:fn];
        }
        NSString *docs = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
        NSString *mainData = [[docs stringByAppendingPathComponent:@"Data"] stringByAppendingPathComponent:@"Application"];
        NSMutableArray<NSString *> *dataRoots = [NSMutableArray arrayWithObject:mainData];
        id shared = NSClassFromString(@"LCSharedUtils");
        if (shared && [shared respondsToSelector:@selector(appGroupPath)]) {
            NSURL *groupURL = ((NSURL *(*)(id, SEL))objc_msgSend)((id)shared, @selector(appGroupPath));
            if (groupURL.path.length) {
                NSString *groupData = [[[groupURL.path stringByAppendingPathComponent:@"LiveContainer"] stringByAppendingPathComponent:@"Data"] stringByAppendingPathComponent:@"Application"];
                if (![dataRoots containsObject:groupData]) [dataRoots addObject:groupData];
            }
        }
        for (NSString *root in dataRoots) {
            for (NSString *folder in folders) {
                NSString *path = [root stringByAppendingPathComponent:folder];
                if ([fm fileExistsAtPath:path]) {
                    [fm removeItemAtPath:path error:NULL];
                }
            }
        }
    }
    YGMLog(@"已卸载 %@（同时删除数据=%d）", app.name, removeData);
    [self reloadApps];
}

- (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    UIViewController *top = YGMNewTopViewController() ?: self;
    [top presentViewController:alert animated:YES completion:nil];
}

- (void)showToastMessage:(NSString *)message {
    YGMLog(@"提示：%@", message);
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
    [cell attachContextMenuDelegate:self];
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