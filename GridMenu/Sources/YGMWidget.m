#import "YGMWidget.h"
#import <QuartzCore/QuartzCore.h>
#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMManager.h"

static NSString *const YGMWidgetXKey = @"YSYGridMenu.ballCenterX";
static NSString *const YGMWidgetYKey = @"YSYGridMenu.ballCenterY";
static const CGFloat kYGMWidgetShadowMargin = 8.0;

@class YGMWidget;

/// 根视图：收起状态下只让挂件本体的子视图响应触摸，其余透明区域放行，避免小窗口阻挡下面按钮
@interface YGMWidgetRootView : UIView
@end
@implementation YGMWidgetRootView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}
@end

@interface YGMWidgetRootViewController : UIViewController
@property (nonatomic, weak) YGMWidget *widget;
@property (nonatomic, assign) BOOL menuOpen;
@property (nonatomic, strong) UIView *widgetHost;
@property (nonatomic, strong) UIButton *widgetButton;
@property (nonatomic, strong) UIControl *dimView;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UILabel *menuTitle;
@property (nonatomic, strong) UIButton *modeButton;
@property (nonatomic, strong) UIButton *hideButton;
@property (nonatomic, strong) UIButton *refreshButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, assign) BOOL animatingMenu;
@property (nonatomic, assign) BOOL movedEnough;
@property (nonatomic, assign) CGPoint grabOffset;
@property (nonatomic, assign) CGPoint dragStartScreen;
@end

@implementation YGMWidgetRootViewController

- (void)loadView {
    YGMWidgetRootView *v = [[YGMWidgetRootView alloc] initWithFrame:CGRectMake(0, 0, 80, 80)];
    v.backgroundColor = [UIColor clearColor];
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = v;
}

