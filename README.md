# 微灵 / WeComSever —— OneBot v11 改造版

本仓库主线是闭源工具「微灵」（内部程序集名 `WeComSever`）**微灵 1.11.0** 的 OneBot v11 协议改造工程：
通过 dnlib 对它做加法式 IL 补丁，把自研 WebSocket 协议替换为标准 OneBot v11 反向 WebSocket，
使其可以直接对接 AstrBot / NapCat / LLOneBot 等 OneBot v11 实现，**无需外挂桥接层**。

原工具通过注入企业微信 PC 客户端，以**本人账号身份**收发消息，并对外提供指令与事件通道。
原作者已停止维护；本仓库用于技术研究与学习。

> ⚠️ **风险提示（务必阅读）**
>
> PC hook 属于“非官方客户端”，腾讯侧有检测：登录时可能弹出
> 「该账号涉嫌使用外挂、非官方客户端或模拟器，请进行身份验证后重新登录」，
> 并触发风控、封号或强制身份核验。**请仅使用测试账号做技术研究，不要用于生产/商业场景，账号损失自负。**
> 本项目与腾讯公司无关，也不代表任何合规使用许可。

## 版本对应

| 版本 | 微灵 | 企业微信 | 对接方式 | 位置 |
| --- | --- | --- | --- | --- |
| **主线（当前）** | 1.11.0（改造版） | **5.0.13.6005 x86** | OneBot v11 反向 WS（内置） | 本 README + `onebot/` |
| 历史版本（仅存档） | v1.0.1.0 | 5.0.0.6008 x86 | 外挂 Python HTTP 桥接（`bridge/`） | [`legacy/`](legacy/README.md) |

两个版本的安装步骤、`config.ini` 键名与协议**完全不同**，不要混用。除历史版本归档外，
本 README 与 `docs/` 只描述 **1.11.0 主线**。

## 快速开始（主线 1.11.0）

