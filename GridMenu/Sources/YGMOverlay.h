#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface YGMOverlayController : NSObject
+ (instancetype)shared;
- (void)install;
@end