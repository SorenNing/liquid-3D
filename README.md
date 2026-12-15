# liquid 3D

Ning · iOS 17+ · `com.ning.liquid3d`

SpringBoard 和 App 中的 UIKit 长按菜单。底托圆角 20pt，小于 40pt 的短边按一半封顶。操作图标放在左侧，默认距左侧 16pt，图文间隔 12pt；给勾选标记和附件留位。无法可靠识别或可用空间不足时不调整该行。保留 UIKit 原菜单、行高、预览、手势、动作和转场。

## 0.1.1

- 插入独立的非交互玻璃底托，在入窗、布局和新增子视图后检查位置。只隐藏识别为纯背景的视图，离窗恢复。开启降低透明度时不替换底材。高光与选中胶囊不再依赖模糊视图匹配。
- `Vendor/GlassPlatter` 保存 [GlassPlatter df6eca8](https://github.com/ning682/GlassPlatter/tree/df6eca8f00abcdd078b1aafc431223388558f706) 的原始文件与许可证。编译使用 `src/L3GlassPlatterView.swift`，来自 LiquidNotification27 8cbbb68 中的圆角矩形适配，保留 systemChromeMaterialLight、明暗边与投影。没有导入通知逻辑。
- 日志 `[Liquid3D]` 记录初始化、底托状态、隐藏背景数量和图标布局命中，不采集菜单文字。`platter-no-background` 表示底托挂载但未隐藏系统背景，需检查遮挡或双层模糊。

## 验证

`make check` 检查源码、原件哈希及布局算例，不触发构建。Xcode 双架构打包仅支持手动工作流。真机需检查桌面和 App 长按、暗色对比度、带勾选和子菜单的行、手指滑动、取消及重新打开。静态检查不代表设备已命中。
