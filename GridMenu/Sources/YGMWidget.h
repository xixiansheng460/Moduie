#pragma once

#import <UIKit/UIKit.h>

/// 小挂件：可拖动、可隐藏的圆形角色挂件（独立小窗口，未展开菜单时窗口只覆盖挂件本身，不拦截其他按钮）
@interface YGMWidget : NSObject
@property (nonatomic, strong, readonly) UIWindow *window;
@property (nonatomic, assign, readonly) CGFloat ballSize;
- (void)installInScene:(UIWindowScene *)scene;
- (void)setWidgetVisible:(BOOL)visible;
- (BOOL)isVisible;
- (void)tickSceneLayout;
- (UIEdgeInsets)screenSafeInsets;
- (void)collapseWindow;
- (void)persistCenter:(CGPoint)center sceneBounds:(CGRect)bounds;
@end