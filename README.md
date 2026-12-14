# YSYIconCard — 有兽焉 · 图标卡片模块

给 **LiveContainer** 的应用图标套一层《有兽焉》味道的圆角卡片：米黄宣纸底、朱红细边、柔和投影；深色模式自动切成墨底金边。右下角的爪印水印默认关闭，需要时一个开关打开。

![效果预览](docs/preview.png)

- 纯 ObjC dylib，无第三方依赖，不注入 Guest App，不改 IPA / Bundle ID / JIT / 容器数据。
- 全图形程序化绘制，零外部素材，dylib 体积很小。
- 三套预设 + 可编辑配置文件。

## 效果

| 预设 | 底色 | 描边 | 适用 |
| --- | --- | --- | --- |
| 宣纸（默认，浅色） | `#FBF3E4` | 朱红 `#C0392B` 42% | 日常浅色 |
| 墨夜（默认，深色） | `#2A2118` | 鎏金 `#C9A24B` 55% | 深色 / 夜间 |
| 绒雾 | `#F1ECF6` | 淡紫 `#8E7AA8` 45% | 想要低饱和 |

卡片结构：外圈 7% 留白容纳投影 → 卡片圆角 30% → 内缩 10% 裁圆角图标 → 细白高光 + 爪印水印。所有比例都写在配置里，可调。

## 实现方式

在 LiveContainer 3.8 的源码里，列表行的图标是 `LCAppBannerView` 中一个 60×60 的 `UIImageView`，图像来自 `-[LCAppInfo iconIsDarkIcon:]`。所以模块只做两件事：

1. `__attribute__((constructor))` 里按宿主 Bundle ID（`com.kdt.livecontainer`）做门禁，注入到 Guest App 时立刻退出；
2. swizzle `-[LCAppInfo iconIsDarkIcon:]`，拿到原图标后用 `UIGraphicsImageRenderer` 重绘成卡片，按「指针+尺寸+scale+预设」缓存。

好处是跟着 LC 的取图入口走，不依赖 UICollectionView / SwiftUI 的具体布局，也不碰磁盘上的 `LCAppIconLight.png` 缓存。

## 构建

```bash
bash build.sh        # 本地 macOS + Xcode
```

GitHub Actions 已配好（`.github/workflows/build.yml`），push 到 `main` 或手动触发即产出 `out/YSYIconCard.dylib`、`YSYIconCard.zip` 和 `SHA256SUMS.txt`。

## 安装

见 [docs/INSTALL_CN.md](docs/INSTALL_CN.md)。要点：Tweaks 全局目录导入 → 条目 ≥2 → 用证书重签 → 开发者设置里打开 **Load Tweaks to LiveContainer Itself** → 重启 LC。

## 已知边界

- **只验证到编译**：本仓库通过 GitHub Actions 的 iPhoneOS SDK 实际编译、`lipo`/`otool` 校验与签名，但**尚未在真机上跑过**，首次安装请以 `Library/Logs/YSYIconCard.log` 为准。
- 依赖 `LCAppInfo iconIsDarkIcon:` 这个入口，LC 若改名需要同步适配；找不到时模块会安静退出并写日志，不会崩。
- LC 会用图标主色给列表行染底，卡片底色会影响取色结果，行背景可能偏暖。调 `padding` 可缓解。
- 图标 60pt 时卡片细节有限，爪印很淡，属预期。

## 关于 IP

《有兽焉》版权归非人哉工作室 / 靴下猫腰子所有。本模块是粉丝向的私人美化，画面全部由代码程序化绘制，未使用任何官方素材，请勿商用或再分发素材。

MIT License
