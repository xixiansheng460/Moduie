#import "YGMManager.h"
#import "YGMDefines.h"
#import "YGMGridViewController.h"
#import "YGMWidget.h"

static NSString *const kYGMNativeModeKey = @"YSYGridMenu.nativeList";
static NSString *const kYGMWidgetHiddenKey = @"YSYGridMenu.widgetHidden";

static const CGFloat kYGMTickInterval = 0.5;
static const NSInteger kYGMHostMaxDepth = 12;

@interface YGMManager ()
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, strong) YGMGridViewController *gridVC;
@property (nonatomic, strong) UIButton *returnButton;
@property (nonatomic, weak) UIViewController *hostVC;
@property (nonatomic, assign) BOOL nativeMode;
@property (nonatomic, assign) BOOL widgetHidden;
@property (nonatomic, strong) YGMWidget *widget;
@property (nonatomic, assign) NSInteger tickCount;
@property (nonatomic, assign) BOOL loggedWaiting;
@property (nonatomic, weak) UITextField *nativeSearchField;
@property (nonatomic, weak) UIView *nativeSearchBarView;
@property (nonatomic, copy) NSString *lastNativeSearchQuery;
@end

@implementation YGMManager

+ (instancetype)shared {
    static YGMManager *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[YGMManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        _nativeMode = [ud boolForKey:kYGMNativeModeKey];
        _widgetHidden = [ud boolForKey:kYGMWidgetHiddenKey];
        _widget = [[YGMWidget alloc] init];
    }
    return self;
}

#pragma mark - 安装与心跳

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
    if (self.timer) {
        return;
    }
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(onSceneOrAppActive:) name:UISceneDidActivateNotification object:nil];
    [nc addObserver:self selector:@selector(onSceneOrAppActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:self selector:@selector(onNativeSearchTextChanged:) name:UITextFieldTextDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(onNativeSearchTextChanged:) name:UITextFieldTextDidEndEditingNotification object:nil];
    [nc addObserver:self selector:@selector(onNativeSearchTextChanged:) name:@"UISearchBarTextDidChangeNotification" object:nil];

    YGMLog(@"管理器启动 | 原版布局=%d 挂件隐藏=%d", self.nativeMode, self.widgetHidden);

    self.timer = [NSTimer timerWithTimeInterval:kYGMTickInterval target:self selector:@selector(tick) userInfo:nil repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self tick];
}

- (void)onSceneOrAppActive:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self tick];
        [self.gridVC reloadApps];
        if (self.hostVC && self.gridVC) {
            [self syncNativeSearchForHostView:self.hostVC.view];
        }
    });
}

#pragma mark - LC 原生搜索框对接

- (BOOL)isSearchLikeTextField:(UITextField *)tf {
    if (!tf) {
        return NO;
    }
    NSString *cls = NSStringFromClass([tf class]);
    if ([cls containsString:@"Search"]) {
        return YES;
    }
    if ([tf isKindOfClass:[UISearchTextField class]]) {
        return YES;
    }
    NSString *ph = tf.placeholder ?: tf.attributedPlaceholder.string ?: @"";
    if (ph.length > 0 && ([ph containsString:@"搜索"] || [ph localizedCaseInsensitiveContainsString:@"search"])) {
        return YES;
    }
    return NO;
}

- (UIView *)findNativeSearchInView:(UIView *)view textField:(UITextField **)outField depth:(NSInteger)depth {
    if (!view || depth > 14 || view.hidden || view.alpha < 0.01) {
        return nil;
    }
    if (self.gridVC && (view == self.gridVC.view || [view isDescendantOfView:self.gridVC.view])) {
        return nil;
    }
    if (self.returnButton && (view == self.returnButton || [view isDescendantOfView:self.returnButton])) {
        return nil;
    }
    if ([view isKindOfClass:[UISearchBar class]]) {
        UISearchBar *bar = (UISearchBar *)view;
        UITextField *tf = nil;
        for (UIView *sub in bar.subviews) {
            UIView *found = [self findNativeSearchInView:sub textField:&tf depth:0];
            if (found) {
                break;
            }
        }
        if (outField) {
            *outField = tf;
        }
        return bar;
    }
    if ([view isKindOfClass:[UITextField class]] && [self isSearchLikeTextField:(UITextField *)view]) {
        if (outField) {
            *outField = (UITextField *)view;
        }
        return view;
    }
    // 先找 UISearchBar / 搜索样式的输入框（倒序，优先上层）
    for (UIView *sub in view.subviews.reverseObjectEnumerator) {
        UITextField *tf = nil;
        UIView *found = [self findNativeSearchInView:sub textField:&tf depth:depth + 1];
        if (found) {
            if (outField) {
                *outField = tf;
            }
            return found;
        }
    }
    return nil;
}

