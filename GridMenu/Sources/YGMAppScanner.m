#import "YGMAppScanner.h"
#import "YGMDefines.h"

// 宿主的类（LiveContainer 内部实现，避免编译期依赖其头文件，用同名声明动态调用）
@interface LCAppInfo : NSObject
- (instancetype)initWithBundlePath:(NSString *)bundlePath;
- (NSString *)displayName;
- (NSString *)bundleIdentifier;
- (NSString *)dataUUID;
- (NSString *)relativeBundlePath;
- (BOOL)isHidden;
- (BOOL)isLocked;
- (UIImage *)iconIsDarkIcon:(BOOL)isDarkIcon;
- (NSUInteger)defaultClassicMode;
- (void)patchExecAndSignIfNeedWithCompletionHandler:(void (^)(bool success, NSString *errorInfo))completion
                                    progressHandler:(void (^)(id progress))progress
                                         forceSign:(BOOL)forceSign;
@end

@interface LCSharedUtils : NSObject
+ (NSURL *)appGroupPath;
+ (BOOL)launchToGuestAppWithClassicMode:(NSUInteger)classicMode;
@end

@interface UIImage (YGMGeneratedIcon)
+ (UIImage *)generateIconForBundleURL:(NSURL *)url style:(NSInteger)style hasBorder:(BOOL)hasBorder;
@end

@implementation YGMAppItem
@end

@implementation YGMAppScanner


/// 递归扫描目录（最多两层），把 *.app 当作 App；不进入 .app 内部
static void YGMScanDirectory(NSString *dir, NSString *root, NSMutableArray<NSString *> *bundlePaths, NSInteger depth) {
    if (depth > 2) {
        return;
    }
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:NULL];
    for (NSString *item in items) {
        if ([item hasPrefix:@"."]) {
            continue;
        }
        NSString *full = [dir stringByAppendingPathComponent:item];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:full isDirectory:&isDir] || !isDir) {
            continue;
        }
        if ([item.pathExtension.lowercaseString isEqualToString:@"app"]) {
            if ([fm fileExistsAtPath:[full stringByAppendingPathComponent:@"Info.plist"]]) {
                [bundlePaths addObject:full];
            }
            continue;
        }
        YGMScanDirectory(full, root, bundlePaths, depth + 1);
    }
}

static UIImage *YGMFindIconFileInBundle(NSString *bundlePath) {
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[bundlePath stringByAppendingPathComponent:@"Info.plist"]];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSDictionary *icons = info[@"CFBundleIcons"];
    NSDictionary *primary = icons[@"CFBundlePrimaryIcon"];
    NSArray<NSString *> *files = primary[@"CFBundleIconFiles"];
    if ([files isKindOfClass:[NSArray class]]) {
        for (NSString *name in files) {
            [names addObject:name];
        }
    }
    if ([info[@"CFBundleIconFile"] isKindOfClass:[NSString class]]) {
        [names addObject:info[@"CFBundleIconFile"]];
    }
    [names addObjectsFromArray:@[@"AppIcon60x60@3x.png", @"AppIcon60x60@2x.png", @"AppIcon60x60.png", @"Icon@3x.png", @"Icon@2x.png", @"Icon.png"]];

    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *name in names.reverseObjectEnumerator) {
        NSArray<NSString *> *candidates = [name.pathExtension length] > 0
            ? @[name]
            : @[[name stringByAppendingString:@"@3x.png"], [name stringByAppendingString:@"@2x.png"], [name stringByAppendingString:@".png"], [name stringByAppendingString:@"60x60@2x.png"]];
        for (NSString *cand in candidates) {
            NSString *path = [bundlePath stringByAppendingPathComponent:cand];
            if ([fm fileExistsAtPath:path]) {
                UIImage *img = [[UIImage alloc] initWithContentsOfFile:path];
                if (img) {
                    return img;
                }
            }
        }
    }
    return nil;
}

