#pragma once

#import "YSYDefines.h"

FOUNDATION_EXPORT BOOL YSYConfigEnabled(void);
FOUNDATION_EXPORT BOOL YSYConfigForce(void);
FOUNDATION_EXPORT BOOL YSYConfigPaw(void);
/// -1 = follow system appearance, 0 = 宣纸, 1 = 墨夜, 2 = 绒雾
FOUNDATION_EXPORT NSInteger YSYConfigPreset(void);
FOUNDATION_EXPORT CGFloat YSYConfigPaddingRatio(void);
FOUNDATION_EXPORT CGFloat YSYConfigRadiusRatio(void);
FOUNDATION_EXPORT NSString *YSYConfigFilePath(void);
