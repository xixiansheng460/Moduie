#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *YGMConfigFilePath(void);
FOUNDATION_EXPORT BOOL YGMConfigEnabled(void);
FOUNDATION_EXPORT BOOL YGMConfigForce(void);
FOUNDATION_EXPORT NSInteger YGMConfigColumns(void);          // 0=自动（iPad 横屏6/竖屏5；iPhone 取 conf.columns 默认3），2~6=手动固定
FOUNDATION_EXPORT BOOL YGMConfigSetColumns(NSInteger columns); // 传 0 恢复自动，2~6 固定每排数量
FOUNDATION_EXPORT NSInteger YGMConfigFileColumns(void);      // 配置文件里的 columns（2~5，手机自动时使用）
FOUNDATION_EXPORT CGFloat YGMConfigTileSize(void);      // 72 ~ 150 pt，默认 112
FOUNDATION_EXPORT BOOL YGMConfigShowName(void);         // 默认 YES
FOUNDATION_EXPORT CGFloat YGMConfigDim(void);           // 0 ~ 0.8，默认 0.35
FOUNDATION_EXPORT CGFloat YGMConfigBallSize(void);      // 46 ~ 84 pt，默认 60
FOUNDATION_EXPORT NSString *YGMConfigTitle(void);       // 默认 "有兽焉"

// 自定义背景：导入文件复制到 Documents/YSYGridMenu/background.<ext>
FOUNDATION_EXPORT NSString *YGMConfigBackgroundDir(void);
FOUNDATION_EXPORT NSString *YGMConfigBackgroundPath(void);   // 绝对路径；没有/文件丢失返回 nil
FOUNDATION_EXPORT NSString *YGMConfigBackgroundKind(void);   // @"image" / @"gif" / @"video" / nil
FOUNDATION_EXPORT BOOL YGMConfigHasBackground(void);
FOUNDATION_EXPORT void YGMConfigSetBackgroundWithPath:(NSString *)path kind:(NSString *)kind;
FOUNDATION_EXPORT void YGMConfigClearBackground(void);
FOUNDATION_EXPORT CGFloat YGMConfigBackgroundScrim(void);    // 0 ~ 0.8，默认 0.35
FOUNDATION_EXPORT void YGMConfigSetBackgroundScrim(CGFloat scrim);