- (UIButton *)makeCardButtonWithTitle:(NSString *)title action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    [b setTitleColor:YGMHexColor(kYGMPaperText, 1.0) forState:UIControlStateNormal];
    b.backgroundColor = YGMHexColor(0xEFE3CE, 0.98);
    b.layer.cornerRadius = 14.0;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 0.8;
    b.layer.borderColor = YGMHexColor(kYGMGold, 0.7).CGColor;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    // 挂件本体
    self.widgetHost = [[UIView alloc] init];
    self.widgetHost.backgroundColor = [UIColor clearColor];
    self.widgetHost.layer.shadowColor = [UIColor blackColor].CGColor;
    self.widgetHost.layer.shadowOpacity = 0.28;
    self.widgetHost.layer.shadowRadius = 8.0;
    self.widgetHost.layer.shadowOffset = CGSizeMake(0, 3);
    [self.view addSubview:self.widgetHost];

    self.widgetButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.widgetButton.userInteractionEnabled = NO;
    self.widgetButton.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.widgetButton.clipsToBounds = YES;
    self.widgetButton.layer.borderWidth = 1.8;
    self.widgetButton.layer.borderColor = YGMHexColor(kYGMGold, 0.95).CGColor;
    [self.widgetButton setImage:YGMAssetImage(0) forState:UIControlStateNormal];
    self.widgetButton.imageView.contentMode = UIViewContentModeScaleAspectFill;
    self.widgetButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentFill;
    self.widgetButton.contentVerticalAlignment = UIControlContentVerticalAlignmentFill;
    [self.widgetHost addSubview:self.widgetButton];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onTap:)];
    [self.widgetHost addGestureRecognizer:tap];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)];
    pan.maximumNumberOfTouches = 1;
    [self.widgetHost addGestureRecognizer:pan];

    // 展开后的遮罩
    self.dimView = [[UIControl alloc] init];
    self.dimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:YGMConfigDim()];
    self.dimView.hidden = YES;
    [self.dimView addTarget:self action:@selector(onDimTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.dimView];

    // 菜单卡片
    self.card = [[UIView alloc] init];
    self.card.backgroundColor = YGMHexColor(kYGMPaperBG, 1.0);
    self.card.layer.cornerRadius = 24.0;
    self.card.layer.cornerCurve = kCACornerCurveContinuous;
    self.card.layer.borderWidth = 1.5;
    self.card.layer.borderColor = YGMHexColor(kYGMPaperBorder, 0.55).CGColor;
    self.card.layer.shadowColor = [UIColor colorWithRed:0.26 green:0.18 blue:0.10 alpha:1.0].CGColor;
    self.card.layer.shadowOpacity = 0.30;
    self.card.layer.shadowRadius = 20.0;
    self.card.layer.shadowOffset = CGSizeMake(0, 8);
    self.card.hidden = YES;
    [self.view addSubview:self.card];

    self.menuTitle = [[UILabel alloc] init];
    self.menuTitle.text = @"有兽焉 · 小挂件";
    self.menuTitle.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightHeavy];
    self.menuTitle.textColor = YGMHexColor(kYGMPaperText, 1.0);
    [self.card addSubview:self.menuTitle];

    self.modeButton = [self makeCardButtonWithTitle:@"切换到原版布局" action:@selector(onModeTapped)];
    [self.card addSubview:self.modeButton];
    self.hideButton = [self makeCardButtonWithTitle:@"隐藏小挂件" action:@selector(onHideTapped)];
    [self.card addSubview:self.hideButton];
    self.refreshButton = [self makeCardButtonWithTitle:@"刷新应用列表" action:@selector(onRefreshTapped)];
    [self.card addSubview:self.refreshButton];
    self.closeButton = [self makeCardButtonWithTitle:@"关闭" action:@selector(onCloseTapped)];
    [self.card addSubview:self.closeButton];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    if (!self.menuOpen) {
        // 尺寸自保：不管窗口/根视图被系统撑到多大，收起时都只画一个 ballSize + 阴影边的圆球，并居中
        CGFloat desired = self.widget.ballSize + kYGMWidgetShadowMargin * 2.0;
        CGFloat maxSide = MIN(bounds.size.width, bounds.size.height);
        if (maxSide > 0.0) {
            desired = MIN(desired, maxSide);
        }
        CGFloat ox = floor((bounds.size.width - desired) / 2.0);
        CGFloat oy = floor((bounds.size.height - desired) / 2.0);
        // widgetHost 含阴影边，实际圆球在其中再内缩一个阴影边
        self.widgetHost.frame = CGRectMake(ox, oy, desired, desired);
        CGFloat inner = MAX(1.0, desired - kYGMWidgetShadowMargin * 2.0);
        self.widgetButton.frame = CGRectMake(kYGMWidgetShadowMargin, kYGMWidgetShadowMargin, inner, inner);
        self.widgetButton.layer.cornerRadius = inner / 2.0;
        self.widgetHost.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(self.widgetHost.bounds, kYGMWidgetShadowMargin, kYGMWidgetShadowMargin)].CGPath;
    } else {
        self.dimView.frame = bounds;
        [self layoutMenuInBounds:bounds];
    }
}

- (void)layoutMenuInBounds:(CGRect)bounds {
    CGFloat W = bounds.size.width;
    CGFloat cardW = MIN(280.0, W - 48.0);
    CGFloat pad = 18.0;
    CGFloat btnH = 46.0;
    CGFloat gap = 10.0;
    CGFloat titleH = 28.0;

    NSMutableArray<UIButton *> *rows = [NSMutableArray array];
    if (!self.modeButton.hidden) [rows addObject:self.modeButton];
    if (!self.hideButton.hidden) [rows addObject:self.hideButton];
    if (!self.refreshButton.hidden) [rows addObject:self.refreshButton];
    if (!self.closeButton.hidden) [rows addObject:self.closeButton];

    CGFloat cardH = pad + titleH + 12.0 + rows.count * btnH + (rows.count > 0 ? (rows.count - 1) * gap : 0.0) + pad;
    self.card.bounds = CGRectMake(0, 0, cardW, cardH);
    self.card.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    self.card.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.card.bounds cornerRadius:24.0].CGPath;

    self.menuTitle.frame = CGRectMake(pad, pad, cardW - pad * 2.0, titleH);
    CGFloat y = pad + titleH + 12.0;
    for (UIButton *b in rows) {
        b.frame = CGRectMake(pad, y, cardW - pad * 2.0, btnH);
        y += btnH + gap;
    }
}

#pragma mark - 菜单状态

