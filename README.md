# FmCoral 博客

Android 手机写作客户端，接入 `https://blog.fmcoral.com` 的 Typecho 后台。

支持 Markdown 编辑与预览、相册插图、文章搜索与编辑、本地自动保存、服务端草稿、分类与标签、摘要、封面、可见性和评论开关。旧文章保留原始 HTML 格式及未知自定义字段；文章版本冲突会保留本地内容并提示对照服务器副本。

## 工程结构

- `lib/`：Flutter 客户端、草稿存储、更新校验与下载。
- `android/`：Android 工程和系统 APK 安装入口。
- `server/BlogApp/`：Typecho 1.3 / MySQL 专用接口插件。
- `tools/`：本机构建、插件部署、接口联调、签名生成和 R2 发布脚本。
- `.github/workflows/`：检查工作流与正式 APK 发布工作流。
- `PLAN.md`：已确认方案和验收范围。

## 本机构建

本机使用 `D:/dev/flutter`、`D:/dev/jdk17` 与 `D:/dev/android-sdk`。

```powershell
./tools/build.ps1       # 检查、测试并构建正式签名 arm64 APK
./tools/build.ps1 -Run  # 启动调试版本
```

产物：`build/app/outputs/flutter-apk/app-release.apk`。Android 最低版本为 7.0（API 24）；正式发布目标为 arm64 手机。调试包使用独立 `.debug` 应用 ID。

首次建立签名时运行 `python tools/generate_signing.py`。已有签名时应恢复原 `.local/` 备份，不应重新生成；正常开发与 CI 不运行签名生成脚本。Windows 下禁用 Kotlin 增量缓存，以兼容 SDK/pub 缓存与项目位于不同盘符的环境。

## Typecho 插件

插件仅管理当前博客，通过 Typecho 原有认证、编辑与上传流程工作。登录需要撰写（贡献者）或更高权限：编辑及以上可管理全部文章，贡献者只能列出和打开自己的文章，与他人文章一致时返回 403。专用令牌默认 90 天过期；退出、修改账号密码或禁用插件可撤销会话。

API：`https://blog.fmcoral.com/index.php/action/blog-app?op=health`。其余接口使用 `Authorization: Bearer ...`。`op` 包括 `login`、`me`、`logout`、`posts`、`post`、`taxonomy`、`save`、`upload` 和 `request`。

插件通过三张独立 `blog_app_*` 表保存令牌哈希、幂等回执与登录限流状态。文章读写使用单个数据库连接及事务；保存检查正文、元数据和修订稿版本。图片上传复用已启用的 R2Static。外部图片存储操作无法随数据库事务回滚。

本机部署依赖 Python `paramiko`，通过忽略目录内的 SSH 配置连接，并固定服务器主机公钥指纹。运行 `python tools/deploy_plugin.py` 会先备份目标站点及数据库，再部署插件。旧插件副本保留在服务器 web 根目录之外。数据库恢复应在停写后由管理员按备份记录执行。

联调脚本 `tools/smoke_api.py` 与 `tools/smoke_roundtrip.py` 仅操作明确标记的测试文章；使用前需要本机私密配置。

## GitHub 与 R2 更新

仓库：`https://github.com/FmCoral/Blog-App`。R2 桶：`blog-apk`。已绑定下载域名：`https://apk.blog.fmcoral.com`。

正式发布步骤：修改 `pubspec.yaml` 的版本名和递增构建号、更新 `release-notes.md`，提交后推送相应标签（例如版本 `1.0.1+2` 对应 `v1.0.1`）。Actions 自动检查、构建正式签名 APK、上传 R2、验证公网下载并最后更新签名版本清单，同时创建 GitHub Release。

下载路径：

- `/android/latest.json`：Ed25519 签名清单，要求重新验证缓存。
- `/android/releases/<version>/blog-app-<version>.apk`：当前版本 APK。

发布成功后脚本会删除 `android/releases/` 下所有旧版本对象，R2 里只保留最新一个版本，与 `latest.json` 指向一致。

App 检查清单签名、下载域名、版本号、文件大小和 SHA-256，再打开系统安装界面。首次安装更新可能需要用户允许此来源；系统安装需要用户确认。更新保留应用数据，遇到问题应发布更高构建号的修复版。

Actions 所需 Secrets：`R2_ENDPOINT`、`R2_ACCESS_KEY_ID`、`R2_SECRET_ACCESS_KEY`、`ANDROID_KEYSTORE_BASE64`、`ANDROID_STORE_PASSWORD`、`ANDROID_KEY_PASSWORD`、`ANDROID_KEY_ALIAS`、`UPDATE_SIGNING_KEY`。变量：`R2_BUCKET`、`UPDATE_BASE_URL`。可用 `python tools/configure_github.py` 从本机私密配置写入加密 Secrets。

## 凭据与私钥

所有本机凭据和签名材料保存在已忽略的 `.local/`，文件索引见该目录内的 README；`android/key.properties` 同样被忽略。源码与 APK 不包含博客密码、SSH 密码或 R2 上传密钥。请独立备份 `.local/`，以保留后续覆盖升级能力。

```powershell
git check-ignore .local/server.json .local/blog.json .local/r2.json android/key.properties
```
