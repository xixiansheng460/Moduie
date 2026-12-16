#import "YGMAssets.h"
#import "YGMDefines.h"

#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <mach-o/loader.h>

// 资源包格式（小端）：
//   magic   "YSYGRID1" (8 bytes)
//   count   uint32
//   entries count 条:
//       nameLen   uint32
//       name      nameLen bytes (UTF-8)
//       offset    uint32 (从资源包开头算)
//       length    uint32
//       width     uint32 (像素)
//       height    uint32 (像素)
//   data...

static const uint8_t *gPack = NULL;
static size_t gPackSize = 0;
static NSArray<NSDictionary *> *gManifest = nil;
static NSCache<NSNumber *, UIImage *> *gImageCache = nil;

static uint32_t YGMReadU32(const uint8_t *p) {
    uint32_t v = 0;
    memcpy(&v, p, sizeof(v));
    return v;
}

static void YGMLoadPack(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gManifest = @[];
        gImageCache = [[NSCache alloc] init];
        gImageCache.countLimit = 12;

        Dl_info info;
        if (!dladdr((const void *)&YGMLoadPack, &info) || !info.dli_fbase) {
            YGMLog(@"素材包定位失败（dladdr）");
            return;
        }

        unsigned long size = 0;
        const struct section_64 *sec = getsectiondata_64((const struct mach_header_64 *)info.dli_fbase,
                                                         "__DATA", "__ysy_assets", &size);
        if (!sec || size == 0) {
            YGMLog(@"dylib 中未找到 __DATA,__ysy_assets 段");
            return;
        }

        const uint8_t *pack = (const uint8_t *)info.dli_fbase + sec->offset;
        if (size < 12 || memcmp(pack, "YSYGRID1", 8) != 0) {
            YGMLog(@"素材包格式不正确");
            return;
        }

        uint32_t count = YGMReadU32(pack + 8);
        NSMutableArray<NSDictionary *> *list = [NSMutableArray arrayWithCapacity:count];
        size_t cursor = 12;
        for (uint32_t i = 0; i < count; i++) {
            if (cursor + 4 > size) break;
            uint32_t nameLen = YGMReadU32(pack + cursor);
            cursor += 4;
            if (nameLen == 0 || nameLen > 256 || cursor + nameLen + 16 > size) break;

            NSString *name = [[NSString alloc] initWithBytes:pack + cursor length:nameLen encoding:NSUTF8StringEncoding] ?: @"";
            cursor += nameLen;

            uint32_t offset = YGMReadU32(pack + cursor + 0);
            uint32_t length = YGMReadU32(pack + cursor + 4);
            uint32_t width  = YGMReadU32(pack + cursor + 8);
            uint32_t height = YGMReadU32(pack + cursor + 12);
            cursor += 16;

            if (offset > size || length > size - offset) continue;

            [list addObject:@{
                @"name": name,
                @"offset": @(offset),
                @"length": @(length),
                @"width": @(width),
                @"height": @(height),
            }];
        }

        gPack = pack;
        gPackSize = size;
        gManifest = list.copy;
        YGMLog(@"素材包已加载：%lu 张，共 %.1f KB", (unsigned long)gManifest.count, size / 1024.0);
    });
}

NSUInteger YGMAssetCount(void) {
    YGMLoadPack();
    return gManifest.count;
}

NSString *YGMAssetName(NSUInteger index) {
    YGMLoadPack();
    if (index >= gManifest.count) {
        return @"";
    }
    return gManifest[index][@"name"];
}

UIImage *YGMAssetImage(NSUInteger index) {
    YGMLoadPack();
    if (gPack == NULL || gPackSize == 0 || index >= gManifest.count) {
        return nil;
    }

    NSDictionary *entry = gManifest[index];
    NSNumber *key = @(index);
    UIImage *cached = [gImageCache objectForKey:key];
    if (cached) {
        return cached;
    }

    uint32_t offset = [entry[@"offset"] unsignedIntValue];
    uint32_t length = [entry[@"length"] unsignedIntValue];
    NSData *data = [NSData dataWithBytes:(gPack + offset) length:length];
    UIImage *image = [[UIImage alloc] initWithData:data scale:1.0];
    if (image) {
        [gImageCache setObject:image forKey:key];
    } else {
        YGMLog(@"素材解码失败 #%lu (%@)", (unsigned long)index, entry[@"name"]);
    }
    return image;
}