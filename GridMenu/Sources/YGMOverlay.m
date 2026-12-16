#import "YGMOverlay.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMAppScanner.h"

static NSString *const kYGMBallXKey = @"YSYGridMenu.ballCenterX";
static NSString *const kYGMBallYKey = @"YSYGridMenu.ballCenterY";

#pragma mark - 透传视图

/// 只让真正可见且可交互的子视图接收触摸，空白区域不拦截 LiveContainer 的点击
@interface YGMPassThroughView : UIView
@end

@implementation YGMPassThroughView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    for (UIView *sub in self.subviews.reverseObjectEnumerator) {
        if (sub.hidden || sub.alpha < 0.01) {
            continue;
        }
        UIView *hit = [sub hitTest:[sub convertPoint:point fromView:self] withEvent:event];
        if (hit) {
            return hit;
        }
    }
    return nil;
}

@end

#pragma mark - 格子

@interface YGMTileCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *artView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, assign) BOOL showName;
@end

@implementation YGMTileCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.contentView.backgroundColor = [UIColor clearColor];

        _artView = [[UIImageView alloc] init];
        _artView.contentMode = UIViewContentModeScaleAspectFit;
        _artView.userInteractionEnabled = NO;
        [self.contentView addSubview:_artView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        _iconView.clipsToBounds = YES;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        _iconView.layer.borderWidth = 0.8;
        _iconView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.55].CGColor;
        _iconView.userInteractionEnabled = NO;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
        _nameLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];
    }
    return self;
}

- (void)configureWithApp:(YGMAppItem *)app characterIndex:(NSUInteger)charIndex showName:(BOOL)showName {
    self.showName = showName;
    self.artView.image = YGMAssetImage(charIndex);
    self.iconView.image = app.icon;
    self.nameLabel.text = app.name;
    self.nameLabel.hidden = !showName;
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.artView.image = nil;
    self.iconView.image = nil;
    self.nameLabel.text = nil;
    self.alpha = 1.0;
    self.transform = CGAffineTransformIdentity;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    self.artView.frame = CGRectMake(0, 0, w, w);

    CGFloat slotW = w * kYGMSlotW;
    CGFloat slotH = w * kYGMSlotH;
    self.iconView.frame = CGRectMake(w * kYGMSlotX, w * kYGMSlotY, slotW, slotH);
    self.iconView.layer.cornerRadius = slotW * kYGMSlotCornerRatio;

    self.nameLabel.frame = CGRectMake(0, w + 4.0, w, 16.0);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity;
        self.alpha = highlighted ? 0.85 : 1.0;
    }];
}

@end

#pragma mark - 根控制器

@interface YGMRootViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) UIView *ballHost;
@property (nonatomic, strong) UIButton *ballButton;
@property (nonatomic, strong) UIControl *dimView;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UICollectionView *grid;
@property (nonatomic, strong) UICollectionViewFlowLayout *flowLayout;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<YGMAppItem *> *apps;
@property (nonatomic, assign) BOOL panelOpen;
@property (nonatomic, assign) BOOL ballPlaced;
@property (nonatomic, assign) BOOL ballDragged;
@property (nonatomic, assign) CGPoint ballPanStart;
@property (nonatomic, assign) CGSize lastLayoutSize;
@property (nonatomic, assign) CGFloat lastTileW;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, assign) NSUInteger scanGeneration;
@end

@implementation YGMRootViewController

