# 构建：微灵 OneBot v11 改造版（1.11.0）

本页只讲**当前主线**（微灵 1.11.0 + 企业微信 5.0.13.6005）的构建。
旧版 v1.0.1.0 反编译源码的重建说明在 [`legacy/docs/BUILD.md`](../legacy/docs/BUILD.md)。

## 1. 准备

| 输入 | 说明 |
| --- | --- |
| 原版 `微灵 1.11.0` exe | **必须**是原始 build，SHA256 见下表；放仓库根目录、`onebot\tests\lib\WeComSever.exe`，或用 `-OriginalExe <path>` / 环境变量 `ONEBOT_ORIG_EXE` 指定 |
| Windows PowerShell 5.1 | 提供 `csc.exe`（.NET Framework 4.x C# 5 编译器），x86 |
| .NET Framework 4.x | 运行 `PatchOneBot.exe` 与 shim 编译 |
| dnlib 4.5.0、Newtonsoft.Json 13.0.3 | 本地没有时 `build.ps1` 自动从 nuget.org 下载并缓存到 `onebot\lib\cache\` |
| 企业微信 5.0.13.6005 x86 | **运行期**依赖，构建不需要 |

构建输入均不入库（体积大、且涉及原作者产物），获取与校验方式见仓库根 README 的
「二进制与校验（SHA256）」表。

## 2. 构建

```powershell
cd onebot\tools
.\build.ps1
```

脚本执行三步：

1. **编译 shim**：用 `csc /platform:x86 /target:library` 编译 `onebot\src\WxSocketClient.cs`，
   引用原版 exe 与 Newtonsoft.Json → `onebot\output\OneBotShim.dll`（应为 53,760 B）。
2. **编译补丁器**：编译 `onebot\tools\PatchOneBot.cs`（dnlib）→ `onebot\output\PatchOneBot.exe`。
3. **重打 exe**：对原版 exe 做加法式 IL 补丁（替换 `WxWebSocketClient` 的 10 个方法体，
   `MetadataFlags.PreserveAll`），输出
   `onebot\output\微灵-OneBotV11-1.11.0.exe`，并复制一份到仓库根目录。

成功时输出 `PATCH_OK` 与 `BUILD OK`。

## 3. 产物校验

| 文件 | 大小 | SHA256 |
| --- | --- | --- |
| 改造版 `微灵-OneBotV11-1.11.0.exe` | 51,494,912 B | `3A54DF0E9B44889796B7A2E806018F963E97847F1B01A31869BBE633BB96DED8` |
| 输入 原版 `微灵 1.11.0` exe | 51,472,896 B | `4F2954A7149B318B4A69F7D407302EAED67A2911F27084C289DD35BF0F5BA24A` |

原版 exe 的 SHA256 必须完全一致，否则 `build.ps1` 直接拒绝（不是该 build 的客户端，
dnlib 补丁的元数据 token 会对不上）。改造前后原 exe 文件内容不变，改造产物是独立 exe。

## 4. 常见问题

| 现象 | 原因 / 处理 |
| --- | --- |
| `Refusing to patch a different build` | 原 exe 不是 1.11.0，或下载过程中被修改；核对 SHA256 |
| 找不到原版 exe | 用 `-OriginalExe <path>` 显式指定，或放到 `onebot\tests\lib\WeComSever.exe` |
| 编译 shim 失败 | `csc.exe` 不是 .NET Framework 4.x 自带的那个；用 `powershell.exe`（5.1）而非 pwsh 7 执行 |
| 产物被杀软删除/隔离 | 注入类 exe 的正常误报；把输出目录加入白名单，并按 README 的 SHA256 核对 |
| 运行后连不上 OneBot 端 | 先跑 `tools\doctor.ps1` 核对企微/微灵版本与配置，再查 `onebot\REPORT.md` 的排错节 |

改造原理、验证证据与已知限制见 [`onebot/REPORT.md`](../onebot/REPORT.md)；
补丁细节与版本适配记录见 [`onebot/tools/PATCH_NOTES.md`](../onebot/tools/PATCH_NOTES.md)。
