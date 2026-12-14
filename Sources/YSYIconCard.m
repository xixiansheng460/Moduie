#import "YSYIconCard.h"
#import "YSYConfig.h"

static NSCache<NSString *, UIImage *> *gCache;

static UIColor *YSYHexColor(unsigned int hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                            green:((hex >> 8) & 0xFF) / 255.0
                             blue:(hex & 0xFF) / 255.0
                            alpha:alpha];
}

static NSInteger YSYResolvedPreset(BOOL dark) {
    NSInteger preset = YSYConfigPreset();
    if (preset < 0) {
        return dark ? 1 : 0;
    }
    return preset;
}

static void YSYResolvePaint(NSInteger preset, BOOL dark,
                            UIColor **card, UIColor **border, UIColor **paw, UIColor **shadow) {
    switch (preset) {
        case 1: // 墨夜：深墨底 + 鎏金描边
            *card = YSYHexColor(0x2A2118, 1.0);
            *border = YSYHexColor(0xC9A24B, 0.55);
            *paw = YSYHexColor(0xC9A24B, 0.22);
            *shadow = YSYHexColor(0x000000, 0.45);
            break;
        case 2: // 绒雾：淡紫灰
            if (dark) {
                *card = YSYHexColor(0x241F2B, 1.0);
                *border = YSYHexColor(0x9A88B8, 0.45);
                *paw = YSYHexColor(0xA79BC0, 0.22);
                *shadow = YSYHexColor(0x000000, 0.45);
            } else {
                *card = YSYHexColor(0xF1ECF6, 1.0);
                *border = YSYHexColor(0x8E7AA8, 0.45);
                *paw = YSYHexColor(0x8E7AA8, 0.22);
                *shadow = YSYHexColor(0x4A3D5C, 0.16);
            }
            break;
        default: // 宣纸：米黄底 + 朱红细边（默认）
            if (dark) {
                *card = YSYHexColor(0x241E18, 1.0);
                *border = YSYHexColor(0xD2695A, 0.42);
                *paw = YSYHexColor(0xC9A24B, 0.22);
                *shadow = YSYHexColor(0x000000, 0.45);
            } else {
                *card = YSYHexColor(0xFBF3E4, 1.0);
                *border = YSYHexColor(0xC0392B, 0.42);
                *paw = YSYHexColor(0xC08A3E, 0.22);
                *shadow = YSYHexColor(0x6B4A2A, 0.18);
            }
            break;
    }
}

/// 在矩形内画一枚四趾爪印（有兽焉的“兽”味标记）。
static void YSYDrawPaw(CGContextRef ctx, CGRect box, UIColor *color) {
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, color.CGColor);

    CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMinX(box) + box.size.width * 0.12,
                                               CGRectGetMinY(box) + box.size.height * 0.44,
                                               box.size.width * 0.76,
                                               box.size.height * 0.56));

    CGFloat toeRadius = box.size.width * 0.145;
    CGFloat toeCenters[4][2] = {{0.14, 0.28}, {0.38, 0.12}, {0.66, 0.12}, {0.88, 0.30}};
    for (int i = 0; i < 4; i++) {
        CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMinX(box) + box.size.width * toeCenters[i][0] - toeRadius,
                                                   CGRectGetMinY(box) + box.size.height * toeCenters[i][1] - toeRadius,
                                                   toeRadius * 2.0,
                                                   toeRadius * 2.0));
    }
    CGContextRestoreGState(ctx);
}

