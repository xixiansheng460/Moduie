#pragma once

#import <UIKit/UIKit.h>

/// 宫格自定义背景：静态图片 / GIF 动图 / 静音循环视频，顶层带宣纸蒙版
@interface YGMBackgroundView : UIView

/// 加载背景（path 为本地文件绝对路径；kind: image / gif / video）。会先清理旧内容。
- (BOOL)loadBackgroundAtPath:(NSString *)path kind:(NSString *)kind;
/// 停止播放并释放当前图片/视频
- (void)teardown;

/// 宣纸蒙版透明度 0 ~ 0.8
@property (nonatomic, assign) CGFloat scrimAlpha;
/// 是否允许播放（切回原版布局 / 宫格隐藏时传 NO 暂停视频）
@property (nonatomic, assign) BOOL playbackActive;
- (void)setPlaybackActive:(BOOL)active;

@end