+ (NSArray<YGMAppItem *> *)scanApps {
    NSMutableArray<NSString *> *roots = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];

    NSString *mainApps = [[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:@"Applications"];
    if ([fm fileExistsAtPath:mainApps]) {
        [roots addObject:mainApps];
    }

    id shared = NSClassFromString(@"LCSharedUtils");
    if (shared && [shared respondsToSelector:@selector(appGroupPath)]) {
        NSURL *groupURL = [shared appGroupPath];
        NSString *sharedApps = [[groupURL.path stringByAppendingPathComponent:@"LiveContainer"] stringByAppendingPathComponent:@"Applications"];
        if (sharedApps.length && ![roots containsObject:sharedApps] && [fm fileExistsAtPath:sharedApps]) {
            [roots addObject:sharedApps];
        }
    }

    NSMutableArray<YGMAppItem *> *result = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    Class appInfoClass = NSClassFromString(@"LCAppInfo");

    for (NSString *root in roots) {
        NSMutableArray<NSString *> *bundlePaths = [NSMutableArray array];
        YGMScanDirectory(root, root, bundlePaths, 0);

        for (NSString *bundlePath in bundlePaths) {
            if ([seen containsObject:bundlePath]) {
                continue;
            }
            [seen addObject:bundlePath];

            NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:[bundlePath stringByAppendingPathComponent:@"Info.plist"]] ?: @{};
            NSString *fallbackName = plist[@"CFBundleDisplayName"] ?: plist[@"CFBundleName"] ?: plist[@"CFBundleExecutable"] ?: bundlePath.lastPathComponent;
            NSString *fallbackID = plist[@"CFBundleIdentifier"] ?: @"";
            NSString *relative = [bundlePath substringFromIndex:MIN(bundlePath.length, root.length + 1)];

            NSString *name = fallbackName;
            NSString *bundleID = fallbackID;
            NSString *dataUUID = nil;
            NSUInteger classicMode = 0;
            UIImage *icon = nil;
            BOOL hidden = NO;

            LCAppInfo *info = nil;
            if (appInfoClass) {
                info = [[appInfoClass alloc] initWithBundlePath:bundlePath];
                if ([info respondsToSelector:@selector(isHidden)]) {
                    hidden = [info isHidden];
                }
                if ([info respondsToSelector:@selector(relativeBundlePath)]) {
                    NSString *rel = [info relativeBundlePath];
                    if (rel.length) {
                        relative = rel;
                    }
                }
                if ([info respondsToSelector:@selector(displayName)]) {
                    NSString *n = [info displayName];
                    if (n.length) name = n;
                }
                if ([info respondsToSelector:@selector(bundleIdentifier)]) {
                    NSString *bid = [info bundleIdentifier];
                    if (bid.length) bundleID = bid;
                }
                if ([info respondsToSelector:@selector(dataUUID)]) {
                    dataUUID = [info dataUUID];
                }
                if ([info respondsToSelector:@selector(defaultClassicMode)]) {
                    classicMode = [info defaultClassicMode];
                }
                if ([info respondsToSelector:@selector(iconIsDarkIcon:)]) {
                    icon = [info iconIsDarkIcon:NO];
                }
            }

            if (hidden) {
                // 隐藏 App 不进网格（与 LiveContainer 列表的隐藏逻辑保持一致）
                continue;
            }

            if (!icon && [UIImage respondsToSelector:@selector(generateIconForBundleURL:style:hasBorder:)]) {
                icon = [UIImage generateIconForBundleURL:[NSURL fileURLWithPath:bundlePath] style:0 hasBorder:NO];
            }
            if (!icon) {
                icon = YGMFindIconFileInBundle(bundlePath);
            }

            YGMAppItem *item = [[YGMAppItem alloc] init];
            item.name = name ?: @"App";
            item.bundleID = bundleID ?: @"";
            item.relativePath = relative ?: bundlePath.lastPathComponent;
            item.bundlePath = bundlePath;
            item.dataUUID = dataUUID;
            item.icon = icon;
            item.classicMode = classicMode;
            [result addObject:item];
        }
    }

    [result sortUsingComparator:^NSComparisonResult(YGMAppItem *a, YGMAppItem *b) {
        return [a.name localizedStandardCompare:b.name];
    }];

    YGMLog(@"扫描到 %lu 个 App（%lu 个目录）", (unsigned long)result.count, (unsigned long)roots.count);
    return result;
}

