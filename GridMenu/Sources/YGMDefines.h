#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

#define YGM_LOG_PREFIX @"[YSYGridMenu]"
#define YGM_VERSION @"0.0.4"

#define YGM_MIN_IOS 15.0

FOUNDATION_EXPORT void YGMLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

static inline UIColor *YGMHexColor(unsigned int hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                            green:((hex >> 8) & 0xFF) / 255.0
                             blue:(hex & 0xFF) / 255.0
                            alpha:alpha];
}

// ---------------------------------------------------------------------------
// App 图标槽位：相对角色图的归一化坐标（0~1）
// 来源：皮皮批注图 IMG_6846.PNG（2048x2048）红框内沿
//   x: 1296..1941 / 2048, y: 1039..1683 / 2048
// 去图标版素材与批注图构图完全一致（整图等比缩放），7 个角色共用该槽位。
// ---------------------------------------------------------------------------
#define kYGMSlotX 0.6328125
#define kYGMSlotY 0.5073242
#define kYGMSlotW 0.3154297
#define kYGMSlotH 0.3149414
#define kYGMSlotCornerRatio 0.225

// 配色（沿用宣纸 / 墨夜）
#define kYGMPaperBG     0xFBF3E4
#define kYGMPaperBorder 0xC0392B
#define kYGMPaperText   0x5E4636
#define kYGMPaperSub    0x8A7666
#define kYGMGold        0xC9A24B