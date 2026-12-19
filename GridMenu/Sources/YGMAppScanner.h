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
@property (nonatomic, assign) BOOL isShared;
@property (nonatomic, assign) NSInteger multitaskSpecified; // 0=默认 1=否 2=是
@property (nonatomic, strong) NSArray<NSDictionary *> *containers; // 每项 folderName / name
@property (nonatomic, copy) NSString *selectedContainer; // 菜单里选中的数据容器 folderName
@end

@interface YGMAppScanner : NSObject
/// 扫描 LiveContainer 中已安装的 App（主目录 + App Group 共享目录）
+ (NSArray<YGMAppItem *> *)scanApps;
/// 先签名再启动；签名失败或超时也会尝试直接启动（默认走 LC 原生 deep link）
+ (void)launchApp:(YGMAppItem *)app completion:(void (^)(BOOL success, NSString *message))completion;
/// 显式指定是否以多任务启动：nil=走原生 deep link 默认逻辑；@YES=强制多任务；@NO=强制普通启动
+ (void)launchApp:(YGMAppItem *)app multitaskOverride:(NSNumber *)multitask completion:(void (^)(BOOL success, NSString *message))completion;
/// 生成 LC 风格的包裹图标（style: -1 原始 / 0 浅色 / 1 深色）
+ (UIImage *)wrappedIconForApp:(YGMAppItem *)app style:(NSInteger)style;
/// 生成该 App 的 native deep link 启动链接
+ (NSURL *)launchURLForApp:(YGMAppItem *)app;
@end