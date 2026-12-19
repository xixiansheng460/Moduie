#pragma once

#import <UIKit/UIKit.h>
#import "YGMAppScanner.h"

@interface YGMTileCell : UICollectionViewCell
@property (nonatomic, strong, readonly) YGMAppItem *appItem;
- (void)configureWithApp:(YGMAppItem *)app characterIndex:(NSUInteger)charIndex showName:(BOOL)showName;
/// 挂上系统长按菜单交互（复用同一个 UIContextMenuInteraction）
- (void)attachContextMenuDelegate:(id<UIContextMenuInteractionDelegate>)delegate;
@end