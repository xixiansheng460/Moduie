#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *YGMConfigFilePath(void);
FOUNDATION_EXPORT BOOL YGMConfigEnabled(void);
FOUNDATION_EXPORT BOOL YGMConfigForce(void);
FOUNDATION_EXPORT NSInteger YGMConfigColumns(void);     // 2 ~ 5，默认 3（设置面板可改并持久化到 NSUserDefaults）
FOUNDATION_EXPORT BOOL YGMConfigSetColumns(NSInteger columns); // 保存每排数量，2 ~ 5
FOUNDATION_EXPORT CGFloat YGMConfigTileSize(void);      // 72 ~ 150 pt，默认 112
FOUNDATION_EXPORT BOOL YGMConfigShowName(void);         // 默认 YES
FOUNDATION_EXPORT CGFloat YGMConfigDim(void);           // 0 ~ 0.8，默认 0.35
FOUNDATION_EXPORT CGFloat YGMConfigBallSize(void);      // 46 ~ 84 pt，默认 60
FOUNDATION_EXPORT NSString *YGMConfigTitle(void);       // 默认 "有兽焉"