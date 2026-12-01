# native —— 原生注入组件（不在 Git 仓库中分发）

微灵的 hook 能力全部在两个 x86 原生 DLL 里，`WeComConsoleServer.Core.WeComHelper` 只是 P/Invoke 封装：

| 文件 | 大小 | 角色 | SHA256 |
| --- | --- | --- | --- |
| `Loader.dll` | 5,771,776 B | 注入器 / socket 宿主。主程序 `LoadLibrary` 后按**固定偏移**取函数指针（19216 / 20096 / 20688 / 22528） | `CE4557BF449FD53078F2EAA9BECBF43B6F2BF40F16199E1A4BD6088AB233A65A` |
| `Helper_5.0.0.6008.dll` | 10,254,848 B | 注入到 `WXWork.exe` 的 hook 核心，**只适配企业微信 5.0.0.6008** | `038E16A76F6F29E4BB41A811585F027D5506AA1A50E3CD67381A38DCFDB58438` |

## 为什么不在仓库里

这两个 DLL 合计约 15.6 MB，而且是原作者的反编译/二进制产物，本项目没有再分发授权
（见 [`../NOTICE.md`](../../NOTICE.md)）。自 2026-11 起它们已从 **Git 历史**中一并清除，
仓库克隆体积因此从约 17 MB 降到 1 MB 以内。**请不要再通过 PR 把它们加回来。**

## 怎么获取

- **微灵 1.11.0 OneBot 改造版**（推荐）：不需要手动准备这两个文件。改造版 exe 自带依赖，
  直接从 [Release v1.11.0](https://github.com/kkk-yoyo/wecom-ling/releases/tag/v1.11.0)
  下载 `wecom-onebot-v11-binaries.zip` 即可。
- **微灵 v1.0.1.0 旧版**：需要这两个 DLL。请自备原作者的原始发布包（内含 `微灵.exe`、
  `Loader.dll`、`Helper_5.0.0.6008.dll`），把 DLL 与 `微灵.exe` 放到**同一目录**后运行。

下载后务必校验 SHA256（不要信任任何二次分发的 DLL）：

```powershell
Get-FileHash .\Loader.dll -Algorithm SHA256
Get-FileHash .\Helper_5.0.0.6008.dll -Algorithm SHA256
```

同一组校验值也记录在 [`../dist/README.md`](../dist/README.md) 与 [`../NOTICE.md`](../../NOTICE.md)。

## 版本兼容

Helper 与企微客户端**强绑定**：只匹配 5.0.0.6008；实测 4.0.0.6024 / 5.0.3.6005 /
5.0.12.6018 / 5.0.13.6005 均不可用。`Loader.dll` 的函数偏移与调用约定见
[`../docs/NATIVE_DLLS.md`](../docs/NATIVE_DLLS.md)。

> 排障第一步：运行 `pwsh tools/doctor.ps1`。它会读取企微版本、比对已知 build 表、
> 校验 DLL 是否存在及 SHA256 是否匹配，并列出期望偏移表。
