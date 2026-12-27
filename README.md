# 来信 · Email Friend

一个使用 Flutter 构建的私人书信应用，提供专注的阅读体验、本地数据管理和 QQ 邮箱收发。

> 原生端已接入 QQ 邮箱 IMAP/SMTP，通过 SSL/TLS 收发。浏览器版保留本地功能，无法直接连接邮箱服务器。OAuth 和系统后台收信尚未实现。

![信箱首页](docs/images/inbox.png)

## 功能

- **主要页面**：绑定邮箱、信箱、阅读、写信、草稿箱、笔友、编辑笔友、我的、我的名片、账号与同步。
- **三套主题**：晴光蓝青、晨露杏桃、青提薄雾，在「我的 → 配色氛围」切换并持久化保存。
- **信件阅读**：纯净正文、HTML 正文、邮件头、已读状态、星标与回信编辑。
- **草稿管理**：输入后 500 ms 自动保存，支持恢复、失败状态、重试和删除。
- **笔友管理**：搜索、多个邮箱地址、关键词、暂缓状态、格式和重复邮箱校验。
- **我的名片**：使用当前绑定邮箱，支持三种纸色、复制邮箱及导出 PNG 图片。
- **邮箱连接**：绑定时验证 IMAP 和 SMTP，支持连接诊断、手动刷新和前台定时同步；授权码保存在系统安全存储中。
- **附件管理**：从设备选择真实文件，单封附件总大小上限 20 MB；来信附件点击保存时按需下载，使用当前网络。
- **本地持久化**：原生端 SQLite，Web 端 IndexedDB；包含保存失败提示与重试。

应用以单一入口进入信箱；未绑定账号时显示绑定页。手机使用全屏布局，宽屏居中显示单个应用界面。三套主题仅在「我的 → 配色氛围」切换，不再显示配色选择入口或外部演示控制面板。

首次启动不预填账号、笔友、信件或草稿，设置页不再提供演示数据导入。升级后会清理旧版本的内置样例；自行创建的记录、编辑过的草稿和带实际附件的记录会保留，相关笔友也会保留。

## 连接 QQ 邮箱