UIImage *YSYIconCardCompose(UIImage *src, BOOL darkIcon) {
    if (!src) {
        return src;
    }

    CGSize size = src.size;
    if (size.width < 20.0 || size.height < 20.0) {
        return src;
    }

    CGFloat scale = src.scale > 0.0 ? src.scale : UIScreen.mainScreen.scale;
    NSInteger preset = YSYResolvedPreset(darkIcon);
    CGFloat paddingRatio = YSYConfigPaddingRatio();
    CGFloat radiusRatio = YSYConfigRadiusRatio();

    NSString *key = [NSString stringWithFormat:@"%p|%.1fx%.1f|%.2f|%ld|%d|%.2f|%.2f",
                     src, size.width, size.height, scale, (long)preset, (int)darkIcon, paddingRatio, radiusRatio];

    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gCache = [[NSCache alloc] init];
        gCache.countLimit = 240;
    });

    UIImage *cached = [gCache objectForKey:key];
    if (cached) {
        return cached;
    }

    UIColor *cardColor = nil, *borderColor = nil, *pawColor = nil, *shadowColor = nil;
    YSYResolvePaint(preset, darkIcon, &cardColor, &borderColor, &pawColor, &shadowColor);
    BOOL drawPaw = YSYConfigPaw();

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = scale;
    format.opaque = NO;
    format.prefersExtendedRange = NO;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];

    UIImage *result = [renderer imageWithActions:^(UIGraphicsImageRendererContext *renderContext) {
        CGContextRef ctx = renderContext.CGContext;
        CGFloat unit = MIN(size.width, size.height);

        // 阴影需要预留空间，否则会被位图边界裁掉
        CGFloat shadowInset = unit * 0.070;
        CGRect card = CGRectInset(CGRectMake(0.0, 0.0, size.width, size.height), shadowInset, shadowInset);
        CGFloat radius = card.size.width * radiusRatio;
        UIBezierPath *cardPath = [UIBezierPath bezierPathWithRoundedRect:card cornerRadius:radius];

        // 1. 卡片底色 + 柔和投影
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx,
                                    CGSizeMake(0.0, unit * 0.030),
                                    unit * 0.070,
                                    shadowColor.CGColor);
        [cardColor setFill];
        [cardPath fill];
        CGContextRestoreGState(ctx);

        // 2. 图标本体（内缩 padding，做圆角裁切）
        CGRect inner = CGRectInset(card, card.size.width * paddingRatio, card.size.width * paddingRatio);
        CGFloat innerRadius = radius * 0.62;
        UIBezierPath *iconPath = [UIBezierPath bezierPathWithRoundedRect:inner cornerRadius:innerRadius];

        CGContextSaveGState(ctx);
        [iconPath addClip];
        CGSize imageSize = src.size;
        CGFloat factor = MAX(inner.size.width / imageSize.width, inner.size.height / imageSize.height);
        CGRect target = CGRectMake(CGRectGetMidX(inner) - imageSize.width * factor * 0.5,
                                   CGRectGetMidY(inner) - imageSize.height * factor * 0.5,
                                   imageSize.width * factor,
                                   imageSize.height * factor);
        [src drawInRect:target];
        CGContextRestoreGState(ctx);

        // 3. 爪印水印（贴在图标右下角，低透明度）
        if (drawPaw) {
            CGFloat pawSide = unit * 0.085;
            CGRect pawBox = CGRectMake(CGRectGetMaxX(inner) - pawSide * 1.18,
                                       CGRectGetMaxY(inner) - pawSide * 1.18,
                                       pawSide, pawSide);
            YSYDrawPaw(ctx, pawBox, pawColor);
        }

        // 4. 图标与卡片之间的一道细白高光，做出“纸边”层次
        UIBezierPath *rim = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(inner, 0.5 / scale, 0.5 / scale)
                                                     cornerRadius:innerRadius];
        rim.lineWidth = 1.0 / scale;
        [[UIColor colorWithWhite:1.0 alpha:0.42] setStroke];
        [rim stroke];

        // 5. 卡片外描边
        cardPath.lineWidth = MAX(1.0 / scale, unit * 0.004);
        [borderColor setStroke];
        [cardPath stroke];
    }];

    if (result) {
        [gCache setObject:result forKey:key];
    }
    return result ?: src;
}