- (void)registerNativeSearchBar:(UIView *)bar textField:(UITextField *)tf {
    if (self.nativeSearchField == tf && self.nativeSearchBarView == bar) {
        return;
    }
    BOOL hadOne = (self.nativeSearchField != nil || self.nativeSearchBarView != nil);
    self.nativeSearchField = tf;
    self.nativeSearchBarView = bar;
    self.lastNativeSearchQuery = nil;
    if (bar || tf) {
        YGMLog(@"已对接 LC 原生搜索框：%@ / %@", bar ? NSStringFromClass([bar class]) : @"-", tf ? NSStringFromClass([tf class]) : @"-");
    } else if (hadOne) {
        YGMLog(@"LC 原生搜索框已不可见，恢复全部应用");
    }
    if (tf && self.gridVC) {
        NSString *text = tf.text ?: @"";
        self.lastNativeSearchQuery = text;
        [self.gridVC setSearchQuery:text];
    }
}

- (BOOL)isViewEffectivelyVisible:(UIView *)view {
    if (!view || !view.window || view.hidden || view.alpha < 0.02) {
        return NO;
    }
    UIView *p = view.superview;
    NSInteger guard = 0;
    while (p && guard++ < 30) {
        if (p.hidden || p.alpha < 0.02) {
            return NO;
        }
        p = p.superview;
    }
    return YES;
}

/// 原生搜索框必须真的在窗口里、没有被盖住（hitTest 能命中搜索控件本身或同组小容器）
- (BOOL)isSearchControlHitTestable:(UIView *)anchor field:(UITextField *)tf {
    if (![self isViewEffectivelyVisible:anchor]) {
        return NO;
    }
    UIWindow *win = anchor.window;
    if (!win) {
        return NO;
    }
    UIView *target = tf ?: anchor;
    CGRect rWin = [target convertRect:target.bounds toView:nil];
    if (CGRectIsNull(rWin) || CGRectIsEmpty(rWin)) {
        return NO;
    }
    CGRect inter = CGRectIntersection(rWin, win.bounds);
    if (CGRectIsNull(inter) || inter.size.width < 30.0 || inter.size.height < 8.0) {
        return NO;
    }
    CGPoint center = [target convertPoint:CGPointMake(CGRectGetMidX(target.bounds), CGRectGetMidY(target.bounds)) toView:win];
    UIView *hit = [win hitTest:center withEvent:nil];
    // 宫格覆盖在 LC 原生页面之上：判断原生搜索是否可用时临时让宫格不参与命中，
    // 这样首次挂载（透明条带还没算出来）也能识别到下面的原生搜索框。
    if (hit && self.gridVC && (hit == self.gridVC.view || [hit isDescendantOfView:self.gridVC.view])) {
        BOOL wasEnabled = self.gridVC.view.userInteractionEnabled;
        self.gridVC.view.userInteractionEnabled = NO;
        hit = [win hitTest:center withEvent:nil];
        self.gridVC.view.userInteractionEnabled = wasEnabled;
    }
    if (!hit) {
        return NO;
    }
    if (hit == anchor || [hit isDescendantOfView:anchor]) {
        return YES;
    }
    // 命中搜索框内部玻璃底板等近邻容器：沿父链往上找搜索控件或搜索样式的小容器
    UIView *p = hit;
    NSInteger guard = 0;
    while (p && guard++ < 6) {
        if (p == anchor || [anchor isDescendantOfView:p]) {
            return (p.bounds.size.height > 0.0 && p.bounds.size.height < 320.0);
        }
        if ([p isKindOfClass:[UISearchBar class]] || [NSStringFromClass([p class]) containsString:@"Search"]) {
            return YES;
        }
        p = p.superview;
    }
    if (self.gridVC && (hit == self.gridVC.view || [hit isDescendantOfView:self.gridVC.view])) {
        return NO;
    }
    return NO;
}