- (void)loadView {
    YGMPassThroughView *v = [[YGMPassThroughView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    v.backgroundColor = [UIColor clearColor];
    self.view = v;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.apps = @[];

    // 遮罩
    self.dimView = [[UIControl alloc] init];
    self.dimView.backgroundColor = [UIColor colorWithWhite:0 alpha:YGMConfigDim()];
    self.dimView.hidden = YES;
    self.dimView.alpha = 0;
    [self.dimView addTarget:self action:@selector(onDimTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.dimView];

    // 面板
    self.panel = [[UIView alloc] init];
    self.panel.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.panel.layer.cornerRadius = 26.0;
    self.panel.layer.cornerCurve = kCACornerCurveContinuous;
    self.panel.layer.borderWidth = 1.5;
    self.panel.layer.borderColor = YGMHexColor(kYGMPaperBorder, 0.55).CGColor;
    self.panel.layer.shadowColor = [UIColor colorWithRed:0.26 green:0.18 blue:0.10 alpha:1.0].CGColor;
    self.panel.layer.shadowOpacity = 0.30;
    self.panel.layer.shadowRadius = 22.0;
    self.panel.layer.shadowOffset = CGSizeMake(0, 10);
    self.panel.hidden = YES;
    self.panel.alpha = 0;
    [self.view addSubview:self.panel];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = YGMConfigTitle();
    self.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = YGMHexColor(kYGMPaperText, 1.0);
    [self.panel addSubview:self.titleLabel];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.closeButton setTitle:@"✕" forState:UIControlStateNormal];
    self.closeButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.closeButton setTitleColor:YGMHexColor(kYGMPaperSub, 1.0) forState:UIControlStateNormal];
    self.closeButton.backgroundColor = YGMHexColor(0xEFE3CE, 0.9);
    self.closeButton.layer.cornerRadius = 15.0;
    [self.closeButton addTarget:self action:@selector(closePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.closeButton];

    self.flowLayout = [[UICollectionViewFlowLayout alloc] init];
    self.grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:self.flowLayout];
    self.grid.backgroundColor = [UIColor clearColor];
    self.grid.dataSource = self;
    self.grid.delegate = self;
    self.grid.scrollEnabled = YES;
    self.grid.showsVerticalScrollIndicator = NO;
    self.grid.alwaysBounceVertical = NO;
    self.grid.clipsToBounds = YES;
    [self.grid registerClass:[YGMTileCell class] forCellWithReuseIdentifier:@"YGMTileCell"];
    [self.panel addSubview:self.grid];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.text = @"未找到已安装的 App";
    self.emptyLabel.font = [UIFont systemFontOfSize:14];
    self.emptyLabel.textColor = YGMHexColor(kYGMPaperSub, 1.0);
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.hidden = YES;
    [self.panel addSubview:self.emptyLabel];

    // 悬浮球
    self.ballHost = [[UIView alloc] init];
    self.ballHost.backgroundColor = [UIColor clearColor];
    self.ballHost.layer.shadowColor = [UIColor blackColor].CGColor;
    self.ballHost.layer.shadowOpacity = 0.28;
    self.ballHost.layer.shadowRadius = 9.0;
    self.ballHost.layer.shadowOffset = CGSizeMake(0, 4);
    [self.view addSubview:self.ballHost];

    self.ballButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.ballButton.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.ballButton.adjustsImageWhenHighlighted = NO;
    self.ballButton.clipsToBounds = YES;
    self.ballButton.layer.borderWidth = 1.6;
    self.ballButton.layer.borderColor = YGMHexColor(kYGMGold, 0.95).CGColor;
    [self.ballButton setImage:YGMAssetImage(0) forState:UIControlStateNormal];
    self.ballButton.imageView.contentMode = UIViewContentModeScaleAspectFill;
    self.ballButton.imageView.transform = CGAffineTransformMakeScale(1.22, 1.22);
    [self.ballButton addTarget:self action:@selector(ballTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.ballHost addSubview:self.ballButton];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(ballPanned:)];
    pan.maximumNumberOfTouches = 1;
    [self.ballHost addGestureRecognizer:pan];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat W = bounds.size.width;
    CGFloat H = bounds.size.height;
    UIEdgeInsets safe = self.view.safeAreaInsets;

    self.dimView.frame = bounds;

    // 悬浮球
    CGFloat ballSize = YGMConfigBallSize();
    if (!self.ballPlaced && W > 0 && H > 0) {
        self.ballPlaced = YES;
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        CGFloat nx = [ud objectForKey:kYGMBallXKey] ? [ud doubleForKey:kYGMBallXKey] : 0.90;
        CGFloat ny = [ud objectForKey:kYGMBallYKey] ? [ud doubleForKey:kYGMBallYKey] : 0.60;
        self.ballHost.center = CGPointMake(W * nx, H * ny);
    }
    self.ballHost.bounds = CGRectMake(0, 0, ballSize, ballSize);
    self.ballButton.frame = self.ballHost.bounds;
    self.ballButton.layer.cornerRadius = ballSize / 2.0;
    self.ballHost.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.ballHost.bounds cornerRadius:ballSize / 2.0].CGPath;
    [self clampBallCenter];

    // 面板
    NSUInteger cols = (NSUInteger)YGMConfigColumns();
    BOOL showName = YGMConfigShowName();
    CGFloat cardW = MIN(W - 36.0, 372.0);
    CGFloat gridW = cardW - 24.0;
    CGFloat spacing = 10.0;
    CGFloat lineSpacing = 12.0;
    CGFloat tileW = floor((gridW - 8.0 - spacing * (cols - 1)) / cols);
    CGFloat tileH = tileW + (showName ? 22.0 : 4.0);
    NSUInteger count = MAX((NSUInteger)1, self.apps.count);
    NSUInteger rows = (count + cols - 1) / cols;
    CGFloat headerH = 54.0;
    CGFloat gridH = rows * tileH + (rows - 1) * lineSpacing + 8.0;
    CGFloat totalH = headerH + gridH + 14.0;
    CGFloat maxH = MAX(H - safe.top - safe.bottom - 110.0, headerH + tileH + 40.0);
    CGFloat panelH = MIN(totalH, maxH);

    self.panel.bounds = CGRectMake(0, 0, cardW, panelH);
    self.panel.center = CGPointMake(W / 2.0, H / 2.0);
    self.panel.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.panel.bounds cornerRadius:26.0].CGPath;

    self.titleLabel.frame = CGRectMake(20.0, 0, cardW - 80.0, headerH);
    self.closeButton.frame = CGRectMake(cardW - 46.0, (headerH - 30.0) / 2.0, 30.0, 30.0);
    self.closeButton.layer.cornerRadius = 15.0;

    CGRect gridFrame = CGRectMake(12.0, headerH, gridW, MAX(1.0, panelH - headerH - 12.0));
    self.grid.frame = gridFrame;
    self.emptyLabel.frame = gridFrame;

    if (fabs(tileW - self.lastTileW) > 0.5 || !CGSizeEqualToSize(bounds.size, self.lastLayoutSize)) {
        self.lastTileW = tileW;
        self.lastLayoutSize = bounds.size;
        self.flowLayout.itemSize = CGSizeMake(tileW, tileH);
        self.flowLayout.minimumInteritemSpacing = spacing;
        self.flowLayout.minimumLineSpacing = lineSpacing;
        self.flowLayout.sectionInset = UIEdgeInsetsMake(2.0, 4.0, 4.0, 4.0);
        [self.flowLayout invalidateLayout];
    }

    self.emptyLabel.hidden = self.loading ? NO : (self.apps.count > 0);
    if (self.loading) {
        self.emptyLabel.text = @"加载中…";
    } else if (self.apps.count == 0) {
        self.emptyLabel.text = @"未找到已安装的 App";
    }
}

