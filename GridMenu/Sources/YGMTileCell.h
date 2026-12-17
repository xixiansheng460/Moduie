#pragma once

#import <UIKit/UIKit.h>
#import "YGMAppScanner.h"

@interface YGMTileCell : UICollectionViewCell
- (void)configureWithApp:(YGMAppItem *)app characterIndex:(NSUInteger)charIndex showName:(BOOL)showName;
@end