1. 在 [QQ 邮箱网页端](https://mail.qq.com/)开启 IMAP/SMTP 服务，生成第三方客户端授权码。请使用授权码，而非 QQ 登录密码，参见 [QQ 官方授权码说明](https://help.mail.qq.com/detail/106/985)。
2. 在原生应用的绑定页填写完整邮箱地址和授权码。默认使用 `imap.qq.com:993`、`smtp.qq.com:465` 和 SSL/TLS；只有收件、发件验证都通过，才保存绑定。
3. 添加白名单笔友后刷新信箱。每次同步最近最多 100 封匹配来信；发件人地址须精确匹配，已暂缓笔友不拉取新信，暗号按主题匹配。同步正文不会自动标为已读，打开来信后的已读状态会回写邮箱。
4. 写信并点击发送，会实际通过 SMTP 寄出。服务器接收后才展示成功动画；连接中断导致结果不确定时，先在 QQ 邮箱“已发送”中核对，应用不会自动重发。

授权码使用 Android Keystore / iOS Keychain 等系统安全存储保护，不写入 SQLite/IndexedDB、不内置固定加密密钥，也不输出到协议日志。Android 已关闭应用备份。源码公开不包含设备上的密钥；本机被控制或运行环境被篡改仍可能影响安全，详见 [安全说明](SECURITY.md)。

前台收信频率仅在应用运行且处于前台时生效。已发送记录保存在本机，服务商是否另存到服务器“已发送”文件夹由其设置决定。当前验证目标是 QQ 邮箱，其他邮箱预设尚未经过真实服务验证；Gmail/Outlook 的 OAuth 登录暂未接入，不能将预设视为一键授权支持。

## 快速开始

开发基线为 Flutter 3.44.5 / Dart 3.12.2。仓库包含 Android、iOS 和 Web 工程；iOS 最低版本为 14.0。

```sh
flutter pub get
flutter devices
flutter run
```

Windows 在项目目录运行：

```powershell
.\run
```

保持终端开启：按 `r` 热重载、`R` 热重启、`q` 退出。入口优先读取项目 `android/local.properties` 中的 `flutter.sdk`，未配置时从 PATH 查找 Flutter，直接调用缓存的 Flutter SDK 并跳过依赖解析。设备由 Flutter 自动检测，多个可用设备时显示选择列表，不绑定 SDK 路径、包名或设备编号；也可临时传入参数，例如 `.\run -d chrome`。首次需要编译安装，后续界面修改使用热重载；新增依赖后先执行 `flutter pub get`，Android 原生配置或包名变更后重新运行 `.\run`。

运行 Web，建议固定端口以复用同一 origin 下的存储：

```sh
flutter run -d chrome --web-port 8765
```

构建命令：

```sh
flutter build apk --release
flutter build web --release
```

Android APK 位于 `build/app/outputs/flutter-apk/`，Web 产物位于 `build/web/`。Android release 构建必须配置正式签名；签名文件及本机配置不纳入版本控制。

## Android 云端打包与发布页

已配置 GitHub Actions：在 GitHub 发布 Release 后，自动按版本标签检出代码、检查和测试、使用正式签名生成通用 APK，并上传到该 Release 的下载区。无需自建打包服务器或下载网站。

版本规则示例：`pubspec.yaml` 的 `version: 1.0.0+1` 对应 Release 标签 `v1.0.0`；下次发布可使用 `1.0.1+2` 和 `v1.0.1`。标签与源码版本不一致会停止构建。首次创建仓库、配置签名和发布的步骤见 [Android 发布指南](docs/android-release.md)。

## 数据存储

| 平台 | 存储实现 | 数据位置 |
| --- | --- | --- |
| Android / iOS | sqflite / SQLite | 应用私有支持目录中的 `laixin.sqlite` |
| Web | idb_shim / IndexedDB | 当前网站 origin 下的 `laixin_v1` 数据库 |
| 桌面适配层 | sqflite_common_ffi / SQLite | 已提供存储适配，尚未包含桌面 runner |

笔友、信件、草稿、设置按记录保存，附件二进制保存在独立的 `blobs` 表或 object store 中。保存时提交变化的记录，不会将全部内容写入 localStorage，也不会清空后重写整个数据库。

Web 的实际容量取决于浏览器配额、磁盘空间和站点存储策略。设置页提供容量估算与持久化存储申请；浏览器决定是否授予。无痕模式、站点数据清除或存储回收可能删除本地内容。域名、协议或端口变化会使用不同的存储空间。参考：[MDN 存储配额与回收策略](https://developer.mozilla.org/en-US/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria)。

桌面 FFI 使用系统 SQLite：Windows 使用 `winsqlite3.dll`，Linux 需安装 `libsqlite3`。移动端使用 sqflite 平台实现。数据访问边界见 [安全说明](SECURITY.md)。

## 项目结构

```text
assets/
  icons/             原型 SVG 图标
  reference.html     HTML 设计参考
  seed.json          空白初始状态与默认设置
lib/
  data/              存储适配、状态管理、浏览器容量信息
  ui/                页面和公共界面组件
  main.dart          应用入口与初始化
test/                存储及交互回归测试
  fixtures/          仅供测试和预览使用的虚构数据，不打包到应用
tool/                原型提取、视觉预览和本地预览工具
```

`tool/extract_reference.cjs` 可从 HTML 参考重新提取图标与测试数据，需要 Node.js。测试数据写入 `test/fixtures/`，不会覆盖应用的空白初始状态。

`tool/render_preview_test.dart` 可在 Windows 上使用已安装的微软雅黑渲染预览，输出到 `build/previews/`；系统字体不会复制或分发到仓库。

```sh
flutter test tool/render_preview_test.dart
```

## 检查与测试

```sh
dart format --output=none --set-exit-if-changed lib test tool/render_preview_test.dart
flutter analyze
flutter test
```

普通 VM 测试覆盖 SQLite 重开恢复、长正文和二进制附件、保存失败重试、删除回滚、页面布局及草稿交互。浏览器专用测试在 VM 环境会跳过，需要单独运行：

```sh
flutter test --platform chrome test/web_storage_test.dart
```

该测试检查真实 IndexedDB 中的长正文、1 MB 二进制写入、重开恢复与删除。浏览器集成测试、打包和真机验收应在相应环境中另行验证，不能由 VM 测试通过推断。

## 开发注意事项

- 浏览器仅提供本地功能，OAuth 和 Web 邮件网关尚未接入。
- Flutter 与浏览器的字体排版存在平台差异，跨平台逐像素一致性尚未验收。
- 当前界面一次加载记录，超大历史库仍需分页和按需读取正文。
- Android 已关闭 Kotlin 增量编译，以规避 Windows 上项目与依赖缓存位于不同磁盘时的缓存错误。
- 默认使用官方 Google/Maven 仓库；网络需要时，可自行设置 `GOOGLE_MAVEN_MIRROR` 环境变量。

贡献方式与提交格式见 [贡献指南](CONTRIBUTING.md)，自动化协作与 Git 规则见 [AGENTS.md](AGENTS.md)，功能变化见 [变更记录](CHANGELOG.md)。

## 许可证

本项目采用 [MIT License](LICENSE)。第三方依赖及资源保留各自的许可证和版权声明。