- (void)clampBallCenter {
    CGRect bounds = self.view.bounds;
    if (bounds.size.width <= 0 || bounds.size.height <= 0) return;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat r = self.ballHost.bounds.size.width / 2.0;
    CGFloat minX = safe.left + r + 4.0;
    CGFloat maxX = bounds.size.width - safe.right - r - 4.0;
    CGFloat minY = safe.top + r + 4.0;
    CGFloat maxY = bounds.size.height - safe.bottom - r - 8.0;
    CGPoint c = self.ballHost.center;
    c.x = MIN(MAX(c.x, minX), MAX(minX, maxX));
    c.y = MIN(MAX(c.y, minY), MAX(minY, maxY));
    self.ballHost.center = c;
}

#pragma mark - 悬浮球交互

- (void)ballTapped {
    if (self.ballDragged) {
        self.ballDragged = NO;
        return;
    }
    if (self.panelOpen) {
        [self closePanel];
    } else {
        [self openPanel];
    }
}

- (void)ballPanned:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self.view];
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            self.ballPanStart = self.ballHost.center;
            self.ballDragged = NO;
            break;
        case UIGestureRecognizerStateChanged: {
            if (fabs(translation.x) > 4.0 || fabs(translation.y) > 4.0) {
                self.ballDragged = YES;
            }
            CGPoint c = CGPointMake(self.ballPanStart.x + translation.x, self.ballPanStart.y + translation.y);
            self.ballHost.center = c;
            [self clampBallCenter];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (!self.ballDragged) {
                break;
            }
            CGRect bounds = self.view.bounds;
            UIEdgeInsets safe = self.view.safeAreaInsets;
            CGFloat r = self.ballHost.bounds.size.width / 2.0;
            CGFloat targetX = self.ballHost.center.x < bounds.size.width / 2.0
                ? safe.left + r + 8.0
                : bounds.size.width - safe.right - r - 8.0;
            CGPoint target = CGPointMake(targetX, self.ballHost.center.y);
            [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.4 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
                self.ballHost.center = target;
                [self clampBallCenter];
            } completion:nil];
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            [ud setDouble:(self.ballHost.center.x / MAX(1.0, bounds.size.width)) forKey:kYGMBallXKey];
            [ud setDouble:(self.ballHost.center.y / MAX(1.0, bounds.size.height)) forKey:kYGMBallYKey];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                self.ballDragged = NO;
            });
            break;
        }
        default:
            break;
    }
}