/// 在宿主视图、导航栏、searchController.searchBar 里找真正可见可交互的原生搜索框
- (UIView *)findVisibleNativeSearchForHost:(UIViewController *)host field:(UITextField **)outField {
    NSMutableArray<UIView *> *roots = [NSMutableArray array];
    if (host.view) {
        [roots addObject:host.view];
    }
    UINavigationController *nav = host.navigationController ?: host.parentViewController.navigationController;
    if (nav.navigationBar) {
        [roots addObject:nav.navigationBar];
    }
    NSMutableArray<UIViewController *> *vcs = [NSMutableArray array];
    if (host) [vcs addObject:host];
    if (host.parentViewController) [vcs addObject:host.parentViewController];
    if (nav.topViewController) [vcs addObject:nav.topViewController];
    if (nav) [vcs addObject:nav];
    for (UIViewController *vc in vcs) {
        UISearchController *sc = vc.navigationItem.searchController;
        if (sc && sc.searchBar) {
            [roots addObject:sc.searchBar];
        }
        if (vc.navigationItem.titleView) {
            [roots addObject:vc.navigationItem.titleView];
        }
    }
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];
    for (UIView *root in roots) {
        NSValue *key = [NSValue valueWithNonretainedObject:root];
        if ([seen containsObject:key]) {
            continue;
        }
        [seen addObject:key];
        UITextField *tf = nil;
        UIView *found = [self findNativeSearchInView:root textField:&tf depth:0];
        if (!found) {
            continue;
        }
        if ([self isSearchControlHitTestable:found field:tf]) {
            if (outField) {
                *outField = tf;
            }
            return found;
        }
    }
    return nil;
}

- (void)resetNativeSearchHeights {
    if (!self.gridVC) {
        return;
    }
    if (self.gridVC.nativeSearchTop != 0.0 || self.gridVC.nativeSearchBottom != 0.0) {
        self.gridVC.nativeSearchTop = 0.0;
        self.gridVC.nativeSearchBottom = 0.0;
        [self.gridVC.view setNeedsLayout];
    }
}

- (void)syncNativeSearchForHostView:(UIView *)hostView {
    if (!hostView || !self.gridVC || !self.gridVC.isViewLoaded) {
        return;
    }
    UITextField *tf = nil;
    UIView *bar = [self findVisibleNativeSearchForHost:self.hostVC field:&tf];
    if (!bar) {
        [self registerNativeSearchBar:nil textField:nil];
        [self resetNativeSearchHeights];
        [self.gridVC setHasNativeSearch:NO];
        return;
    }
    CGRect r = [bar convertRect:bar.bounds toView:self.gridVC.view];
    CGRect gb = self.gridVC.view.bounds;
    CGFloat H = gb.size.height;
    // 落在宫格范围内且位于上半区才裁出透明搜索条带；完全在宫格外面（如导航栏里）则只对接搜索、不偏移
    BOOL intersectsGrid = CGRectGetMaxY(r) > 1.0 && CGRectGetMinY(r) < H &&
                          CGRectGetMaxX(r) > 1.0 && CGRectGetMinX(r) < gb.size.width;
    BOOL stripeOK = intersectsGrid && r.size.height >= 8.0 && r.size.width >= 30.0 &&
                    r.origin.y >= -2.0 && r.origin.y <= H * 0.55 && CGRectGetMaxY(r) <= H + 1.0;
    if (intersectsGrid && !stripeOK) {
        [self registerNativeSearchBar:nil textField:nil];
        [self resetNativeSearchHeights];
        [self.gridVC setHasNativeSearch:NO];
        return;
    }
    CGFloat top = 0.0;
    CGFloat bottom = 0.0;
    if (stripeOK) {
        top = MAX(0.0, floor(CGRectGetMinY(r)));
        bottom = MIN(H, ceil(CGRectGetMaxY(r)));
    }
    [self registerNativeSearchBar:bar textField:tf];
    [self.gridVC setHasNativeSearch:YES];
    if (fabs(self.gridVC.nativeSearchTop - top) > 0.5 || fabs(self.gridVC.nativeSearchBottom - bottom) > 0.5) {
        self.gridVC.nativeSearchTop = top;
        self.gridVC.nativeSearchBottom = bottom;
        [self.gridVC.view setNeedsLayout];
        YGMLog(@"原生搜索框位置更新：top=%.0f bottom=%.0f（%.0fx%.0f，%@）", top, bottom, r.size.width, r.size.height, stripeOK ? @"宫格内条带" : @"宫格外导航栏");
    }
    if (tf && self.gridVC) {
        NSString *cur = tf.text ?: @"";
        if (self.lastNativeSearchQuery == nil || ![cur isEqualToString:self.lastNativeSearchQuery]) {
            self.lastNativeSearchQuery = cur;
            [self.gridVC setSearchQuery:cur];
        }
    }
}

