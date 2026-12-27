# Android 云端打包与 GitHub 发布页

本项目使用 GitHub Actions 构建、GitHub Releases 提供版本说明和 APK 下载。首次配置完成后，每次发布只需更新版本、上传源码，再在 GitHub 发布对应 Release。

## 首次配置

### 1. 创建并上传 GitHub 仓库

在 GitHub 创建空仓库，例如 `email_friend`。公开仓库的发布页允许其他人直接下载；私有仓库仅允许有访问权限的人查看和下载。创建空仓库时不要额外生成 README、许可证或 `.gitignore`。

上传前检查改动，确保本次应用源码、`pubspec.lock`、`.github/workflows/android-release.yml` 和发布工具均已提交；本地未提交的内容不会进入云端构建。不要上传 `private-signing/`、`android/key.properties`、真实邮件或授权码。

按实际地址配置远程并推送已检查的提交：

```sh
git remote add origin https://github.com/YOUR_NAME/email_friend.git
git push -u origin main
```

工作流必须先出现在待发布标签对应的提交中。手动运行工作流还要求默认分支已有该工作流。

### 2. 生成并保管正式签名

首次发布，在项目根目录使用 PowerShell 执行：

```powershell
.\tool\setup_android_signing.ps1
```

需要 JDK 的 `keytool`。如果 PATH 中没有，使用本机 JDK 的实际路径：

```powershell
.\tool\setup_android_signing.ps1 -KeytoolPath 'C:/path/to/jdk/bin/keytool.exe'
```

工具生成 RSA 4096 位签名、随机密码和以下文件，不会在终端打印密码：

| 文件 | 用途 |
| --- | --- |
| `private-signing/laixin-release.jks` | 发布签名私钥 |
| `private-signing/keystore.base64.txt` | 上传至 GitHub Secret 的单行 Base64 私钥 |
| `android/key.properties` | 本机 release 构建所需的路径、别名和密码 |

这些文件均被 Git 忽略。请将签名和密码备份到安全位置；Base64 是编码，仍属于私钥。工具遇到现有签名目录或配置时会停止，避免误换签名。今后发布必须沿用同一把密钥；丢失签名后，新 APK 无法覆盖旧版安装。若已经使用 debug 签名安装过本应用，首次正式签名 APK 不能直接覆盖该 debug 安装；卸载会删除本地数据。

### 3. 配置 GitHub Actions Secrets

打开仓库 **Settings → Secrets and variables → Actions → New repository secret**，添加：

| Secret 名称 | 值 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | `private-signing/keystore.base64.txt` 的完整内容 |
| `ANDROID_KEYSTORE_PASSWORD` | `android/key.properties` 的 `storePassword` 值 |
| `ANDROID_KEY_ALIAS` | `laixin`，对应 `keyAlias` |
| `ANDROID_KEY_PASSWORD` | `android/key.properties` 的 `keyPassword` 值 |

使用密码管理器或本地编辑器复制；不要把内容粘贴进聊天、Issue、发布说明或工作流源码。工作流通过环境变量传递密码，私钥仅在构建步骤恢复到 runner 临时目录，结束后删除。构建产物只包含 APK 和校验文件。

仓库需要启用 Actions，并允许使用该工作流引用的 Actions。发布 job 已声明 `contents: write`，使用 GitHub 自动提供的 `GITHUB_TOKEN` 上传附件，无需另建个人访问令牌；若组织策略限制写权限，需管理员允许。

## 每次发布

1. 修改 `pubspec.yaml` 的 `version`，例如 `1.0.0+1`。前半部分是展示版本，`+` 后为 Android `versionCode`，每个新版本都应递增。
2. 检查并提交本次要发布的源码，推送到 GitHub。
3. 打开仓库 **Releases → Draft a new release**。
4. 新建标签 `v1.0.0`，Target 选择包含本次源码及工作流的提交；填写标题和更新说明。预览版本可用 `v1.1.0-rc.1`，并将源码版本设为 `1.1.0-rc.1+2`。
5. 点击 **Publish release**。正式发布和预发布都会触发；仅保存草稿、推送标签、编辑已发布说明均不会触发。
6. 到 **Actions → Android Release** 查看执行结果。构建完成后，对应 Release 的 **Assets** 会出现 `laixin-v1.0.0.apk` 和 `SHA256SUMS`。

| 源码版本 | Release 标签 | APK 展示版本 | Android versionCode |
| --- | --- | --- | --- |
| `1.0.0+1` | `v1.0.0` | `1.0.0` | `1` |
| `1.0.1+2` | `v1.0.1` | `1.0.1` | `2` |
| `1.1.0-rc.1+3` | `v1.1.0-rc.1` | `1.1.0-rc.1` | `3` |

工作流从标签检出源码，并强制校验标签和源码版本一致。构建参数明确传入上述版本，不使用运行次数生成版本号，因此同一标签重试不会改变版本。不要移动已发布标签；发布源码有误时应发布新版本。

构建固定 Flutter **3.44.5** 和 JDK **17**，按锁文件获取依赖，运行版本工具测试、`flutter analyze`、`flutter test`，再生成正式签名的通用 APK（兼容 ARM 32 位、ARM 64 位和 x86_64），并用 `apksigner` 验证签名。VM 测试中跳过的浏览器用例不代表浏览器验证通过；该流程不运行 Chrome 专用测试或真机验收。

当前 `pubspec.lock` 记录的是 `https://pub.flutter-io.cn`，工作流使用相同的 `PUB_HOSTED_URL` 并启用 `--enforce-lockfile`，避免云端切换包源导致锁文件不匹配。今后统一切换包源时，应同步更新锁文件和工作流。

Release 点击发布后就可见，APK 需要等待构建成功才出现。构建失败不会上传 APK；工作流日志会显示失败步骤。修复 Secrets 或临时网络问题后可在对应运行中使用 **Re-run failed jobs**。附件上传不会覆盖已有同名文件，以免悄悄替换已经下载的发布包。如果仓库启用了 immutable releases，发布后的附件不可再修改，此流程不适用；应改用发布前构建并附加到草稿的流程。

## 仅测试打包，不发布附件

到 **Actions → Android Release → Run workflow**，填写已经存在的版本标签，例如 `v1.0.0`。该运行仍使用标签对应代码和正式签名，完成后在运行页的 **Artifacts** 下载 ZIP；保留 14 天。手动运行不会新建 Release，也不会向已有 Release 上传附件。

## 本地 release 构建

本机首次签名配置完成后：

```sh
flutter build apk --release
```

也可复制 [签名配置示例](../android/key.properties.example) 为 `android/key.properties`，填入已有密钥信息。相对路径以 `android/` 为基准；Windows 绝对路径使用正斜杠。云端的环境变量优先于本机配置。没有完整正式签名时，release 构建会停止；普通 debug 开发不需要正式签名。

## 参考

- [GitHub Release 工作流事件](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#release)
- [Flutter Android 签名及发布](https://docs.flutter.dev/deployment/android)
- [GitHub Actions Secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)
