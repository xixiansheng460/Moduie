#import "YGMConfig.h"

static NSString *const kYGMConfTemplate =
@"# YSYGridMenu 配置文件（有兽焉主题宫格 + 小挂件）\n"
@"# 修改后重启 LiveContainer 生效。\n"
@"# enabled   1 开启 / 0 关闭\n"
@"# columns   手机自动布局时的每排数量（2 ~ 5）；iPad 自动为横屏 6 个 / 竖屏 5 个，可在宫格「设置」手动覆盖\n"
@"# tileSize  格子上限边长（pt，72 ~ 150；实际按屏宽自动铺满）\n"
@"# showName  1 显示 App 名称 / 0 隐藏\n"
@"# dim       小挂件菜单展开时背景遮罩深浅（0 ~ 0.8）\n"
@"# ballSize  小挂件直径（pt，46 ~ 84）\n"
@"# title     宫格标题\n"
@"enabled=1\n"
@"columns=3\n"
@"tileSize=112\n"
@"showName=1\n"
@"dim=0.35\n"
@"ballSize=60\n"
@"title=有兽焉\n";

static NSDictionary<NSString *, NSString *> *gConf;
static NSString *gConfPath;

NSString *YGMConfigFilePath(void) {
    return gConfPath;
}

static void YGMEnsureConfLoaded(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *docs = [[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
        if (!docs) {
            docs = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        }
        gConfPath = [[docs URLByAppendingPathComponent:@"YSYGridMenu.conf"] path];

        if (![fm fileExistsAtPath:gConfPath]) {
            [kYGMConfTemplate writeToFile:gConfPath atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        }

        NSString *raw = [NSString stringWithContentsOfFile:gConfPath encoding:NSUTF8StringEncoding error:NULL];
        NSMutableDictionary<NSString *, NSString *> *parsed = [NSMutableDictionary dictionary];
        for (NSString *line in [raw componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (trimmed.length == 0 || [trimmed hasPrefix:@"#"]) {
                continue;
            }
            NSRange eq = [trimmed rangeOfString:@"="];
            if (eq.location == NSNotFound) {
                continue;
            }
            NSString *key = [[trimmed substringToIndex:eq.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].lowercaseString;
            NSString *value = [[trimmed substringFromIndex:eq.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (key.length && value.length) {
                parsed[key] = value;
            }
        }
        gConf = parsed.copy;
    });
}

static NSString *YGMConfValue(NSString *key) {
    YGMEnsureConfLoaded();
    return gConf[key.lowercaseString];
}

static BOOL YGMConfBool(NSString *key, BOOL fallback) {
    NSString *value = YGMConfValue(key);
    if (!value) {
        return fallback;
    }
    return value.intValue != 0;
}

static CGFloat YGMConfDouble(NSString *key, CGFloat fallback, CGFloat minValue, CGFloat maxValue) {
    NSString *value = YGMConfValue(key);
    if (!value) {
        return fallback;
    }
    CGFloat parsed = value.doubleValue;
    if (parsed < minValue || parsed > maxValue) {
        return fallback;
    }
    return parsed;
}

BOOL YGMConfigEnabled(void) {
    return YGMConfBool(@"enabled", YES);
}

BOOL YGMConfigForce(void) {
    return YGMConfBool(@"force", NO);
}

static NSString *const kYGMColumnsDefaultsKey = @"YSYGridMenu.columns";

NSInteger YGMConfigFileColumns(void) {
    NSString *value = YGMConfValue(@"columns");
    if (!value) {
        return 3;
    }
    NSInteger parsed = value.integerValue;
    if (parsed < 2 || parsed > 5) {
        return 3;
    }
    return parsed;
}

NSInteger YGMConfigColumns(void) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:kYGMColumnsDefaultsKey] != nil) {
        NSInteger override = [ud integerForKey:kYGMColumnsDefaultsKey];
        if (override >= 2 && override <= 6) {
            return override;
        }
    }
    return 0; // 自动
}

BOOL YGMConfigSetColumns(NSInteger columns) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (columns == 0) {
        [ud removeObjectForKey:kYGMColumnsDefaultsKey];
        return YES;
    }
    if (columns < 2 || columns > 6) {
        return NO;
    }
    [ud setInteger:columns forKey:kYGMColumnsDefaultsKey];
    return YES;
}

CGFloat YGMConfigTileSize(void) {
    return YGMConfDouble(@"tilesize", 112.0, 72.0, 150.0);
}

BOOL YGMConfigShowName(void) {
    return YGMConfBool(@"showname", YES);
}

CGFloat YGMConfigDim(void) {
    return YGMConfDouble(@"dim", 0.35, 0.0, 0.8);
}

CGFloat YGMConfigBallSize(void) {
    return YGMConfDouble(@"ballsize", 60.0, 46.0, 84.0);
}

NSString *YGMConfigTitle(void) {
    NSString *value = YGMConfValue(@"title");
    return value.length ? value : @"有兽焉";
}