- (void)onNativeSearchTextChanged:(NSNotification *)note {
    if (!self.gridVC) {
        return;
    }
    UITextField *tf = self.nativeSearchField;
    if (!tf) {
        return;
    }
    BOOL match = (note.object == tf) || (self.nativeSearchBarView && note.object == self.nativeSearchBarView);
    if (!match) {
        return;
    }
    NSString *text = tf.text ?: @"";
    self.lastNativeSearchQuery = text;
    [self.gridVC setSearchQuery:text];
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

- (void)tick {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self tick];
        });
        return;
    }
    self.tickCount++;
    UIWindowScene *scene = [self activeScene];
    if (!scene) {
        if (self.tickCount % 10 == 0) {
            YGMLog(@"等待 UIWindowScene…（第 %ld 次）", (long)self.tickCount);
        }
        return;
    }

    // 1) 小挂件
    [self.widget installInScene:scene];
    [self.widget setWidgetVisible:!self.widgetHidden];
    [self.widget tickSceneLayout];

    // 2) 主题宫格挂载
    if (self.hostVC && self.gridVC && self.gridVC.view.superview == self.hostVC.view) {
        [self syncNativeSearchForHostView:self.hostVC.view];
        return;
    }
    if (self.tickCount % 2 != 0) {
        // 没挂上时每 1 秒找一次宿主，避免刷日志
        return;
    }
    [self findHostAndMountInScene:scene];
}

#pragma mark - 查找 LiveContainer 应用列表宿主

- (BOOL)isHostingController:(UIViewController *)vc {
    return [NSStringFromClass([vc class]) containsString:@"HostingController"];
}

- (NSString *)titleOfController:(UIViewController *)vc {
    if (vc.navigationItem.title.length > 0) {
        return vc.navigationItem.title;
    }
    if (vc.title.length > 0) {
        return vc.title;
    }
    NSString *navTitle = vc.navigationController.navigationBar.topItem.title;
    if (navTitle.length > 0) {
        return navTitle;
    }
    return nil;
}

- (BOOL)isAppListTitle:(NSString *)title {
    if (title.length == 0) {
        return NO;
    }
    if ([title containsString:@"My Apps"]) {
        return YES;
    }
    if ([title containsString:@"我的应用"] || [title containsString:@"我的 App"] || [title containsString:@"我的App"]) {
        return YES;
    }
    NSString *localized = [[NSBundle mainBundle] localizedStringForKey:@"lc.appList.myApps" value:@"" table:nil];
    if (localized.length && ![localized isEqualToString:@"lc.appList.myApps"] && [title isEqualToString:localized]) {
        return YES;
    }
    return NO;
}

- (UIViewController *)searchHostInController:(UIViewController *)vc depth:(NSInteger)depth visited:(NSHashTable *)visited {
    if (!vc || depth > kYGMHostMaxDepth) {
        return nil;
    }
    if ([vc isKindOfClass:[YGMGridViewController class]]) {
        return nil;
    }
    if ([visited containsObject:vc]) {
        return nil;
    }
    [visited addObject:vc];

    if ([vc isKindOfClass:[UITabBarController class]]) {
        UIViewController *selected = ((UITabBarController *)vc).selectedViewController;
        if (selected) {
            UIViewController *found = [self searchHostInController:selected depth:depth + 1 visited:visited];
            if (found) {
                return found;
            }
        }
    } else if ([vc isKindOfClass:[UINavigationController class]]) {
        UINavigationController *nav = (UINavigationController *)vc;
        UIViewController *top = nav.topViewController ?: nav.visibleViewController;
        if (top) {
            UIViewController *found = [self searchHostInController:top depth:depth + 1 visited:visited];
            if (found) {
                return found;
            }
        }
    }

    BOOL loadedWithWindow = vc.isViewLoaded && vc.view.window != nil && !vc.view.hidden;
    if (loadedWithWindow && [self isHostingController:vc] && [self isAppListTitle:[self titleOfController:vc]]) {
        return vc;
    }

    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *found = [self searchHostInController:child depth:depth + 1 visited:visited];
        if (found) {
            return found;
        }
    }
    return nil;
}