/// 走 LiveContainer 原生 deep link：LCAppListView 收到后调用 LCAppModel.runApp，
/// 这样多任务模式、微珠（LCFloatingMenu）后台管理、共享实例转发、签名、锁定验证都会按 LC 原生逻辑执行。
+ (BOOL)openNativeLaunchURLForApp:(YGMAppItem *)app {
    if (app.relativePath.length == 0) {
        return NO;
    }
    NSString *scheme = @"livecontainer";
    Class utils = NSClassFromString(@"LCUtils");
    if (utils && [utils respondsToSelector:@selector(appUrlScheme)]) {
        NSString *s = ((NSString *(*)(id, SEL))objc_msgSend)((id)utils, @selector(appUrlScheme));
        if (s.length > 0) {
            scheme = s;
        }
    }
    NSURLComponents *components = [NSURLComponents componentsWithString:[NSString stringWithFormat:@"%@://livecontainer-launch", scheme]];
    NSMutableArray<NSURLQueryItem *> *items = [NSMutableArray array];
    [items addObject:[NSURLQueryItem queryItemWithName:@"bundle-name" value:app.relativePath]];
    if (app.dataUUID.length > 0) {
        [items addObject:[NSURLQueryItem queryItemWithName:@"container-folder-name" value:app.dataUUID]];
    }
    components.queryItems = items;
    NSURL *url = components.URL;
    if (!url) {
        return NO;
    }
    YGMLog(@"通过 LC 原生通道启动 %@ -> %@", app.name, url.absoluteString);
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL success) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!success) {
                YGMLog(@"deep link 未被系统接受，回退到直接启动通道：%@", app.name);
                [self directLaunchApp:app completion:nil];
            }
        });
    }];
    return YES;
}

/// 旧通道（兜底）：直接设置 selected/selectedContainer 后调用 LCSharedUtils。
/// 注意：这条路径不会走 LCAppModel.runApp，会跳过 LC 多任务模式与微珠的后台窗口管理。
+ (void)directLaunchApp:(YGMAppItem *)app completion:(void (^)(BOOL success, NSString *message))completion {
    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        if (completion) {
            completion(ok, msg);
        }
    };
    dispatch_async(dispatch_get_main_queue(), ^{
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        if (app.relativePath.length) {
            [ud setObject:app.relativePath forKey:@"selected"];
        }
        if (app.dataUUID.length) {
            [ud setObject:app.dataUUID forKey:@"selectedContainer"];
        }
        [ud synchronize];

        void (^doLaunch)(void) = ^{
            dispatch_async(dispatch_get_main_queue(), ^{
                id shared = NSClassFromString(@"LCSharedUtils");
                SEL sel = NSSelectorFromString(@"launchToGuestAppWithClassicMode:");
                if (!shared || ![shared respondsToSelector:sel]) {
                    YGMLog(@"启动失败：LCSharedUtils 不支持 launchToGuestAppWithClassicMode:");
                    finish(NO, @"当前 LiveContainer 版本不支持该启动方式");
                    return;
                }
                BOOL (*fn)(id, SEL, NSUInteger) = (void *)objc_msgSend;
                BOOL ok = fn((id)shared, sel, app.classicMode);
                YGMLog(@"直启 %@(%@) -> %@", app.name, app.bundleID, ok ? @"已发出" : @"失败");
                finish(ok, ok ? @"已发出启动请求" : @"LiveContainer 拒绝了启动请求");
            });
        };

        Class appInfoClass = NSClassFromString(@"LCAppInfo");
        LCAppInfo *info = appInfoClass ? [[appInfoClass alloc] initWithBundlePath:app.bundlePath] : nil;
        SEL signSel = NSSelectorFromString(@"patchExecAndSignIfNeedWithCompletionHandler:progressHandler:forceSign:");
        if (info && [info respondsToSelector:signSel]) {
            __block BOOL fired = NO;
            void (^done)(BOOL, NSString *) = ^(BOOL success, NSString *errorInfo) {
                if (fired) return;
                fired = YES;
                if (!success) {
                    YGMLog(@"签名未通过（%@），仍尝试启动", errorInfo ?: @"?");
                }
                doLaunch();
            };
            ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(info, signSel, done, ^(id progress) {}, NO);

            // 兜底：签名回调 20 秒没来也尝试启动
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!fired) {
                    fired = YES;
                    YGMLog(@"签名等待超时，直接尝试启动 %@", app.name);
                    doLaunch();
                }
            });
        } else {
            doLaunch();
        }
    });
}

+ (void)launchApp:(YGMAppItem *)app completion:(void (^)(BOOL success, NSString *message))completion {
    if (!app) {
        if (completion) completion(NO, @"无效的 App");
        return;
    }

    void (^finish)(BOOL, NSString *) = ^(BOOL ok, NSString *msg) {
        if (completion) {
            completion(ok, msg);
        }
    };

    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self launchApp:app completion:completion];
        });
        return;
    }

    if ([self openNativeLaunchURLForApp:app]) {
        finish(YES, nil);
        return;
    }
    [self directLaunchApp:app completion:completion];
}

@end