#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface YGMAppItem : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *bundleID;
@property (nonatomic, copy) NSString *relativePath; // 相对 Applications 目录，写入 selected
@property (nonatomic, copy) NSString *bundlePath;   // .app 绝对路径
@property (nonatomic, copy) NSString *dataUUID;     // 写入 selectedContainer
@property (nonatomic, strong) UIImage *icon;
@property (nonatomic, assign) NSUInteger classicMode;
@end

@interface YGMAppScanner : NSObject
/// 扫描 LiveContainer 中已安装的 App（主目录 + App Group 共享目录）
+ (NSArray<YGMAppItem *> *)scanApps;
/// 先签名再启动；签名失败或超时也会尝试直接启动
+ (void)launchApp:(YGMAppItem *)app completion:(void (^)(BOOL success, NSString *message))completion;
@end