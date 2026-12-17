#pragma once

#import <UIKit/UIKit.h>

/// 协调器：查找 LiveContainer 主界面「我的应用」宿主并挂载主题宫格，同时管理小挂件与布局切换。
@interface YGMManager : NSObject

+ (instancetype)shared;

- (void)install;

- (BOOL)isNativeMode;
- (BOOL)isWidgetHidden;

- (void)setNativeMode:(BOOL)native;
- (void)toggleLayout;
- (void)setWidgetHidden:(BOOL)hidden;
- (void)toggleWidgetVisibility;
- (void)reloadApps;
- (void)refreshGridState;

@end

/// 取当前最顶层的可展示控制器（用于弹「启动失败」提示）
FOUNDATION_EXPORT UIViewController *YGMNewTopViewController(void);