# iTerminal 技术设计

## 应用与会话

应用以 Swift 和 AppKit 实现窗口、主机管理、应用内标签页和文件浏览器。SwiftPM 将部署目标设为 macOS 13，SwiftTerm 固定为 1.21.0。系统 OpenSSH 负责 SSH 传输、认证和主机密钥验证，并解析本机 SSH 配置。应用负责界面、凭据协调和会话生命周期。见 [Package.swift](../Package.swift)。

| 模块 | 职责 |
| --- | --- |
| [Workspace](../Sources/iTerminal/Workspace.swift) | 管理窗口、主机列表、密钥库界面、标签页和当前会话。 |
| [Hosts](../Sources/iTerminal/Hosts.swift)、[Catalog](../Sources/iTerminal/Catalog.swift) | 建模和持久化主机、分组及密钥库元数据，通过 macOS Security 框架读写钥匙串。 |
| [Sessions](../Sources/iTerminal/Sessions.swift) | 通过 SwiftTerm 的 AppKit 终端视图和 PTY 运行 SSH 或本地登录 Shell，管理终端分屏和双栏文件浏览。 |
| [SSH](../Sources/iTerminal/SSH.swift) | 准备 OpenSSH 参数，处理 askpass 提示和导入密钥的临时 agent，跟踪连接资源。 |
| [SFTP](../Sources/iTerminal/SFTP.swift) | 通过独立 OpenSSH 子进程的 SFTP 子系统在管道上读写 SFTP v3 数据包。 |

SSH 分屏的每个面板各自启动会话。SFTP 的两台远程主机也分别建立连接，各自认证。OpenSSH 参数关闭连接复用，便于单独结束会话。关闭标签页时终止关联的终端或 SFTP 进程、取消传输、注销 askpass 会话并清理临时 agent。窗口的 askpass 监听器随窗口会话清理。主机页空闲时无需轮询，终端回滚上限为 1,000 或 2,000 行。

## 主机配置与凭据

- `hosts.json` 与 `catalog.json` 存在 `~/Library/Application Support/com.iterminal.native/`，分别维护主机配置及分组和密钥库元数据。JSON 原子写入，通过 UUID 引用钥匙串条目。本机私钥方式保存文件路径，导入私钥方式将密钥内容存入钥匙串。
- 编辑主机时，只有连接目标和认证方式一致、且没有另选私钥文件，才可沿用该主机原有凭据。更换凭据时先写入新的钥匙串条目，成功保存主机后清理旧条目。配置写入失败时尝试清理新条目，钥匙串清理失败时提示重试。密钥库条目通过显式选择绑定到主机。
- 本机设置和本机私钥方式沿用 OpenSSH 支持的别名、`~/.ssh/config`、`known_hosts`、默认身份文件及已有 agent。导入私钥时启动会话专用的临时 `ssh-agent`，通过 `ssh-add` 的标准输入载入私钥并关闭该连接的 agent 转发。临时目录中的身份文件仅包含公钥和可选的用户证书。导入密钥口令解锁成功后可在本次应用运行期间复用，勾选保存时才写回钥匙串。

## 认证提示与主机信任

- 窗口按需启动 `PromptBroker`。askpass 助手通过受限临时目录内的 Unix 套接字和会话令牌关联到当前会话。环境变量和进程参数携带连接参数、套接字路径及令牌，凭据通过本机套接字或进程管道传递。
- SSH 和 SFTP 共用已保存的跳板路径。应用按主机 UUID 解析每一跳，拒绝缺失的主机和循环路径，并用 OpenSSH 的标准输入输出转发连接目标。每一跳使用各自的认证设置和 askpass 令牌。
- 保存的密码仅自动应答匹配 OpenSSH 解析出的用户名和主机名的提示，适用于直连及应用管理的跳板路径。使用本机配置中的 `ProxyJump` 或 `ProxyCommand` 时转为人工输入密码。口令自动应答限定在导入密钥的加载提示或所选本机私钥的提示。其他挑战和主机指纹确认由用户处理。
- SSH 与 SFTP 均设置 `StrictHostKeyChecking=ask` 和 `VerifyHostKeyDNS=no`。遇到未知主机密钥时，应用显示 OpenSSH 提供的指纹。已知主机密钥变化时，由 OpenSSH 拒绝连接。

## SFTP 传输

- 文件浏览器在串行后台队列执行 SFTP 请求，在主线程更新列表、状态和进度。单文件以 32 KiB 分块传输，进度更新限频，取消在传输的进度检查点生效。SFTP 响应包有大小上限。
- 文件和目录传输先写入目标侧的临时条目，完成后重命名为正式路径。覆盖本地文件使用原子重命名，覆盖远程文件要求 `posix-rename@openssh.com`。失败或取消时清理暂存内容。连接中断后，远程暂存内容的清理取决于连接和服务器状态。
- 跨主机复制由本机中转。应用先下载到权限受限的本机临时目录，再上传到另一端，操作结束后清理该目录。方向由源面板决定，目标端的同名条目需使用其他名称处理。

产品行为见 [产品需求](requirements.md)，构建、测试及资源量测见 [验证与交付](verification.md)。

参考资料包括 [OpenSSH 客户端手册](https://man.openbsd.org/ssh)、[Apple Keychain Services](https://developer.apple.com/documentation/security/keychain-services) 和 [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)。
