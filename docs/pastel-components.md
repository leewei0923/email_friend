# 蜡笔绘画风公共组件

页面通过 `lib/ui/design.dart` 使用公共组件；独立的绘制细节在
`lib/ui/pastel.dart`，不依赖邮箱数据、路由、存储或第三方绘图库。

## 绘制层

| 组件 | 用途 | 常用参数 |
| --- | --- | --- |
| `PastelSurface` | 纸面或蜡笔色块，支持点击、水波纹与键盘操作 | `finish`、`color`、`radius`、`seed`、`grain`、`padding`、`onTap` |
| `PastelBorder` | 轻微不规则的圆角轮廓，统一绘制与裁切 | `radius`、`roughness`、`seed`、`side` |
| `PastelStroke` | 标题旁的短涂抹笔触 | `color`、`width`、`height`、`seed` |
| `PastelGrainPainter` | 纸纤维与干蜡颗粒，仅绘制背景 | `strength`、`ink`、`wax`、`seed`、`pixelRatio` |
| `PastelStyle` | 纸色、边缘幅度、默认纹理强度 | 静态常量 |

`PastelFinish.paper` 用于卡片、表单与浮层；`PastelFinish.wax` 用于按钮、
选中底色和强调笔触。`seed` 固定时，重建后的纹理和边缘保持一致。
`pastelSeed(recordId)` 可以为不同记录生成稳定的变化。

```dart
PastelSurface(
  finish: PastelFinish.wax,
  color: context.palette.accent,
  seed: pastelSeed('send'),
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  onTap: send,
  child: const Text('发送', style: TextStyle(color: Colors.white)),
)
```

## 页面层

- `PhoneSurface`：三套主题的纸张背景与彩色铺色。
- `Panel`：暖白纸片；允许设置 `grain` 和 `seed`，保留原有接口。
- `ActionButton`、`IconSquare`：使用蜡笔或纸面材质的操作按钮。
- `MailField`：有边缘的纸面输入区；`bare: true` 用于卡片内部。
- `PillToggle`、`Tag`：蜡笔轨道和标签底色。
- `PastelHeading`：清晰标题和装饰笔触。
- `PaperSheet`：导航与底部浮层的纸面容器。
- `PastelNavigation`：导航外观与选中语义；通过 `onSelected` 将目标 ID 交给页面。
  `PastelDestination.badge` 表达待处理状态，组件不读取草稿或路由。

全部九个页面复用这一层。信件正文、HTML 正文和写信正文使用较淡的
`grain: .015`。文字、光标和正文内容不参与纹理绘制，也不应用模糊。

## 调整与验证

先调整 `PastelStyle` 中的默认纸色与纹理，再调整背景绘制的强度。
无需新增图片资产、字体文件或依赖。纹理先在运行时预渲染为 96 逻辑像素
的小型透明蒙版，再用重复纹理一次铺满可见区域；不会在每次重绘时重新提交
整屏纤维路径。四种颗粒变体可跨颜色与主题复用，纹理像素比最高为 2。
缓存最多保留 24 张蒙版及 shader，淘汰时释放资源。

边框路径使用独立的有界缓存，普通轮廓最多采样 512 个点。背景位于单独的
`RepaintBoundary` 中，输入、光标和子组件动画不会带动整屏背景重绘。

```sh
flutter analyze
flutter test test/pastel_components_test.dart test/widget_test.dart
flutter test test/pastel_repaint_test.dart
flutter test tool/render_pastel_pages_test.dart
flutter test --platform chrome test/pastel_repaint_test.dart
flutter test --platform chrome test/pastel_benchmark.dart
```

预览输出在 `build/previews/pastel/{sky,apricot,mint}/`，包括九个页面和附件浮层。
这些是 Flutter 实际渲染图，不是概念效果图。

绘制基准输出重复轮廓和背景栅格化的耗时，供同一机器、同一渲染器做前后
比较；它不代表应用帧率。基准文件不以 `_test.dart` 结尾，默认测试不会运行它。

本机 Flutter 3.44.5 的 Windows 浏览器测试服务器存在 CanvasKit 路径处理
问题，普通测试命令可能停在加载阶段并返回资源 404。本次 Chrome 验证为
自动测试页映射了现有的本地 SDK 资源，未改动 SDK 或应用资源路径。
这项环境处理不属于应用运行配置，也不代表发布模式的性能测量。

Web 与手机共用上述 Dart 组件。使用静态 Web 预览时，由维护者重新执行
`flutter build web` 后再刷新；仅修改源码不会更新已有的 `build/web`。
打包、安装和真机验证仍由维护者负责。
