# ARCHIVE —— 已移出版本库的逆向中间产物

本仓库曾经把逆向分析过程中的大量中间产物直接提交进 Git，包括反编译大文件、解密中间结果和
一次性探针脚本。这带来三个问题：

1. **体积**：`native/bin/*.dll` 约 15.6 MB，且永久留在 Git 历史里；
2. **合规**：`decrypted_keys.txt` 这类文件名在公开仓库里容易被扫描器盯上（已核查：不含真实凭据）；
3. **噪音**：`MainWindow.cs`（922 KB）等单文件反编译产物占满 diff，真正的结论文档反而被淹没。

自 2026-11 起，以下内容已从工作区**和全部提交历史**中清除（`git filter-branch`），
只保留结论性文档与可复现工具。重写后仓库 `.git` 从 16.95 MiB 降到 **0.43 MiB**，
最新提交里再没有任何超过 120 KB 的二进制文件；`v1.11.0` 标签也已同步指向重写后的提交。
原始文件保存在维护者本地归档目录，不在 GitHub 上。

> 表中「原路径」指清理时的旧目录布局；后来旧版内容整体移到了 `legacy/` 下
> （如 `src/WeComSever/` → `legacy/src/WeComSever/`），见 [`legacy/README.md`](../legacy/README.md)。

> GitHub 服务端的旧对象回收与语言统计重算由平台异步完成，可能滞后于 clone 体积的变化。

## 移出的内容

| 原路径 | 大小 | 内容 |
| --- | --- | --- |
| `native/bin/Helper_5.0.0.6008.dll` | 10,254,848 B | 原生 hook 核心（原作者产物） |
| `native/bin/Loader.dll` | 5,771,776 B | 原生注入器（原作者产物） |
| `onebot/analysis/MainWindow.cs` | 944,172 B | 1.11.0 反编译主窗口 |
| `onebot/analysis/WeComBridgeRuntime.cs` | 247,889 B | 1.11.0 反编译桥接运行时 |
| `onebot/analysis/ConfigManager.cs` 等 | ~1 MB | 1.11.0 其它反编译源码 |
| `onebot/analysis/decrypted_keys.txt` | 211,936 B | 解密中间结果（无真实凭据） |
| `onebot/analysis/offsets*.json` | ~10 KB | 1.11.0 偏移表（已内嵌进 `tools/doctor.ps1`） |
| `onebot/docs/ref_outline.txt` / `ref_compact.txt` / `doc_text.txt` | ~430 KB | 对接文档提取中间文本 |
| `onebot/analysis/*.py`、`onebot/tools/*Probe*.cs` 等 | 数十个小文件 | 一次性探针（含 0 字节空文件） |
| `src/WeComSever/app.ico` | 1,081,406 B | 程序图标（二进制，可从原 exe 重新导出） |
| `src/WeComSever/qiling.ico` | 1,081,406 B | 清洁设置窗口图标（同样从原 exe 重新导出） |
| `src/WeComSever/*.compressed` | ~1 MB | Costura 嵌入的第三方 DLL（Newtonsoft/Spectre/System.Web.Http 等，许可证不属于本项目，不宜再分发） |

## 知识去了哪里

- **版本 / DLL / 偏移校验** → `tools/doctor.ps1`（一条命令输出检查表）
- **改造原理、验证证据、已知限制** → `onebot/REPORT.md`
- **IL 补丁经验与坑** → `onebot/tools/PATCH_NOTES.md`
- **原生 DLL 偏移与调用约定** → [`legacy/docs/NATIVE_DLLS.md`](../legacy/docs/NATIVE_DLLS.md)
- **协议与架构** → [`legacy/docs/PROTOCOL.md`](../legacy/docs/PROTOCOL.md)、
  [`legacy/docs/ARCHITECTURE.md`](../legacy/docs/ARCHITECTURE.md)

> 如果确实需要某一版反编译源码或探针脚本，请在 issue 里说明用途，维护者可按需单独提供。

## 从源码重建时如何补齐被移出的资源

- `app.ico`、`qiling.ico` 与 `costura.*.dll.compressed`：用 ILSpy GUI 打开你本地的
  `微灵.exe`，「Save Resources」导出到 `legacy/src/WeComSever/`；否则 `微灵.csproj` 的
  `ApplicationIcon` / `EmbeddedResource` 会找不到文件（`legacy/src/` 本身因缺 XAML 已不可
  直接编译，见 [`legacy/docs/BUILD.md`](../legacy/docs/BUILD.md)）。
- 原生 DLL：见 [`legacy/native/README.md`](../legacy/native/README.md) 的 SHA256 与获取方式。