/// 标题没匹配上时的兜底：仅限底部 Tab 第一个页签里的 HostingController
- (UIViewController *)fallbackHostInWindow:(UIWindow *)window {
    UIViewController *root = window.rootViewController;
    if (!root) {
        return nil;
    }
    UIViewController *top = root;
    if ([root isKindOfClass:[UITabBarController class]]) {
        UITabBarController *tab = (UITabBarController *)root;
        if (tab.selectedIndex != 0) {
            return nil;
        }
        top = tab.selectedViewController;
    }
    NSInteger guard = 0;
    while ([top isKindOfClass:[UINavigationController class]] && guard++ < 5) {
        UIViewController *next = ((UINavigationController *)top).topViewController ?: ((UINavigationController *)top).visibleViewController;
        if (!next || next == top) {
            break;
        }
        top = next;
    }
    if (!top || ![top isViewLoaded] || top.view.window == nil || top.view.hidden) {
        return nil;
    }
    if ([self isHostingController:top] && ![top isKindOfClass:[YGMGridViewController class]]) {
        return top;
    }
    for (UIViewController *child in top.childViewControllers) {
        if ([self isHostingController:child] && child.isViewLoaded && child.view.window != nil && !child.view.hidden) {
            return child;
        }
    }
    return nil;
}

- (void)findHostAndMountInScene:(UIWindowScene *)scene {
    UIViewController *found = nil;
    UIWindow *widgetWindow = self.widget.window;
    NSArray<UIWindow *> *windows = scene.windows;

    for (UIWindow *w in windows) {
        if (w == widgetWindow) {
            continue;
        }
        UIViewController *root = w.rootViewController;
        if (!root) {
            continue;
        }
        if ([root isKindOfClass:[YGMGridViewController class]]) {
            continue;
        }
        NSHashTable *visited = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
        found = [self searchHostInController:root depth:0 visited:visited];
        if (found) {
            break;
        }
    }

    if (!found) {
        for (UIWindow *w in windows) {
            if (w == widgetWindow || !w.rootViewController) {
                continue;
            }
            found = [self fallbackHostInWindow:w];
            if (found) {
                YGMLog(@"未匹配到标题「My Apps」，使用首屏 HostingController 兜底：%@", NSStringFromClass([found class]));
                break;
            }
        }
    }

    if (!found) {
        if (self.tickCount % 20 == 0 && !self.loggedWaiting) {
            self.loggedWaiting = YES;
            YGMLog(@"尚未找到应用列表宿主（继续等待）| windows=%lu", (unsigned long)windows.count);
        }
        return;
    }
    self.loggedWaiting = NO;
    [self mountOnHost:found];
}

- (void)mountOnHost:(UIViewController *)host {
    if (!host) {
        return;
    }
    if (!host.isViewLoaded) {
        return;
    }

    // 清理旧挂载
    if (self.gridVC) {
        [self.gridVC willMoveToParentViewController:nil];
        [self.gridVC.view removeFromSuperview];
        [self.gridVC removeFromParentViewController];
        self.gridVC = nil;
    }
    if (self.returnButton) {
        [self.returnButton removeFromSuperview];
        self.returnButton = nil;
    }

    YGMGridViewController *grid = [[YGMGridViewController alloc] init];
    self.gridVC = grid;
    self.hostVC = host;

    [host addChildViewController:grid];
    UIView *hostView = host.view;
    UIView *gridView = grid.view;
    gridView.translatesAutoresizingMaskIntoConstraints = NO;
    [hostView addSubview:gridView];
    [NSLayoutConstraint activateConstraints:@[
        [gridView.leadingAnchor constraintEqualToAnchor:hostView.leadingAnchor],
        [gridView.trailingAnchor constraintEqualToAnchor:hostView.trailingAnchor],
        [gridView.topAnchor constraintEqualToAnchor:hostView.topAnchor],
        [gridView.bottomAnchor constraintEqualToAnchor:hostView.bottomAnchor],
    ]];
    [grid didMoveToParentViewController:host];

    // 原版布局下常驻的「返回网格」按钮：与挂件显隐解耦，避免隐藏挂件后回不来
    UIButton *ret = [self makeReturnButton];
    self.returnButton = ret;
    [hostView addSubview:ret];
    [NSLayoutConstraint activateConstraints:@[
        [ret.trailingAnchor constraintEqualToAnchor:hostView.trailingAnchor constant:-16.0],
        [ret.bottomAnchor constraintEqualToAnchor:hostView.safeAreaLayoutGuide.bottomAnchor constant:-12.0],
    ]];

    gridView.hidden = self.nativeMode;
    ret.hidden = !self.nativeMode;
    if (self.nativeMode) {
        [hostView bringSubviewToFront:ret];
    } else {
        [hostView bringSubviewToFront:gridView];
    }
    [grid setBackgroundPlaybackActive:!self.nativeMode];
    [grid refreshState];
    [grid reloadApps];
    [self syncNativeSearchForHostView:hostView];

    YGMLog(@"已挂载到应用列表宿主 %@（标题「%@」）| 当前模式=%@ | 宿主安全区 top=%.0f bottom=%.0f",
           NSStringFromClass([host class]),
           [self titleOfController:host] ?: @"?",
           self.nativeMode ? @"原版" : @"主题宫格",
           hostView.safeAreaInsets.top, hostView.safeAreaInsets.bottom);
}