1. 安装企业微信 **5.0.13.6005 x86**。
2. 获取改造版 `微灵-OneBotV11-1.11.0.exe`（从 [Release](https://github.com/kkk-yoyo/wecom-ling/releases/tag/v1.11.0)
   下载，或按 [`docs/BUILD.md`](docs/BUILD.md) 自行构建），放到**不受安全软件限制的目录**。
3. 同目录建 `config.ini`（参考 [`examples/config.ini`](examples/config.ini)）：

   ```ini
   Port=8060
   WeComVersion=5.0.13.6005
   WeComUseWebSocket=true
   WxWsAutoConnect=true
   WxWsUrl=ws://127.0.0.1:6200
   WxWsToken=your-token
   ```

4. 以管理员身份运行，登录企业微信，OneBot 实现端（AstrBot 等）显示「适配器已连接」即成功。
5. 详细部署、排错见 [`onebot/REPORT.md`](onebot/REPORT.md)。

## 仓库结构

```
wecom-ling/
├── onebot/                      # ★ OneBot v11 改造工程（适配微灵 1.11.0）
│   ├── src/WxSocketClient.cs    #   OneBot v11 反向 WS 客户端 shim（C# 5，2600+ 行）
│   ├── tools/PatchOneBot.cs     #   IL 移植工具（dnlib 4.5.0，加法式策略 + PreserveAll）
│   ├── tools/build.ps1          #   一键编译 shim + 重打补丁
│   ├── tests/                   #   62 用例 Mock 测试（Python + C# TestHost）
│   ├── plugin_ai_approval/      #   AstrBot AI 审批插件（astrbot_plugin_ai_approval）
│   ├── docs/                    #   对接文档生成脚本
│   └── REPORT.md                #   改造报告（SHA256、原理、验证证据、已知限制）
├── docs/
│   ├── BUILD.md                 # 1.11.0 改造版构建说明
│   └── ARCHIVE.md               # 已移出版本库的逆向中间产物清单
├── tools/doctor.ps1             # 环境自检（版本 / DLL / 偏移 / 补丁结构，41 项）
├── examples/config.ini          # 主线 config.ini 示例
├── legacy/                      # 历史版本 v1.0.1.0 归档（反编译源码、HTTP 桥接、原生 DLL 说明）
├── .github/                     # issue 模板
├── .gitattributes               # GitHub 语言识别 / 二进制标记
└── .gitignore
```

> 逆向分析中间产物（1.11.0 反编译源码、探针脚本、解密中间文件）已移出版本库，
> 清单与原因见 [`docs/ARCHIVE.md`](docs/ARCHIVE.md)；结论已收敛到 `onebot/REPORT.md`、
> `onebot/tools/PATCH_NOTES.md` 与 `tools/doctor.ps1`。

## 二进制与校验（SHA256）

本仓库**不保存任何二进制**，克隆体积 < 1 MB。运行所需文件请自备原始发布包或使用 Release 资产，
下载后按下面校验值核对（防止中间人篡改；注入类 exe 被杀软误报时也可据此申诉）：

| 文件 | 大小 | SHA256 | 获取方式 |
| --- | --- | --- | --- |
| `微灵-OneBotV11-1.11.0.exe`（改造版） | 51,494,912 B | `3A54DF0E9B44889796B7A2E806018F963E97847F1B01A31869BBE633BB96DED8` | [Release v1.11.0](https://github.com/kkk-yoyo/wecom-ling/releases/tag/v1.11.0) |
| 原版 `微灵 1.11.0` exe（构建输入） | 51,472,896 B | `4F2954A7149B318B4A69F7D407302EAED67A2911F27084C289DD35BF0F5BA24A` | 原作者发布包 |

原版 exe 的 SHA256 由 `build.ps1` 强制校验，不是该 build 会直接拒绝。
历史版本（v1.0.1.0）的 `微灵.exe`、`Loader.dll`、`Helper_5.0.0.6008.dll` 校验值与获取说明见
[`legacy/native/README.md`](legacy/native/README.md)。

校验命令：`Get-FileHash .\微灵-OneBotV11-1.11.0.exe -Algorithm SHA256`。

## 环境自检（doctor）

逆向类问题 80% 是「版本不对」。开 issue 前先跑自检：

```powershell
pwsh tools/doctor.ps1                              # PowerShell 7
powershell -NoProfile -File tools\doctor.ps1       # Windows PowerShell 5.1
```

它会读取企微与微灵的版本、比对已知 build 表、检查原生 DLL 的 SHA256 是否匹配、核对偏移表与
1.11.0 补丁结构，最后输出一张 PASS / WARN / FAIL 表并给出结论（41 项检查）。
`-Json` 输出机读结果便于 CI / issue 收集，`-SelfTest` 校验脚本内嵌数据完整性；
退出码 0=全通过、1=有 WARN、2=有 FAIL。脚本同时覆盖 1.11.0 主线与 v1.0.1.0 旧版，
旧版判据见 [`legacy/docs/NATIVE_DLLS.md`](legacy/docs/NATIVE_DLLS.md) 与
[`legacy/native/README.md`](legacy/native/README.md)。

## OneBot v11 改造

### 做了什么

将微灵 1.11.0 自研 WebSocket 协议（`{id,action,payload}` + hello/ping/pong + WXFL 二进制分片）**替换为标准 OneBot v11 反向 WebSocket**。

- 适配企业微信 **5.0.13.6005 x86**（1.11.0 版本绑定的客户端版本）。
- 原程序 exe 不修改（SHA256 前后一致），改造产物为独立 exe。
- 使用 dnlib IL 补丁（加法式策略 + `MetadataFlags.PreserveAll`），只替换 `WxWebSocketClient` 类的 10 个公开方法体，其余全部保留。
- 微灵其余功能（企微注入、HTTP 8060 API、事件回调、UI、个微 TCP 桥等）原样保留。

### 消息能力

| 方向 | 支持 |
| --- | --- |
| **入站** | 文本/@、图片、视频、动图、文件、位置、链接、名片、撤回通知、好友申请、群成员变动；11200 未映射消息兜底；已读上报过滤 |
| **出站** | 文本、@（群内）、图片/视频/文件/动图（base64://、http(s)://、file://、绝对路径四种来源）；reply/face 段静默忽略 |
| **查询** | get_login_info / get_status / get_version_info / get_group_list / get_friend_list / get_group_info / get_group_member_info / get_group_member_list / get_stranger_info / get_msg / can_send_image / can_send_record |

### 构建与验证

```powershell
cd onebot\tools && .\build.ps1
# 输出：onebot\output\微灵-OneBotV11-1.11.0.exe
```

构建输入、产物校验与常见问题见 [`docs/BUILD.md`](docs/BUILD.md)。

- Mock 测试 **62/62 PASS**
- 真实 AstrBot 4.29 联调通过（反向 WS 握手 + 事件双向 + 动作应答）
- 改造报告见 [`onebot/REPORT.md`](onebot/REPORT.md)

### AI 审批插件

附带 AstrBot 插件 `astrbot_plugin_ai_approval`（`onebot/plugin_ai_approval/`）：员工在群/私聊提交请假/报销/外出申请，插件按规则自动通过或转管理员提醒，JSONL 审计日志。

## 历史版本：微灵 v1.0.1.0（仅存档）

旧版（企微 5.0.0.6008 x86）不内置 OneBot，需要外挂 Python HTTP 桥接层 `bridge/`。
它的反编译源码、协议/架构文档、原生 DLL 偏移表、桥接层与安装步骤**全部归档在
[`legacy/`](legacy/README.md)**；该目录仅作技术研究与历史参考，源码不能开箱编译，
二进制与原生 DLL 不随仓库分发且不随本项目以 MIT 授权。

如果你在找旧版安装步骤或 `legacy/bridge/ling_bridge.py` 用法，请直接看
[`legacy/README.md`](legacy/README.md)。

## 授权与致谢

- 原始程序「微灵」/ `WeComSever` 版权归原作者所有。原作者已停止维护并以二进制形式提供本套资料；本仓库对其进行逆向整理。
- **若原作者对公开本项目有异议，请提交 issue，我们会立即移除相关内容。**
- 本仓库新增内容以 MIT 协议开源；反编译源码与原生二进制在作者授权前仅作研究参考，不构成再分发授权。
- 完整授权分层见 [`NOTICE.md`](NOTICE.md)：MIT **仅**覆盖 `onebot/` 原创 shim、`bridge/`（现位于 `legacy/bridge/`）、`tools/` 与文档；`legacy/src/`、`legacy/docs/original/`、`legacy/native/`、`legacy/dist/` 为**仅存档**，权利归原作者，不随本项目授权。第三方库（Costura 打包的 Newtonsoft.Json 等）遵循各自许可证。
- 致谢：原作者；ilspycmd / ICSharpCode.Decompiler；dnlib；OneBot v11 与 AstrBot 社区。
