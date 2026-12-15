# liquid 3D

Ning · iOS 17+ · `com.ning.liquid3d`

给 SpringBoard 和 App 的 UIKit 长按菜单换背景材质，保留系统生成的菜单、圆角、行布局、预览、动作与转场。选中行附加胶囊；滑动时用菜单原有手势坐标更新径向高光。两个装饰视图均不参与触摸命中。

## 材质边界

`Vendor/GlassPlatter` 固定为 [GlassPlatter df6eca8](https://github.com/ning682/GlassPlatter/tree/df6eca8f00abcdd078b1aafc431223388558f706) 的原始 Swift 文件、LICENSE 与 NOTICE。`src/L3Material.swift` 从未上屏的实例只取 `UIBlurEffect`（systemChromeMaterialLight），不挂入横向胶囊、不复制描边和阴影，不覆盖菜单的深浅色环境。`src/L3Menu.mm` 在现有背景视图上替换 effect，退出时如果仍是插件材质则还原。

仅匹配列表直接子视图或一层普通 UIView 容器中唯一、可见且覆盖列表的模糊视图。开启降低透明度、背景不匹配或存在歧义时保留系统样式。非 UIKit 自绘菜单不在目标范围内。

## 验证

`make check` 仅检查源码约束和原始文件哈希。仅手动工作流可请求 Xcode 双架构打包，推送不触发构建。分别验证普通无根 arm64 与 RootHide arm64e 的切片、安装路径、依赖和签名。

真机验收：桌面和 App 内长按，确认大小与图文未动，滑过多行、打开二级菜单、取消并重开，检查跟手光斑、胶囊消退和动作只执行一次。另查深色模式文字对比度、降低透明度回退和原生选中底色是否叠加。静态检查不代表设备已命中。
