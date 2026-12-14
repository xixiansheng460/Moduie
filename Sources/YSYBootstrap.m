#import "YSYDefines.h"
#import "YSYConfig.h"
#import "YSYIconCard.h"

static IMP gOriginalIconIsDark = NULL;
static BOOL gHookInstalled = NO;

/// 替换 -[LCAppInfo iconIsDarkIcon:]，在返回图标前重新绘制成卡片样式。
static UIImage *YSYHookedIconIsDark(id self, SEL _cmd, BOOL isDark) {
    if (!gOriginalIconIsDark) {
        return nil;
    }
    UIImage *icon = ((UIImage *(*)(id, SEL, BOOL))gOriginalIconIsDark)(self, _cmd, isDark);
    if (!icon || !YSYConfigEnabled()) {
        return icon;
    }
    @autoreleasepool {
        return YSYIconCardCompose(icon, isDark);
    }
}

static BOOL YSYInstallHook(void) {
    if (gHookInstalled) {
        return YES;
    }

    Class appInfoClass = objc_getClass("LCAppInfo");
    if (!appInfoClass) {
        YSYLog(@"宿主里没有 LCAppInfo 类，模块跳过");
        return NO;
    }

    SEL selector = NSSelectorFromString(@"iconIsDarkIcon:");
    Method method = class_getInstanceMethod(appInfoClass, selector);
    if (!method) {
        YSYLog(@"LCAppInfo 上找不到 iconIsDarkIcon:，可能是未适配的 LiveContainer 版本");
        return NO;
    }

    gOriginalIconIsDark = method_getImplementation(method);
    method_setImplementation(method, (IMP)YSYHookedIconIsDark);
    gHookInstalled = YES;

    YSYLog(@"已挂载 LCAppInfo iconIsDarkIcon:（LC %@）| 预设=%ld 内边距=%.2f 圆角=%.2f 爪印=%d 配置=%@",
           [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"?",
           (long)YSYConfigPreset(),
           YSYConfigPaddingRatio(),
           YSYConfigRadiusRatio(),
           (int)YSYConfigPaw(),
           YSYConfigFilePath());
    return YES;
}

__attribute__((constructor)) static void YSYBootstrap(void) {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        BOOL isLiveContainerHost = [bundleID hasPrefix:@"com.kdt.livecontainer"];

        if (!isLiveContainerHost && !YSYConfigForce()) {
            // 被注入到普通 Guest App 时立刻退出，不做任何 Hook
            NSLog(@"%@ 非 LiveContainer 宿主（%@），跳过", YSY_LOG_PREFIX, bundleID);
            return;
        }

        YSYLog(@"加载到 %@ (%@)", NSBundle.mainBundle.bundlePath.lastPathComponent, bundleID);

        if (YSYInstallHook()) {
            return;
        }

        // 少数版本里类还没注册完，下一轮主线程再试一次
        dispatch_async(dispatch_get_main_queue(), ^{
            YSYInstallHook();
        });
    }
}
