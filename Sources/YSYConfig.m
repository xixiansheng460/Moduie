#import "YSYConfig.h"

static NSString *const kYSYConfTemplate =
@"# YSYIconCard 配置文件（有兽焉图标卡片）\n"
@"# 修改后重启 LiveContainer 生效。\n"
@"# enabled  1 开启 / 0 关闭\n"
@"# preset   -1 跟随系统 / 0 宣纸 / 1 墨夜 / 2 绒雾\n"
@"# paw      1 显示爪印水印 / 0 不显示\n"
@"# padding  卡片内边距比例（0.04 ~ 0.20）\n"
@"# radius   卡片圆角比例（0.20 ~ 0.42）\n"
@"enabled=1\n"
@"preset=-1\n"
@"paw=1\n"
@"padding=0.10\n"
@"radius=0.30\n";

static NSDictionary<NSString *, NSString *> *gConf;
static NSString *gConfPath;

NSString *YSYConfigFilePath(void) {
    return gConfPath;
}

static void YSYEnsureConfLoaded(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *docs = [[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] firstObject];
        if (!docs) {
            docs = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        }
        gConfPath = [[docs URLByAppendingPathComponent:@"YSYIconCard.conf"] path];

        if (![fm fileExistsAtPath:gConfPath]) {
            [kYSYConfTemplate writeToFile:gConfPath atomically:YES encoding:NSUTF8StringEncoding error:NULL];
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

static NSString *YSYConfValue(NSString *key) {
    YSYEnsureConfLoaded();
    return gConf[key.lowercaseString];
}

static BOOL YSYConfBool(NSString *key, BOOL fallback) {
    NSString *value = YSYConfValue(key);
    if (!value) {
        return fallback;
    }
    return value.intValue != 0;
}

static CGFloat YSYConfDouble(NSString *key, CGFloat fallback, CGFloat minValue, CGFloat maxValue) {
    NSString *value = YSYConfValue(key);
    if (!value) {
        return fallback;
    }
    CGFloat parsed = value.doubleValue;
    if (parsed < minValue || parsed > maxValue) {
        return fallback;
    }
    return parsed;
}

BOOL YSYConfigEnabled(void) {
    return YSYConfBool(@"enabled", YES);
}

BOOL YSYConfigForce(void) {
    return YSYConfBool(@"force", NO);
}

BOOL YSYConfigPaw(void) {
    return YSYConfBool(@"paw", YES);
}

NSInteger YSYConfigPreset(void) {
    NSString *value = YSYConfValue(@"preset");
    if (!value) {
        return -1;
    }
    NSInteger parsed = value.integerValue;
    if (parsed < -1 || parsed > 2) {
        return -1;
    }
    return parsed;
}

CGFloat YSYConfigPaddingRatio(void) {
    return YSYConfDouble(@"padding", 0.10, 0.04, 0.20);
}

CGFloat YSYConfigRadiusRatio(void) {
    return YSYConfDouble(@"radius", 0.30, 0.20, 0.42);
}
