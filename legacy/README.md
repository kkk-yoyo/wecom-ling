# legacy/ —— 微灵 v1.0.1.0（历史版本，仅存档）

> ⚠️ **这是旧版本归档，不是主线。** 当前主线是微灵 **1.11.0** 的 OneBot v11 改造版，
> 请看[仓库根 README](../README.md)。
>
> 本目录下的内容只用于**技术研究与历史参考**：反编译源码不能开箱编译，
> 二进制与原生 DLL 均不随仓库分发，且**不随本项目以 MIT 授权**（详见
> [`../NOTICE.md`](../NOTICE.md)）。

## 版本对应

| 项目 | 版本 |
| --- | --- |
| 微灵 | v1.0.1.0（界面显示 v1.0.3） |
| 企业微信 | 5.0.0.6008 x86 |
| 对接方式 | 外挂 Python HTTP 桥接层（`bridge/`），非 OneBot 反向 WS |

## 快速体验（旧版）

1. 安装企业微信 **5.0.0.6008 x86**（官方历史版本包）。
2. 准备 `Loader.dll`、`Helper_5.0.0.6008.dll`（**已移出版本库**，从原作者原始发布包获取，
   SHA256 见 [`native/README.md`](native/README.md)）与 `dist/微灵.exe`，放到**同一个目录**。
3. 在该目录建 `config.ini`（参考 [`examples/config.ini`](examples/config.ini)）：

   ```ini
   Port=8060
   CallbackUrl=http://127.0.0.1:8899/wecom/callback
   TcpPort=9090
   ```

4. 以**管理员身份**运行 `微灵.exe`，会自动拉起企业微信并注入，日志窗口出现
   「接口就绪 11024」后用手机企业微信扫码登录。
5. 启动桥接层（需要 Python 3.10+ 与 `aiohttp`）：

   ```bash
   pip install aiohttp
   python bridge/ling_bridge.py --config bridge/config.json
   ```

   OneBot 服务端（如 AstrBot 的 aiocqhttp 反向 WS）监听 `127.0.0.1:6200`。

## 原生协议速查

| 通道 | 地址 | 用途 |
| --- | --- | --- |
| HTTP | `POST http://127.0.0.1:8060/api/Client/ExecCommand` | 下发指令 |
| HTTP | `GET /api/Client/OpenWeCom`、`/InjectAllWeCom`、`/ReInitSocket` | 拉起/注入/重连 |
| WebSocket | `ws://127.0.0.1:8061/message/` | 下发指令 + 事件广播 |
| TCP | `127.0.0.1:9090` | 事件广播（备用） |
| 回调 | `config.ini` 的 `CallbackUrl` | 事件推送（HTTP POST） |

下发一条文本消息：

```json
POST /api/Client/ExecCommand
{"client": 1, "type": 11029,
 "data": {"conversation_id": "S:1688851111111111_1688855837869858", "content": "hi"}}
```

事件推送格式（`CallbackUrl` / TCP / WS 广播一致）：

```json
{"client": 1, "type": 11041,
 "data": {"conversation_id": "R:10855764690307218", "sender": "1688857075806028",
          "sender_name": "张三", "content": "hello", "at_list": [], "send_time": "1690000000"}}
```

完整指令/事件表见 [`docs/PROTOCOL.md`](docs/PROTOCOL.md)。

## 目录内容

| 路径 | 内容 | 授权 |
| --- | --- | --- |
| [`src/WeComSever/`](src/WeComSever/) | `ilspycmd` 反编译源码（v1.0.1.0，仅可读，非 MIT） | 仅存档，版权归原作者 |
| [`native/README.md`](native/README.md) | 原生注入组件说明 + SHA256（DLL 不入库） | 说明文档；二进制归原作者 |
| [`dist/README.md`](dist/README.md) | 原始二进制说明与哈希（二进制不入库） | 同上 |
| [`bridge/`](bridge/) | OneBot v11 HTTP 桥接层（Python） | MIT |
| [`docs/PROTOCOL.md`](docs/PROTOCOL.md) | 协议文档（指令/事件完整表） | MIT（文档） |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | 架构与进程/模块结构 | MIT（文档） |
| [`docs/NATIVE_DLLS.md`](docs/NATIVE_DLLS.md) | 原生 DLL 偏移表、调用约定、版本兼容 | MIT（文档） |
| [`docs/BUILD.md`](docs/BUILD.md) | 从反编译源码重建（XAML 需 ILSpy 补全） | MIT（文档） |
| [`docs/original/`](docs/original/) | 原作者随包的 API 文档与说明 | 仅存档，版权归原作者 |
| [`examples/config.ini`](examples/config.ini) | 旧版 config.ini 示例 | MIT |
| [`tools/decompile.ps1`](tools/decompile.ps1) | 当时使用的反编译流程脚本（ilspycmd） | MIT |

> 为什么旧版单独放在 `legacy/`：主线（1.11.0 + OneBot v11 反向 WS）与旧版
> （v1.0.1.0 + 外挂 HTTP 桥接）的安装步骤、配置键、协议完全不同，混在一份 README 里
> 容易装错版本。两个版本目录互不依赖，装哪个就看哪份文档。

环境自检脚本 [`../tools/doctor.ps1`](../tools/doctor.ps1) 仍放在仓库顶层，同时覆盖两个版本
（含 5.0.0.6008 与 5.0.13.6005 的 build 表、原生 DLL 与 1.11.0 补丁结构检查）。
