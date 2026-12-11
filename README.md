# iTerminal

简体中文 · [English](README.en.md)

iTerminal 是用 Swift 和 AppKit 构建的原生 macOS SSH 客户端。它的设计目标是在日常远程操作中尽量降低 CPU 和内存占用，同时提供符合 macOS 操作习惯的现代界面。

[产品需求](docs/requirements.md) · [技术设计](docs/design.md) · [验证与交付](docs/verification.md)

## 界面预览

截图使用虚构主机、终端输出和文件。

### SSH 终端与分屏

![iTerminal 的 SSH 标签页和上下两个终端面板](docs/screenshots/terminal.png)

### SFTP 双栏文件浏览

![iTerminal 的 SFTP 界面，左侧为本地示例目录，右侧为远程示例目录](docs/screenshots/sftp.png)

## 产品能力

- **在一个窗口完成远程操作**。通过 SSH 执行命令，用分屏对照日志与命令输出，或打开本地终端处理相关文件。
- **在本机和服务器之间交付文件**。上传配置、取回日志，也可以在两台远程主机之间复制文件和目录。
- **复用现有 SSH 环境**。沿用本机 OpenSSH 的主机别名、认证配置、SSH agent 和主机密钥验证。

## 产品功能

- **主机管理**。保存常用主机，按嵌套分组整理，按名称或地址搜索，也可以直接输入地址快速连接。
- **终端**。SSH 和本地登录 Shell 均支持标签页、水平分屏、页签搜索和重新连接或重启。
- **双栏 SFTP**。浏览、筛选、重命名或删除文件，新建目录，以及通过拖放传输。左栏可显示本地目录或连接另一台远程主机。
- **凭据管理**。按主机保存密码或引用本机私钥，也可在密钥库导入私钥，并附上公钥和 OpenSSH 用户证书。已保存的凭据由 macOS 钥匙串管理。
- **外观与语言**。外观支持深色、浅色和跟随系统。界面按 macOS「语言与地区」中的首选语言显示简体中文或英文。更改语言后，重新打开应用即可。

## 从源码构建

应用的部署目标为 macOS 13。使用包含 Swift 6 的 Xcode 或 Command Line Tools，并签出要构建的版本标签。

```sh
git fetch --tags origin
git switch --detach v0.3.17
./scripts/build-app.sh v0.3.17
open dist/iTerminal.app
```

构建脚本通过 SwiftPM 生成临时签名的 `dist/iTerminal.app`。标签 `v0.3.17` 对应应用版本 `0.3.17`。

## 快速上手

1. 点按「添加主机」，填写主机名、IP 或 `~/.ssh/config` 中的别名。用户名和端口留空时使用 OpenSSH 配置。
2. 双击主机打开 SSH 标签页，或选中主机后点按「SFTP」。通过搜索框快速连接时，可输入 `user@host` 或 `ssh://user@host:port`。
3. 按 `⌘T` 打开本地终端，按 `⌘J` 搜索并跳转到已打开的页签。右键单击终端页签并选择「水平分屏」。

如需通过跳板访问，先保存跳板主机，再在目标主机的「跳板主机」中选择它。SSH 和 SFTP 都会使用所选路径，每台主机分别认证。

在 SFTP 页可选择本地目录或另一台远程主机作为左侧面板。覆盖远程文件需要服务器支持 OpenSSH 的原子重命名扩展。

## 测试与 CI

```sh
python3 Tests/Integration/run.py
```

集成测试会在本机回环接口启动临时 OpenSSH 服务，验证密钥和证书认证、钥匙串、主机指纹，以及 SFTP 传输和文件操作。测试使用临时 SSH 配置，并在退出时清理测试资源。

推送 `v主版本.次版本.修订号` 格式的标签后，GitHub Actions 使用 Apple Silicon macOS runner 构建应用、校验签名和版本并运行集成测试。见 [CI 配置](.github/workflows/ci.yml)。

构建和集成测试通过后，CI 会发布 `iTerminal-<版本>-local.dmg`。安装包可从对应版本的 [GitHub Releases](https://github.com/chp-dev-ai/iTerminal/releases) 下载。DMG 内的应用使用临时签名，尚未通过 Apple 公证。在本机构建应用后，运行 `./scripts/package-app.sh` 可在 `dist/` 生成同样的测试安装包。
