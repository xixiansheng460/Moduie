#pragma once

#import <UIKit/UIKit.h>

/// 有兽焉主题宫格：作为子控制器挂进 LiveContainer 的「我的应用」HostingController
@interface YGMGridViewController : UIViewController
/// 根据管理器状态刷新顶部按钮文案（原版/主题、挂件显隐）
- (void)refreshState;
/// 后台重新扫描已安装 App 并刷新列表
- (void)reloadApps;
@end