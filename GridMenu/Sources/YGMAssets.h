#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// 内嵌角色素材（由 build.sh 通过 -sectcreate __DATA __ysy_assets 打进 dylib）
FOUNDATION_EXPORT NSUInteger YGMAssetCount(void);
FOUNDATION_EXPORT NSString *YGMAssetName(NSUInteger index);
FOUNDATION_EXPORT UIImage *YGMAssetImage(NSUInteger index);