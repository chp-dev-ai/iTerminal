# iTerminal 验证与交付

## 构建与打包

使用包含 Swift 6 的 Xcode 或 Command Line Tools。构建需要 `v主版本.次版本.修订号` 格式的 Git 标签，且标签须指向当前提交。以下命令以 `v0.3.17` 为例，在项目根目录运行。

```sh
git fetch --tags origin
git switch --detach v0.3.17
./scripts/build-app.sh v0.3.17
codesign --verify --strict dist/iTerminal.app
open dist/iTerminal.app
./scripts/package-app.sh
```

构建脚本将标签去掉 `v` 前缀后写入 `CFBundleShortVersionString` 和 `CFBundleVersion`。例如，`v0.3.17` 对应应用版本 `0.3.17` 和测试安装包 `dist/iTerminal-0.3.17-local.dmg`。打包脚本校验镜像、包内应用的签名和可执行文件，并检查 `/Applications` 链接。

推送版本标签会触发 GitHub Actions。Apple Silicon macOS runner 构建应用，校验签名、应用版本及 DMG 文件名，运行集成测试并将 DMG 上传至本次运行的 Artifacts。随后发布任务取用该产物，将安装包发布到标签对应的 Release。已上传的同名安装包会在重试时保留。见 [CI 配置](../.github/workflows/ci.yml) 和 [GitHub Releases](https://github.com/chp-dev-ai/iTerminal/releases)。

为已有标签补发时，在 Actions 中手动运行 `macOS CI`，选择 `main` 上的工作流并填写已有版本标签。构建仍以该标签指向的源码为准。

## 自动化集成测试

```sh
python3 Tests/Integration/run.py
```

测试在本机回环接口启动临时 OpenSSH 服务，使用独立的测试配置、密钥和临时目录，退出时清理测试资源。CI 另建临时钥匙串。根据 [测试入口](../Tests/Integration/run.py) 和 [测试用例](../Tests/Integration/main.swift)，现有覆盖包括以下场景。

- 钥匙串读写、askpass 返回密码、导入的加密私钥、本机私钥和 agent 复用、OpenSSH 用户证书、别名连接，以及解锁失败或取消后的口令处理。
- 首次连接信任和已知主机指纹变化后的拒绝连接。
- 含空格和非 ASCII 字符的文件名、文件上传下载和覆盖、目录递归传输、跨会话复制、新建目录、重命名、删除和取消时的清理。
- 快速连接解析、旧主机记录加载、Linux 发行版识别及连接目标变更时的识别缓存失效。

## 应用验收

- 在应用内完成 SSH 登录和交互式输入，调整窗口及分屏大小，检查远程终端尺寸随面板变化。验证本地 Shell、标签页搜索及重新连接或重启。关闭一个带分屏或双远程连接的标签页后，确认其子进程和临时 agent 套接字已清理，其他标签页仍可使用。
- 在应用内确认首次信任指纹。检查编辑连接目标后旧凭据不会自动沿用、钥匙串访问或清理失败时有提示，以及取消加密私钥解锁时未保存口令。
- 通过双栏 SFTP 验证本地与远程之间的文件和目录拖放、两台远程主机之间的复制、同名目标提示，以及取消或传输中断时的结果。

## CPU 与内存量测

分别记录冷启动后空闲、打开一个空闲 SSH 标签页、执行 SFTP 传输三个场景的 CPU 和内存占用。报告注明 macOS 版本、硬件配置、采样时长，统计口径注明是否包含 `ssh` 和 `ssh-agent` 等子进程。传输场景同时记录方向和文件大小。

验收范围见 [产品需求](requirements.md)，资源和传输机制见 [技术设计](design.md)。
