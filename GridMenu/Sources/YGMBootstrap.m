#import "YGMDefines.h"
#import "YGMConfig.h"
#import "YGMAssets.h"
#import "YGMManager.h"

__attribute__((constructor)) static void YGMBootstrap(void) {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
        BOOL isLiveContainerHost = [bundleID hasPrefix:@"com.kdt.livecontainer"];

        if (!isLiveContainerHost && !YGMConfigForce()) {
            // 被注入到普通 Guest App 时立刻退出，不做任何操作
            NSLog(@"%@ 非 LiveContainer 宿主（%@），跳过", YGM_LOG_PREFIX, bundleID);
            return;
        }

        if (!YGMConfigEnabled()) {
            YGMLog(@"配置 enabled=0，主题宫格模块已关闭");
            return;
        }

        YGMLog(@"YSYGridMenu %@ 加载到 %@ (%@) | 角色素材=%lu 张 | 列数=%ld 格子上限=%.0fpt 挂件=%.0fpt | 槽位 x=%.4f y=%.4f w=%.4f h=%.4f | 配置=%@",
               YGM_VERSION,
               NSBundle.mainBundle.bundlePath.lastPathComponent,
               bundleID,
               (unsigned long)YGMAssetCount(),
               (long)YGMConfigColumns(),
               YGMConfigTileSize(),
               YGMConfigBallSize(),
               (double)kYGMSlotX, (double)kYGMSlotY, (double)kYGMSlotW, (double)kYGMSlotH,
               YGMConfigFilePath());

        [[YGMManager shared] install];
    }
}