#pragma mark - 状态切换

- (UIButton *)makeReturnButton {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *cfg = [UIButtonConfiguration filledButtonConfiguration];
    cfg.baseBackgroundColor = YGMHexColor(0x3B6FE0, 0.96);
    cfg.baseForegroundColor = [UIColor whiteColor];
    cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    cfg.image = [UIImage systemImageNamed:@"square.grid.3x3.fill"];
    cfg.title = @"返回网格";
    cfg.imagePadding = 6.0;
    cfg.contentInsets = NSDirectionalEdgeInsetsMake(9.0, 14.0, 9.0, 16.0);
    cfg.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> *(NSDictionary<NSAttributedStringKey, id> *incoming) {
        NSMutableDictionary<NSAttributedStringKey, id> *out = [incoming mutableCopy];
        out[NSFontAttributeName] = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        return out;
    };
    b.configuration = cfg;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.layer.shadowColor = [UIColor blackColor].CGColor;
    b.layer.shadowOpacity = 0.22;
    b.layer.shadowRadius = 10.0;
    b.layer.shadowOffset = CGSizeMake(0, 4);
    [b addTarget:self action:@selector(onReturnButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)onReturnButtonTapped {
    YGMLog(@"点击「返回网格」");
    [self setNativeMode:NO];
}

- (void)applyLayoutMode {
    if (self.gridVC && self.gridVC.view.superview) {
        self.gridVC.view.hidden = self.nativeMode;
        [self.gridVC setBackgroundPlaybackActive:!self.nativeMode];
        if (!self.nativeMode) {
            [self.gridVC.view.superview bringSubviewToFront:self.gridVC.view];
            [self.gridVC reloadApps];
            [self syncNativeSearchForHostView:self.gridVC.view.superview];
        }
    }
    if (self.returnButton && self.returnButton.superview) {
        self.returnButton.hidden = !self.nativeMode;
        if (self.nativeMode) {
            [self.returnButton.superview bringSubviewToFront:self.returnButton];
        }
    }
    [self.gridVC refreshState];
}

- (BOOL)isNativeMode {
    return self.nativeMode;
}

- (BOOL)isWidgetHidden {
    return self.widgetHidden;
}

- (void)setNativeMode:(BOOL)native {
    _nativeMode = native;
    [[NSUserDefaults standardUserDefaults] setBool:native forKey:kYGMNativeModeKey];
    YGMLog(@"布局切换：%@", native ? @"原版布局" : @"主题宫格");
    [self applyLayoutMode];
}

- (void)toggleLayout {
    [self setNativeMode:!self.nativeMode];
}

- (void)setWidgetHidden:(BOOL)hidden {
    if (_widgetHidden == hidden) {
        [self.widget setWidgetVisible:!hidden];
        return;
    }
    _widgetHidden = hidden;
    [[NSUserDefaults standardUserDefaults] setBool:hidden forKey:kYGMWidgetHiddenKey];
    YGMLog(@"小挂件：%@", hidden ? @"隐藏" : @"显示");
    [self.widget setWidgetVisible:!hidden];
    [self.gridVC refreshState];
}

- (void)toggleWidgetVisibility {
    [self setWidgetHidden:!self.widgetHidden];
}

- (void)reloadApps {
    [self.gridVC reloadApps];
}

- (void)refreshGridState {
    [self.gridVC refreshState];
}

@end

#pragma mark - 顶层控制器

UIViewController *YGMNewTopViewController(void) {
    UIWindow *keyWindow = nil;
    UIWindow *fallbackWindow = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) {
                keyWindow = w;
                break;
            }
            if (!fallbackWindow && w.windowLevel == UIWindowLevelNormal && w.rootViewController) {
                fallbackWindow = w;
            }
        }
        if (keyWindow) {
            break;
        }
    }
    UIWindow *window = keyWindow ?: fallbackWindow;
    UIViewController *top = window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) {
        top = top.presentedViewController;
    }
    return top;
}