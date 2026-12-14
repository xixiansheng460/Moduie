# 安装与排错

## 环境要求

- LiveContainer **3.8.0 及以上**（需要 `LCLoadTweaksToSelf` 与 `LCAppInfo iconIsDarkIcon:`）
- iOS / iPadOS 15.0 及以上，真机 arm64
- 已在 LiveContainer 内导入可用证书（用于重签 dylib）

## 一、导入并重签

1. 打开 LiveContainer，切到 **Tweaks** 标签页。
2. 停在**全局根目录**（不要进入某个 App 的子文件夹）。
3. 点右上角 **+** / Import Tweak，选择 `YSYIconCard.dylib`。
4. **关键一步**：全局 Tweaks 目录条目数必须 ≥ 2。TweakLoader 在条目 ≤ 1 时会整体跳过加载，此时模块不会有任何效果。目录里只有这一个文件时，新建一个空文件夹（如 `keepalive`）即可。
5. 点 Tweaks 页的**签名**按钮，用当前证书重签 `YSYIconCard.dylib`。没重签的 dylib 会被系统拒绝加载，表现为“什么都没发生”。

## 二、打开向自身加载插件

1. Settings 页滚到底部，**连续点击版本号 5 次**，出现 Developer Settings。
2. 打开 **Load Tweaks to LiveContainer Itself**。
3. 从后台**彻底划掉** LiveContainer，重新打开。

## 三、验证是否生效

- App 列表的图标外面出现米黄色圆角卡片（深色模式是墨底金边）。
- 看日志 `Library/Logs/YSYIconCard.log`，正常应该是：

```
加载到 LiveContainer.app (com.kdt.livecontainer)
已挂载 LCAppInfo iconIsDarkIcon:（LC 3.8.0）| 预设=-1 ...
```

如果只有第一行没有第二行，说明 `LCAppInfo` 或 `iconIsDarkIcon:` 没找到——通常是 LC 版本太新/太旧，需要按新版本的方法名适配。

## 四、常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 完全没变化 | 全局 Tweaks 只有 1 个条目 | 放一个占位文件，条目 ≥2 |
| 完全没变化 | 没开启 Load Tweaks to LiveContainer Itself | 开发者设置里打开后重启 |
| 完全没变化 | dylib 没重签 | 用 Tweaks 页的签名按钮重签 |
| 日志写着“非 LiveContainer 宿主” | 模块被注入了 Guest App | 正常行为，Guest 里会自动退出 |
| 图标出现但偏大/被裁 | 行内 `UIImageView` 的 16pt 圆角裁切 | 调小 `radius` 或加大 `padding` |
| 列表行底色变米黄 | LC 会从图标取主色渲染行背景，卡片底影响了取色 | 把 `padding` 调到 0.14 让图标占比更大 |

## 五、关闭与清理

- Tweaks 页禁用该项（文件名加 `.disabled`）或直接删除；
- 或关闭 Load Tweaks to LiveContainer Itself；
- 删除 `Documents/YSYIconCard.conf` 与 `Library/Logs/YSYIconCard.log`。

不会影响已安装 App、存档与容器数据。
