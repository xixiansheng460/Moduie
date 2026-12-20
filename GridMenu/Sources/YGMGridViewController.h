#pragma once

#import <UIKit/UIKit.h>

/// 有兽焉主题宫格：作为子控制器挂进 LiveContainer 的「我的应用」HostingController
@interface YGMGridViewController : UIViewController
/// 原生搜索框在本控制器视图坐标系里的上下沿（来自 LC 原生搜索框；找不到时为 0）
@property (nonatomic, assign) CGFloat nativeSearchTop;
@property (nonatomic, assign) CGFloat nativeSearchBottom;

/// 根据管理器状态刷新顶部文案（原版/主题、挂件显隐）
- (void)refreshState;
/// 后台重新扫描已安装 App 并刷新列表
- (void)reloadApps;
/// 接收 LC 原生搜索框的搜索词，按名称 / bundle id 过滤宫格
- (void)setSearchQuery:(NSString *)query;
- (NSString *)searchQuery;
/// 是否检测到可见的原生搜索框（NO 时显示宫格自带搜索条兜底）
- (void)setHasNativeSearch:(BOOL)available;
/// 切回原版布局 / 切回主题宫格时暂停或恢复背景视频
- (void)setBackgroundPlaybackActive:(BOOL)active;
/// 重新读取并加载自定义背景配置
- (void)refreshBackground;
@end