- (void)updateMenuButtons {
    BOOL native = [[YGMManager shared] isNativeMode];
    [self.modeButton setTitle:(native ? @"切换到主题宫格" : @"切换到原版布局") forState:UIControlStateNormal];
    // 原版布局下已有常驻的「返回网格」按钮，因此挂件在任何模式下都可以隐藏
    self.hideButton.hidden = NO;
}

- (void)openMenu {
    if (self.menuOpen || self.animatingMenu) {
        return;
    }
    UIWindow *w = self.view.window;
    UIWindowScene *scene = w.windowScene;
    if (!w || !scene) {
        return;
    }
    self.animatingMenu = YES;
    self.menuOpen = YES;
    [self updateMenuButtons];

    CGRect sb = scene.coordinateSpace.bounds;
    w.frame = sb;
    self.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view.frame = w.bounds;
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];

    self.widgetHost.hidden = YES;
    self.dimView.hidden = NO;
    self.card.hidden = NO;
    self.dimView.alpha = 0.0;
    self.card.alpha = 0.0;
    self.card.transform = CGAffineTransformMakeScale(0.92, 0.92);

    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        weakSelf.dimView.alpha = 1.0;
        weakSelf.card.alpha = 1.0;
        weakSelf.card.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        weakSelf.animatingMenu = NO;
    }];
}

- (void)closeMenu {
    if (!self.menuOpen || self.animatingMenu) {
        return;
    }
    self.animatingMenu = YES;
    self.menuOpen = NO;
    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        weakSelf.dimView.alpha = 0.0;
        weakSelf.card.alpha = 0.0;
        weakSelf.card.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        if (weakSelf.menuOpen) {
            weakSelf.animatingMenu = NO;
            return;
        }
        weakSelf.dimView.hidden = YES;
        weakSelf.card.hidden = YES;
        weakSelf.card.transform = CGAffineTransformIdentity;
        weakSelf.card.alpha = 1.0;
        weakSelf.dimView.alpha = 1.0;
        weakSelf.widgetHost.hidden = NO;
        [weakSelf.widget collapseWindow];
        [weakSelf.view setNeedsLayout];
        [weakSelf.view layoutIfNeeded];
        weakSelf.animatingMenu = NO;
    }];
}

- (void)closeMenuImmediately {
    self.menuOpen = NO;
    self.animatingMenu = NO;
    self.dimView.hidden = YES;
    self.card.hidden = YES;
    self.card.alpha = 1.0;
    self.card.transform = CGAffineTransformIdentity;
    self.dimView.alpha = 1.0;
    self.widgetHost.hidden = NO;
    [self.widget collapseWindow];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
}

#pragma mark - 按钮动作

- (void)onModeTapped {
    [[YGMManager shared] toggleLayout];
    [self closeMenu];
}

- (void)onHideTapped {
    [self closeMenuImmediately];
    [[YGMManager shared] setWidgetHidden:YES];
}

- (void)onRefreshTapped {
    [[YGMManager shared] reloadApps];
    [self closeMenu];
}

- (void)onCloseTapped {
    [self closeMenu];
}

- (void)onDimTapped {
    [self closeMenu];
}

#pragma mark - 挂件手势

- (void)onTap:(UITapGestureRecognizer *)tap {
    if (self.menuOpen || self.animatingMenu) {
        return;
    }
    [self openMenu];
}

- (CGPoint)screenPointForPan:(UIPanGestureRecognizer *)pan {
    UIWindow *w = self.view.window;
    CGPoint local = [pan locationInView:self.view];
    return CGPointMake(w.frame.origin.x + local.x, w.frame.origin.y + local.y);
}

- (CGPoint)clampCenter:(CGPoint)c windowSide:(CGFloat)side sceneSize:(CGSize)sceneSize {
    UIEdgeInsets safe = [self.widget screenSafeInsets];
    CGFloat half = side / 2.0;
    CGFloat minX = safe.left + half + 2.0;
    CGFloat maxX = sceneSize.width - safe.right - half - 2.0;
    CGFloat minY = safe.top + half + 2.0;
    CGFloat maxY = sceneSize.height - safe.bottom - half - 4.0;
    c.x = MIN(MAX(c.x, minX), MAX(minX, maxX));
    c.y = MIN(MAX(c.y, minY), MAX(minY, maxY));
    return c;
}

