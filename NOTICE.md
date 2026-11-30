# NOTICE / 来源、授权分层与免责声明

本仓库同时包含 **本项目原创代码** 与 **反编译/第三方产物**。两者的授权状态不同，请勿混为一谈。
[`LICENSE`](LICENSE) 里的 MIT 条款**只覆盖本项目原创部分**。

## 1. 授权分层

| 路径 | 内容 | 授权 |
| --- | --- | --- |
| `onebot/src/`、`onebot/tools/`（`PatchOneBot.cs`、`build.ps1` 等）、`onebot/tests/`、`onebot/plugin_ai_approval/`、`bridge/`、`tools/`、`README.md`、`docs/`（`docs/original/` 除外） | 本项目编写的 OneBot shim、桥接层、测试、工具与文档 | **MIT**（见 [`LICENSE`](LICENSE)） |
| `src/WeComSever/` | 对原作者闭源程序「微灵」（程序集名 `WeComSever`，v1.0.1.0）的 `ilspycmd` 反编译产物（图标与 Costura 打包的第三方 DLL 资源已移出，见 `docs/ARCHIVE.md`） | **仅存档**，不随本项目授权；版权归原作者 |
| `docs/original/` | 原作者随包提供的 API 文档与说明 | **仅存档**，不随本项目授权；版权归原作者 |
| `native/` | 原生注入组件的说明与 SHA256（二进制本身已移出版本库） | 二进制版权归原作者，**本项目未获再分发授权** |
| `dist/` | 原始二进制的说明与哈希（二进制本身不在版本库） | 同上 |

不得把 `src/WeComSever/`、`docs/original/`、`native/bin/` 或 `dist/` 中的原作者产物当作 MIT 内容再分发。

即使原作者曾口头表示可以 MIT 开源（见 §3），反编译产物中仍嵌有第三方组件
（Costura 打包的 `Newtonsoft.Json`、`Spectre.Console`、`System.Web.Http`、nps、beego 等），
这些组件的许可证不属于原作者、也不属于本项目，因此**不能**整体套用 MIT。

为避免再分发这些第三方二进制，`src/WeComSever/*.compressed`（Costura 嵌入的 DLL）与
`src/WeComSever/app.ico`、`src/WeComSever/qiling.ico`（程序图标，各 1,081,406 B）已从版本库移除；
如需从源码重建，请从你本地的 `dist/微灵.exe` 用 ILSpy「Save Resources」重新导出（见 `docs/BUILD.md`）。

## 2. 来源与校验值

- `dist/微灵.exe`：原作者发布的原始二进制（FileVersion 1.0.1.0，界面显示 v1.0.3），未作任何修改。
  - SHA256：`92566528FAAE1E9D8920DDBDE42DEC907DE20B51309BB4BC8D66BB99D225D1EA`
- `native/bin/Loader.dll`：注入器，原包自带（**已移出版本库**，校验值保留）。
  - SHA256：`CE4557BF449FD53078F2EAA9BECBF43B6F2BF40F16199E1A4BD6088AB233A65A`
- `native/bin/Helper_5.0.0.6008.dll`：hook 核心，原包自带，只适配企业微信 5.0.0.6008（**已移出版本库**）。
  - SHA256：`038E16A76F6F29E4BB41A811585F027D5506AA1A50E3CD67381A38DCFDB58438`
- `src/WeComSever/`：用 `ilspycmd 9.1.0.7988` 对 `dist/微灵.exe` 反编译得到（命令见 `tools/decompile.ps1`）。
- `docs/original/`：原作者随包提供的 API 文档与说明。

原生二进制的获取方式与版本兼容说明见 [`native/README.md`](native/README.md)。

## 3. 授权状态

原作者已停止维护，并将二进制与文档打包交给本项目发起者。原作者当时的表态：

> 微灵我不做了，资料随便处理：可以逆向、修改、以 MIT 协议开源发布，源码和二进制都行。

在取得更明确的书面授权前：

- 反编译源码与原生二进制**仅供技术研究**，不视为已获再分发授权；
- 若原作者或第三方组件权利人提出异议，维护者将立即移除 `src/WeComSever/`、`native/`、`dist/` 中的对应内容；
- 本仓库新增内容（`onebot/` 原创部分、`bridge/`、`tools/`、文档）按 MIT 协议发布（见 `LICENSE`）。

## 4. 免责声明

本项目与腾讯公司无任何关联。企业微信 PC hook 属于非官方客户端行为，可能触发腾讯风控
（账号被要求身份验证、限制登录乃至封号）。使用者需自行承担全部风险，不得用于违法或商业用途。
