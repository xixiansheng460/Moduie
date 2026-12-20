#pragma once

#import <UIKit/UIKit.h>

@class YGMSettingsSheetViewController;

@protocol YGMSettingsSheetDelegate <NSObject>
@optional
/// 每排数量改变（0=自动，3~6 固定），宫格据此重排
- (void)settingsSheetDidSelectColumns:(YGMSettingsSheetViewController *)sheet mode:(NSInteger)mode;
/// 用户在文件选择器里选了图片 / GIF / 视频
- (void)settingsSheetDidPickBackgroundURL:(YGMSettingsSheetViewController *)sheet url:(NSURL *)url;
/// 点「恢复宣纸背景」
- (void)settingsSheetDidRequestClearBackground:(YGMSettingsSheetViewController *)sheet;
/// 拖动背景蒙版滑杆
- (void)settingsSheet:(YGMSettingsSheetViewController *)sheet didChangeBackgroundScrim:(CGFloat)scrim;
@end

/// 有兽焉设置面板：从屏幕底部滑出的自定义底部弹层（宣纸 + 金边 + 抓手，可下拉 / 点遮罩关闭）
@interface YGMSettingsSheetViewController : UIViewController
@property (nonatomic, weak) id<YGMSettingsSheetDelegate> delegate;
/// 背景导入 / 清除 / 旋转后刷新按钮文字、勾选与显示状态
- (void)refreshFromState;
@end