- (void)onPan:(UIPanGestureRecognizer *)pan {
    UIWindow *w = self.view.window;
    if (!w || !w.windowScene || self.menuOpen) {
        return;
    }
    CGPoint sp = [self screenPointForPan:pan];
    switch (pan.state) {
        case UIGestureRecognizerStateBegan: {
            self.grabOffset = CGPointMake(sp.x - w.center.x, sp.y - w.center.y);
            self.dragStartScreen = sp;
            self.movedEnough = NO;
            break;
        }
        case UIGestureRecognizerStateChanged: {
            if (fabs(sp.x - self.dragStartScreen.x) > 4.0 || fabs(sp.y - self.dragStartScreen.y) > 4.0) {
                self.movedEnough = YES;
            }
            if (!self.movedEnough) {
                break;
            }
            CGRect sb = w.windowScene.coordinateSpace.bounds;
            CGPoint nc = CGPointMake(sp.x - self.grabOffset.x, sp.y - self.grabOffset.y);
            nc = [self clampCenter:nc windowSide:w.bounds.size.width sceneSize:sb.size];
            w.center = nc;
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (!self.movedEnough) {
                self.movedEnough = NO;
                break;
            }
            self.movedEnough = NO;
            CGRect sb = w.windowScene.coordinateSpace.bounds;
            UIEdgeInsets safe = [self.widget screenSafeInsets];
            CGFloat half = w.bounds.size.width / 2.0;
            CGFloat margin = 8.0;
            CGFloat leftX = safe.left + half + margin;
            CGFloat rightX = sb.size.width - safe.right - half - margin;
            CGFloat tx = (w.center.x < sb.size.width / 2.0) ? leftX : rightX;
            CGPoint target = CGPointMake(tx, w.center.y);
            __weak typeof(self) weakSelf = self;
            [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
                w.center = target;
            } completion:^(BOOL finished) {
                [weakSelf.widget persistCenter:w.center sceneBounds:sb];
            }];
            break;
        }
        default:
            break;
    }
}

@end

#pragma mark - 挂件窗口管理

@interface YGMWidget ()
@property (nonatomic, strong, readwrite) UIWindow *window;
@property (nonatomic, weak) UIWindowScene *scene;
@property (nonatomic, strong) YGMWidgetRootViewController *root;
@property (nonatomic, assign) BOOL visible;
@property (nonatomic, assign) CGFloat ballSize;
@property (nonatomic, assign) CGFloat normX;
@property (nonatomic, assign) CGFloat normY;
@property (nonatomic, assign) CGSize lastSceneSize;
@end

@implementation YGMWidget

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        _ballSize = YGMConfigBallSize();
        // iPad 上默认放大到 68pt 更好点按（用户配置更大时以配置为准）
        if (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad) {
            _ballSize = MAX(_ballSize, 68.0);
        }
        _ballSize = MIN(MAX(_ballSize, 40.0), 120.0);
        _normX = [ud objectForKey:YGMWidgetXKey] ? [ud doubleForKey:YGMWidgetXKey] : 0.92;
        _normY = [ud objectForKey:YGMWidgetYKey] ? [ud doubleForKey:YGMWidgetYKey] : 0.58;
        _normX = MIN(MAX(_normX, 0.0), 1.0);
        _normY = MIN(MAX(_normY, 0.0), 1.0);
        _visible = YES;
    }
    return self;
}

- (BOOL)isVisible {
    return self.visible;
}

- (UIEdgeInsets)screenSafeInsets {
    if (!self.scene) {
        return UIEdgeInsetsMake(52.0, 0.0, 30.0, 0.0);
    }
    for (UIWindow *w in self.scene.windows) {
        if (w == self.window) {
            continue;
        }
        if (w.windowLevel == UIWindowLevelNormal && w.rootViewController) {
            UIEdgeInsets insets = w.safeAreaInsets;
            if (insets.top + insets.bottom + insets.left + insets.right > 0.5) {
                return insets;
            }
            return UIEdgeInsetsMake(52.0, 0.0, 30.0, 0.0);
        }
    }
    return UIEdgeInsetsMake(52.0, 0.0, 30.0, 0.0);
}

