# SmartGCS 界面规范

界面以地图和操作任务为中心，采用统一圆角、克制的强调色和短时过渡，同时保留异常状态的识别能力。

## 配色

| 用途 | 颜色 | 使用范围 |
| --- | --- | --- |
| 底色 | 深空黑 `#0B1120`／浅色纯白 `#FFFFFF` | 页面、面板和地图控件底色 |
| 主色 | 航空蓝 `#2563EB` | Logo、主操作、常规选择和任务航迹 |
| AI 点睛 | 感知青 `#06B6D4` | AI 标识、AI 交互与智能建议 |

文字、边框和层次底色由深空黑与白色混合得到；选中背景使用航空蓝的淡色层次。不增加紫色、绿色等常态强调色。
警告黄和错误红保留给真实异常、越限及碰撞等情况；普通待确认操作、复制成功和已连接状态不使用告警色。

公共颜色通过 `SmartGCSPlugin::paletteOverride()` 统一配置。QML 使用 `QGCPalette`，AI 页面同样跟随深浅主题。
感知青用于小面积标识与边框；正文保持主题文字色，避免在白底上使用低对比度的青色小字。

## 圆角

`ScreenTools` 统一提供以下比例，随字体与界面缩放变化：

| 层级 | 属性 | 比例 |
| --- | --- | --- |
| 按钮、输入框、菜单项 | `defaultBorderRadius` | 默认字体像素高度 × 0.55 |
| 卡片、菜单 | `cardBorderRadius` | 默认字体像素高度 × 0.8 |
| 弹窗、浮层、设置侧栏 | `panelBorderRadius` | 默认字体像素高度 × 1.1 |

胶囊、开关和状态圆点使用高度的一半作为圆角；复选框保留较小圆角，避免与单选按钮混淆。
参考 iOS 柔和、连贯的形态，并根据控件尺寸与地图操作密度调整。地图几何、刻度和分隔线保持原有表达。

## 动效

全项目统一通过 `ScreenTools` 提供时长、曲线与系统「减少动态效果」（`reducedMotion` / Windows `SPI_GETCLIENTAREAANIMATION` / `SMARTGCS_REDUCE_MOTION=1`）守卫：

| 用途 | 属性 | 时长 / 曲线 |
| --- | --- | --- |
| 按压回弹、即时微反馈 | `motionDurationMicro` | 90 ms / `OutCubic` |
| 悬停、边框、选中色、图标变色 | `motionDurationFast` | 120 ms / `OutCubic` |
| 弹窗、菜单、开关、提示退出 | `motionDurationExit` | 140 ms / `InCubic` |
| 菜单/弹窗/抽屉进入、开关位移、面板切换 | `motionDuration` | 180 ms / `OutQuart` |
| 浮层大尺度变化、引导条淡出 | `motionDurationSlow` | 240 ms / `OutQuart` |
| 加载与录音呼吸指示（仅活跃态） | `motionDurationPulse` | 600 ms / `InOutSine` |

按钮按压缩放为 0.975（圆形图标按钮 0.95），不改变布局占位；启用 `reducedMotion` 时所有 `motionDuration*` 自动归零。
拖拽调宽、面板拖动、滑块跟手与高频遥测数值（已启用等宽数字 `tnum`）严禁施加滞后动画；`aiSideDock` 展开期间内容保持目标宽度裁剪平移，避免每帧重排。

## 验证

上游 RCC 固定资源时间戳；SmartGCS 按可执行文件的修改时间和大小隔离 QML 缓存，保留缓存加速并在升级后加载新界面。显式设置的 `QML_DISK_CACHE_PATH` 优先。

修改公共控件后，使用原生 Qt 渲染检查深浅主题、中文长文本、AI 卡片、收起状态和弹窗。
截图与测试配置保存在忽略的 `build/` 中，测试结束恢复用户设置。不得通过移动系统鼠标或抢占前台焦点进行自动化检查。

当前 Logo 使用内置 imagegen 工具，提示词要求保留四旋翼与 AI 面孔，采用航空蓝机身、深空黑面板和感知青表情，去除紫色、金属质感、霓虹、星光及阴影。
发布资源同步提供 PNG、SVG 包装、Windows ICO 和 macOS ICNS；SVG 包装内含位图，不是可编辑的矢量路径。