#pragma mark - 面板开关

- (void)openPanel {
    if (self.panelOpen) return;
    self.panelOpen = YES;

    self.loading = YES;
    self.apps = @[];
    [self.grid reloadData];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];

    self.dimView.hidden = NO;
    self.panel.hidden = NO;
    self.dimView.alpha = 0;
    self.panel.alpha = 0;
    self.panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
        self.panel.alpha = 1.0;
        self.panel.transform = CGAffineTransformIdentity;
    } completion:nil];

    [self reloadApps];
}

- (void)closePanel {
    if (!self.panelOpen) return;
    self.panelOpen = NO;
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.panel.alpha = 0.0;
        self.panel.transform = CGAffineTransformMakeScale(0.95, 0.95);
    } completion:^(BOOL finished) {
        if (!self.panelOpen) {
            self.dimView.hidden = YES;
            self.panel.hidden = YES;
            self.panel.transform = CGAffineTransformIdentity;
        }
    }];
}

- (void)onDimTapped {
    [self closePanel];
}

- (void)reloadApps {
    NSUInteger gen = ++self.scanGeneration;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<YGMAppItem *> *apps = [YGMAppScanner scanApps];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gen != self.scanGeneration) {
                return;
            }
            self.loading = NO;
            self.apps = apps;
            [self.grid reloadData];
            [self.view setNeedsLayout];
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
    if (indexPath.item >= self.apps.count) return;
    YGMAppItem *app = self.apps[indexPath.item];
    [self closePanel];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.22 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [YGMAppScanner launchApp:app completion:^(BOOL success, NSString *message) {
            if (!success) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"启动失败"
                                                                               message:message ?: @"未知错误"
                                                                        preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
            }
        }];
    });
}

@end

#pragma mark - 悬浮层管理

@interface YGMOverlayController ()
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) YGMRootViewController *root;
@property (nonatomic, assign) NSInteger retryCount;
@end

@implementation YGMOverlayController

+ (instancetype)shared {
    static YGMOverlayController *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[YGMOverlayController alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(sceneDidChange:) name:UISceneDidActivateNotification object:nil];
        [nc addObserver:self selector:@selector(sceneDidChange:) name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)sceneDidChange:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self installOnMain];
    });
}

- (UIWindowScene *)activeScene {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            return ws;
        }
        if (!fallback) {
            fallback = ws;
        }
    }
    return fallback;
}

- (void)install {
    if (NSThread.isMainThread) {
        [self installOnMain];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self installOnMain];
        });
    }
}

- (void)installOnMain {
    UIWindowScene *scene = [self activeScene];
    if (!scene) {
        if (self.retryCount++ < 60) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self installOnMain];
            });
        } else {
            YGMLog(@"等待 UIWindowScene 超时，悬浮层未挂载");
        }
        return;
    }

    if (self.window && self.window.windowScene == scene) {
        self.window.hidden = NO;
        return;
    }

    if (!self.root) {
        self.root = [[YGMRootViewController alloc] init];
    }

    if (self.window) {
        self.window.hidden = YES;
    }

    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    w.frame = scene.coordinateSpace.bounds;
    w.windowLevel = UIWindowLevelAlert + 10.0;
    w.backgroundColor = [UIColor clearColor];
    w.opaque = NO;
    w.rootViewController = self.root;
    w.hidden = NO;
    self.window = w;

    YGMLog(@"悬浮层已挂载（场景 %@，%.0fx%.0f）", scene.title ?: @"?", w.bounds.size.width, w.bounds.size.height);
}

@end