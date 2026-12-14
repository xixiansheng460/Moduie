#pragma once

#import "YSYDefines.h"

NS_ASSUME_NONNULL_BEGIN

/// 把 LiveContainer 生成的原始应用图标重新绘制成《有兽焉》风格的圆角卡片。
/// 输入原图必须保持原尺寸、原 scale；返回新的 UIImage（已缓存，可重复调用）。
FOUNDATION_EXPORT UIImage * _Nullable YSYIconCardCompose(UIImage * _Nullable src, BOOL darkIcon);

NS_ASSUME_NONNULL_END
