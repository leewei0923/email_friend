# 贡献指南

感谢关注来信。当前项目实现界面、本地数据管理和原生端 QQ 邮箱收发。修改前请先阅读 [README](README.md)，了解已实现能力和当前限制。

## 开发环境

使用 Flutter 3.44.5 或兼容 Dart 3.12.2 的 Flutter stable SDK。仓库提交 `pubspec.lock`，以便复现依赖版本。

```sh
flutter pub get
flutter analyze
flutter test
```

Web 开发建议固定端口，以便复用同一 origin 下的 IndexedDB 数据：

```sh
flutter run -d chrome --web-port 8765
```

## 修改约定

- 每次提交集中解决一个问题。界面公共组件放在 `lib/ui/design.dart`，存储实现放在 `lib/data/`。
- 修改持久化格式时，应考虑现有数据的兼容与迁移，避免在升级时重置用户内容。
- 界面调整应说明影响的页面、主题和屏幕尺寸；需要时附上前后截图。
- 修改存储、草稿或删除逻辑时，应增加或更新相应的回归测试。纯文档和简单视觉调整无需编写与实现重复的测试。
- 提交前运行 `dart format lib test tool/render_preview_test.dart` 和 `flutter analyze`，并运行与修改相关的测试。
- 不提交真实邮件、邮箱授权码、签名密钥、数据库、设备日志、本机配置或依赖缓存。
- 邮箱测试注入测试凭据存储和传输层；协议测试仅连接本地模拟 IMAP/SMTP 服务器，不使用真实账号或发送真实邮件。

浏览器存储测试与普通 VM 测试分开运行：

```sh
flutter test --platform chrome test/web_storage_test.dart
```

## 提交信息

使用 Conventional Commits 风格，标题说明具体变更：

```text
feat(penpals): support multiple email addresses
fix(storage): preserve drafts when saving fails
docs: clarify local storage behavior
test(compose): cover failed-send recovery
```

可用类型包括 `feat`、`fix`、`docs`、`test`、`refactor`、`style`、`build`、`ci` 和 `chore`。复杂修改在正文补充原因、行为变化及验证结果。

## Issue 与 Pull Request

报告问题时请提供 Flutter 版本、目标平台、复现步骤、预期行为和实际行为。日志与截图应去除个人信息。

Pull Request 请说明解决的问题、主要改动和测试结果；尚未完成的验证应明确列出。

## 许可证与自动化协作

本项目采用 [MIT License](LICENSE)。贡献时请保留项目版权声明及第三方资源原有的许可和署名。

自动化协作及 Git 操作规则见根目录 [AGENTS.md](AGENTS.md)。
