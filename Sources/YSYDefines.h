#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#ifndef YSY_LOG_PREFIX
#define YSY_LOG_PREFIX @"[YSYIconCard]"
#endif

FOUNDATION_EXPORT void YSYLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