- (CGRect)collapsedFrame {
    if (!self.scene) {
        return CGRectMake(0, 0, 76, 76);
    }
    CGSize screen = self.scene.coordinateSpace.bounds.size;
    UIEdgeInsets safe = [self screenSafeInsets];
    CGFloat side = self.ballSize + kYGMWidgetShadowMargin * 2.0;
    CGFloat half = side / 2.0;
    CGFloat cx = self.normX * screen.width;
    CGFloat cy = self.normY * screen.height;
    CGFloat minX = safe.left + half + 2.0;
    CGFloat maxX = screen.width - safe.right - half - 2.0;
    CGFloat minY = safe.top + half + 2.0;
    CGFloat maxY = screen.height - safe.bottom - half - 4.0;
    cx = MIN(MAX(cx, minX), MAX(minX, maxX));
    cy = MIN(MAX(cy, minY), MAX(minY, maxY));
    return CGRectMake(cx - half, cy - half, side, side);
}

- (void)collapseWindow {
    if (!self.window || !self.scene) {
        return;
    }
    CGRect f = [self collapsedFrame];
    self.window.frame = f;
    // iPad 上窗口/根视图收起时必须三层一起缩回，否则会出现全屏巨型挂件
    UIView *rootView = self.root.view;
    if (rootView) {
        rootView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        rootView.frame = self.window.bounds;
        [rootView setNeedsLayout];
        [rootView layoutIfNeeded];
    }
}

- (void)installInScene:(UIWindowScene *)scene {
    if (!scene) {
        return;
    }
    if (self.scene == scene && self.window) {
        return;
    }
    if (self.window) {
        self.window.hidden = YES;
        self.window = nil;
        self.root = nil;
    }
    self.scene = scene;

    YGMWidgetRootViewController *root = [[YGMWidgetRootViewController alloc] init];
    root.widget = self;
    self.root = root;

    UIWindow *w = [[UIWindow alloc] initWithWindowScene:scene];
    // 低于系统弹窗/微珠等较高层级窗口，避免与后台管理模块抢层级
    w.windowLevel = UIWindowLevelNormal + 10.0;
    w.backgroundColor = [UIColor clearColor];
    w.opaque = NO;
    w.rootViewController = root;
    self.window = w;
    self.lastSceneSize = scene.coordinateSpace.bounds.size;
    root.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    w.frame = [self collapsedFrame];
    root.view.frame = w.bounds;
    w.hidden = !self.visible;

    YGMLog(@"小挂件窗口已创建（%.0fx%.0f，位置 %.2f,%.2f）", w.bounds.size.width, w.bounds.size.height, self.normX, self.normY);
}

- (void)setWidgetVisible:(BOOL)visible {
    self.visible = visible;
    if (!self.window) {
        return;
    }
    if (!visible) {
        if (self.root.menuOpen || self.root.animatingMenu) {
            [self.root closeMenuImmediately];
        }
        self.window.hidden = YES;
    } else {
        if (self.window.hidden) {
            self.window.frame = [self collapsedFrame];
            self.window.hidden = NO;
        }
    }
}

- (void)tickSceneLayout {
    if (!self.window || !self.scene) {
        return;
    }
    CGRect sb = self.scene.coordinateSpace.bounds;
    if (!CGSizeEqualToSize(sb.size, self.lastSceneSize)) {
        self.lastSceneSize = sb.size;
        if (self.root.menuOpen) {
            self.window.frame = sb;
            self.root.view.frame = self.window.bounds;
        } else {
            [self collapseWindow];
        }
        [self.root.view setNeedsLayout];
        [self.root.view layoutIfNeeded];
    }
}

- (void)persistCenter:(CGPoint)center sceneBounds:(CGRect)bounds {
    if (bounds.size.width <= 0 || bounds.size.height <= 0) {
        return;
    }
    self.normX = MIN(MAX(center.x / bounds.size.width, 0.0), 1.0);
    self.normY = MIN(MAX(center.y / bounds.size.height, 0.0), 1.0);
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setDouble:self.normX forKey:YGMWidgetXKey];
    [ud setDouble:self.normY forKey:YGMWidgetYKey];
}

@end