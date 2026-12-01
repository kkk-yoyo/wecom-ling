<#
.SYNOPSIS
    微灵 (WeComSever) 环境自检工具 —— 一条命令回答“我的环境能不能用”。

.DESCRIPTION
    检查企业微信客户端版本/位数、微灵主程序、原生 DLL 的 SHA256、Loader 偏移表、
    1.11.0 补丁结构与混淆字符串偏移表、config.ini 关键项、管理员权限与 Defender 状态，
    最后给出 PASS / WARN / FAIL 汇总、建议和 CI 可用的退出码。

    所有“版本 / SHA256 / 偏移量”知识均由本脚本内嵌，运行时不依赖即将移出版本库的
    onebot/analysis、onebot/tools 下的 *.py / *Probe*.cs / Dump*.cs / *.ps1 探针脚本。

.PARAMETER WeComExe
    企业微信 WXWork.exe 路径。不传时依次尝试：
      1. 注册表 HKCU\SOFTWARE\Tencent\WXWork、HKLM\SOFTWARE\WOW6432Node\Tencent\WXWork、
         HKLM\SOFTWARE\Tencent\WXWork 中的 Executable / InstallPath / WxLoaderPath；
      2. 常见安装路径（C:\Program Files (x86)\WXWork\WXWork.exe、
         C:\Program Files\WXWork\WXWork.exe、D:\Program Files\WXWork\WXWork.exe 等）。
    都找不到时会提示用本参数显式指定（不会崩溃）。

.PARAMETER DllDir
    存放原生 DLL 的目录，默认脚本相对路径 ..\legacy\native\bin。
    也可以指向包含 微灵.exe 的安装目录（此时只检查同目录 DLL）。

.PARAMETER WeComLingExe
    显式指定微灵主程序路径（微灵.exe / 微灵-OneBotV11-*.exe），其所在目录会一起扫描。

.PARAMETER Json
    只输出 JSON（UTF-8，机读），不打印表格，便于 CI / issue 模板收集。退出码语义不变。

.PARAMETER SelfTest
    运行内置自检（内嵌数据完整性、PE 解析器、INI 解析、JSON 往返、退出码逻辑等），
    不需要仓库外的任何文件，全部通过退出码为 0。

.PARAMETER NoColor
    关闭彩色输出（重定向到文件或 CI 建议使用）。

.PARAMETER SkipClientHash
    跳过对 WXWork.exe（约 285 MB）的 SHA256 计算，加快速度。
    注意：客户端 SHA256 是 1.11.0 路径“版本是否正确”的最强证据（build-info.json 记录了它）。

.NOTES
    数据来源（内嵌值出处，全部来自本仓库真实内容）：
      * legacy/docs/NATIVE_DLLS.md、legacy/native/README.md、NOTICE.md、README.md、legacy/dist/README.md
        —— Loader/Helper 的 SHA256、Loader 的 base+offset 入口表、已知不兼容的企微版本、
           微灵 v1.0.1.0 的原始 SHA256。
      * onebot/REPORT.md —— 1.11.0 原版/最终补丁版的尺寸与 SHA256、程序集身份、
           目标类型 WeComConsoleServer.Core.WxWebSocketClient 等。
      * onebot/tools/PATCH_NOTES.md —— 历史中间构建的 SHA256（已淘汰）、补丁结构演进。
      * onebot/analysis/offsets.json、offsets_bridge.json（由 extract_offsets*.py 生成，
        配合 decode_strings.py 使用）—— 1.11.0 混淆字符串表的字节偏移（不是 RVA/字段偏移）。
      * onebot/tools/check_output_32.ps1、invoke_probe.ps1、jit_verify32.ps1
        —— 1.11.0 补丁后目标类型的结构期望（方法 186 / 字段 72 / 嵌套 9 / 属性 3 / 事件 1 / 接口 1）。
      * onebot/smoke/dll/<hash>/build-info.json —— 1.11.0 运行集的 client_sha256、
        msimg32.dll（proxy）与 WeComBridge.dll（core）的 SHA256。
      * 本仓库中的 exe/dll 实测值（Get-FileHash，2026-11-30 计算）：
        微灵-OneBotV11-1.11.0.exe、微灵1.11.0_免卡密.exe、dll/*.dll、legacy/native/bin/*.dll。

    已知限制（重要）：
      * 只做静态自检，不注入、不联网、不启动企微；hook 是否真正成功需实机运行确认。
      * Loader.dll 是加壳/异常节表镜像（多数节 RawSize=0），无法从文件按 RVA 校验
        base+offset 处的机器码，只能以 SHA256 身份匹配为准，脚本会明确标注“未校验”。
      * offsets.json / offsets_bridge.json 是 1.11.0 混淆字符串表（50,232 字节 blob）的
        字节偏移，不是 RVA，也不是字段偏移；脚本只对“内嵌表完整性”做校验。
      * 企微客户端 exe 体积大，默认参与 SHA256（可用 -SkipClientHash 跳过）；安装包、日志、
        docx 不扫描。
      * PE 位数解析为纯字节实现，不依赖 System.Reflection.Metadata（该类型在部分
        Windows PowerShell 5.1 / pwsh 中不可用）。
      * 脚本同时兼容 Windows PowerShell 5.1 与 PowerShell 7+，输出中文（文件为 UTF-8 with BOM）。

    退出码：
      0 = 全部 PASS / INFO / SKIP（跳过项不影响结论）
      1 = 存在 WARN
      2 = 存在 FAIL

.EXAMPLE
    .\tools\doctor.ps1
    默认自检（自动探测企微、默认 DLL 目录 ..\legacy\native\bin）。

.EXAMPLE
    .\tools\doctor.ps1 -WeComExe 'D:\Program Files\WXWork\WXWork.exe' -Json
    输出机读 JSON，便于 CI 判断。

.EXAMPLE
    .\tools\doctor.ps1 -SelfTest
    只跑脚本内置自检。
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$WeComExe,
    [string]$DllDir,
    [string]$WeComLingExe,
    [switch]$Json,
    [switch]$SelfTest,
    [switch]$NoColor,
    [switch]$SkipClientHash
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$script:ScriptVersion = '1.0.0'
$script:JsonMode = [bool]$Json
$script:NoColorMode = [bool]$NoColor
$script:Results = New-Object System.Collections.ArrayList
$script:Advice = New-Object System.Collections.ArrayList
$script:HashCache = @{}
$script:PrintedCategories = @{}
$script:IsAdmin = $false

$script:ScriptPath = $MyInvocation.MyCommand.Path
$script:ScriptDir = $PSScriptRoot
if ([string]::IsNullOrEmpty($script:ScriptDir)) {
    if (-not [string]::IsNullOrEmpty($script:ScriptPath)) {
        $script:ScriptDir = Split-Path -Parent $script:ScriptPath
    } else {
        $script:ScriptDir = (Get-Location).Path
    }
}
$script:RepoRoot = Split-Path -Parent $script:ScriptDir

# ===========================================================================
# 内嵌知识库（数据来源见文件头 .NOTES）
# ===========================================================================

# 已知企微客户端 build 表（README.md / legacy/docs/NATIVE_DLLS.md / legacy/docs/ARCHITECTURE.md）
$script:KnownBuilds = @(
    [pscustomobject][ordered]@{
        Version = '5.0.0.6008'
        Path    = '旧版原生（微灵 v1.0.1.0）'
        Arch    = 'x86'
        Verdict = '支持'
        Note    = '配合 Loader.dll + Helper_5.0.0.6008.dll；Helper 只适配此版本'
    },
    [pscustomobject][ordered]@{
        Version = '5.0.13.6005'
        Path    = 'OneBot 改造版（微灵 v1.11.0）'
        Arch    = 'x86'
        Verdict = '支持（仅 1.11.0 路径）'
        Note    = '配合 微灵-OneBotV11-1.11.0.exe + 1.11.0 dll 运行集；对旧版 Helper_5.0.0.6008 不兼容'
    },
    [pscustomobject][ordered]@{
        Version = '5.0.3.6005'
        Path    = '非目标版本'
        Arch    = 'x86'
        Verdict = '已知不兼容'
        Note    = 'Helper_5.0.0.6008 实机测试不兼容（legacy/docs/NATIVE_DLLS.md）'
    },
    [pscustomobject][ordered]@{
        Version = '5.0.12.6018'
        Path    = '非目标版本'
        Arch    = 'x86'
        Verdict = '已知不兼容'
        Note    = 'Helper_5.0.0.6008 实机测试不兼容（legacy/docs/NATIVE_DLLS.md）'
    },
    [pscustomobject][ordered]@{
        Version = '4.0.0.6024'
        Path    = '非目标版本'
        Arch    = 'x86'
        Verdict = '已知不兼容'
        Note    = 'Helper_5.0.0.6008 实机测试不兼容（legacy/docs/NATIVE_DLLS.md）'
    }
)

# 已知微灵主程序（NOTICE.md / onebot/REPORT.md / PATCH_NOTES.md + 实测 SHA256）
$script:KnownPrograms = @(
    [pscustomobject][ordered]@{
        Sha     = '92566528FAAE1E9D8920DDBDE42DEC907DE20B51309BB4BC8D66BB99D225D1EA'
        Size    = 15920128
        Version = '1.0.1.0'
        Label   = '微灵 v1.0.1.0 原版（旧版原生）'
        Verdict = '可配合企微 5.0.0.6008'
        Kind    = 'old-native'
    },
    [pscustomobject][ordered]@{
        Sha     = '3A54DF0E9B44889796B7A2E806018F963E97847F1B01A31869BBE633BB96DED8'
        Size    = 51494912
        Version = '1.11.0.0'
        Label   = '微灵-OneBotV11-1.11.0.exe（最终补丁版）'
        Verdict = '可配合企微 5.0.13.6005（OneBot v11）'
        Kind    = 'onebot-patched'
    },
    [pscustomobject][ordered]@{
        Sha     = '4F2954A7149B318B4A69F7D407302EAED67A2911F27084C289DD35BF0F5BA24A'
        Size    = 51472896
        Version = '1.11.0.0'
        Label   = '微灵1.11.0_免卡密.exe（未打补丁原版）'
        Verdict = 'OneBot 改造前底包，不能直接用于 v11'
        Kind    = 'onebot-original'
    },
    [pscustomobject][ordered]@{
        Sha     = '55EBAF294092476813ADF416D8121D0707EE8C44631EC42C680AA426F2EC9861'
        Size    = 51417600
        Version = '1.11.0.0'
        Label   = '历史补丁构建 A（已淘汰，delete 策略）'
        Verdict = '已被最终版替换，不要再分发'
        Kind    = 'superseded'
    },
    [pscustomobject][ordered]@{
        Sha     = '66B6143C21000C0A0CA5A3F62DFFE465EA7D1A3941635362E487D16146A5D648'
        Size    = 51488768
        Version = '1.11.0.0'
        Label   = '历史补丁构建 B（已淘汰，additive 中间版）'
        Verdict = '已被最终版替换，不要再分发'
        Kind    = 'superseded'
    }
)

# 已知原生 DLL（legacy/docs/NATIVE_DLLS.md + 实测）
$script:KnownDlls = @(
    [pscustomobject][ordered]@{
        Name         = 'Loader.dll'
        Aliases      = @('WxWorkLoader_5.0.0.6008.dll', 'WxWorkLoader_5.0.3.6005.dll')
        Size         = 5771776
        Sha          = 'CE4557BF449FD53078F2EAA9BECBF43B6F2BF40F16199E1A4BD6088AB233A65A'
        Label        = '原生 Loader（x86，base+offset 导出 4 个入口）'
        ExpectClient = '5.0.0.6008'
        Note         = 'Loader 自身与客户端版本弱绑定；必须与 微灵.exe 同目录'
    },
    [pscustomobject][ordered]@{
        Name         = 'Helper_5.0.0.6008.dll'
        Aliases      = @('WxWorkHelper_5.0.0.6008.dll')
        Size         = 10254848
        Sha          = '038E16A76F6F29E4BB41A811585F027D5506AA1A50E3CD67381A38DCFDB58438'
        Label        = '原生 Helper（x86，只适配企微 5.0.0.6008）'
        ExpectClient = '5.0.0.6008'
        Note         = '版本强绑定：4.0.0.6024 / 5.0.3.6005 / 5.0.12.6018 / 5.0.13.6005 均不兼容'
    },
    [pscustomobject][ordered]@{
        Name         = 'WxWorkHelper_5.0.3.6005.dll'
        Aliases      = @()
        Size         = 16017522
        Sha          = 'AE8D47479F12591860C41FB5EA29E947FBEDD15490B899E13EC4BCE18B55E10A'
        Label        = 'WxWorkHelper 5.0.3.6005 运行库'
        ExpectClient = '5.0.3.6005'
        Note         = '非目标客户端版本，仅作识别用'
    }
)

# Loader.dll 导出入口：模块句柄 + offset（= RVA）（legacy/docs/NATIVE_DLLS.md:16-23）
# 按版本分组：这一组属于旧版原生路径（微灵 v1.0.1.0 + 企微 5.0.0.6008 + Helper_5.0.0.6008）。
$script:LoaderOffsets = @(
    [pscustomobject][ordered]@{ Version = '1.0.1.0'; Offset = 19216; Name = 'InitializeWeChatSocket'; Signature = 'bool InitWeChatSocket(AcceptCb, RecvCb, CloseCb)' },
    [pscustomobject][ordered]@{ Version = '1.0.1.0'; Offset = 20096; Name = 'OpenWechatMutexTwo';     Signature = 'void InjectWeChatMultiOpen(string dllPath, string weChatExePath)' },
    [pscustomobject][ordered]@{ Version = '1.0.1.0'; Offset = 20688; Name = 'InjectWeChatPid';       Signature = 'void InjectWeChatPid(int pid, string dllPath)' },
    [pscustomobject][ordered]@{ Version = '1.0.1.0'; Offset = 22528; Name = 'SendMessage';           Signature = 'bool WxSendMessage(int client, string message)' }
)

# 1.11.0 混淆字符串表字节偏移（onebot/analysis/offsets.json 与 offsets_bridge.json）
# 注意：不是 RVA、不是字段偏移；供 decode_strings.py 从 50,232 字节资源 blob 中取字符串。
$script:ObfStringMainText = '1386,1620,1912,1936,1972,2002,2028,2040,2066,2090,2112,2136,2164,2174,2192,2228,2266,2294,2324,2358,2400,2444,2478,2500,2518,2548,2590,2628,2662,2694,2732,2782,2822,2858,2902,2962,3006,3048,3076,3112,3154,3224,3240,3288,3304,3332,3354,3374,3394,3434,3446,3470,3502,3518,3538,3560,3566,3620,3666,3720,3790,3836,3890,3940,3992,4002,4020,4030,4050,4062,4084,4122,4130,4154,4184,4210,4236,4248,4258,4268,4276,4286,4296,4334,4370,4422,4438,4476,4582,4712,4738,4772,4796,4822,4838,4854,4862,4874,4892,4908,4938,4980,5008,5038,5046,5080,5122,5162,5200,5222,5242,5264,5284,5296,5314,5384,5396,5432,5458,5484,5490,5504,5520,5540,5574,5612,5662,5706,5762,5798,5806,5842,5870,5894,5914,5988,6000,6022,6164,6198,6342,6504,6554,6586,6610,6626,6642,6666,6702,6738,6774,6796,6826,6858,6952,6972,6998,7008,7026,7074,7090,7102,7146,7180,7190,7200,7218,7246,7252,7282,7310,7356,7364,7388,7404,7426,7484,7500,7574,7622,7642,7660,7728,7758,7776,7800,7816,7870,7912,7932,7952,7990,7998,8038,8108,8124,8194,8214,8240,8400,8434,8458,8470,8482,8528,8576,8618,8646,8696,8732,8778,8818,8838,8880,8896,8922,8988,9012,9030,9060,9108,9134,9160,9182,9204,9210,9238,9260,9280,9296,9328,9352,9382,9406,9428,9462,9510,9574,9590,9618,9642,9690,9714,9726,9760,9796,9818,9846,9874,9900,9978,10000,10046,10074,10100,10114,10148,10202,10222,10242,10276,10356,10382,10390,10406,10442,10658,10916,10940'
$script:ObfStringBridgeText = '6610,12488,12524,14426,15076,15814,15834,16382,18400,18420,18438,18454,18470,18488,18504,19518,19732,20032,20574,20668,20776,20856,20892,20910,20950,20958,20990,21012,21026,21036,21070,21092,21114,21142,21194,21240,21256,21276,21286,21374,21458,21468,21492,21542,21560,21588,21608,21642,21706,21720,21754,21768,21788,21804,21820,21838,21898,21928,21944,21980,22014,22038,22082,22102,22118,22180,22192,22230,22254,22276,22300,22318,22334,22362,22374,22386,22410,22424,22442,22464,22498,22508,22540,22584,22604,22630,22644,22664,22700,22738,22768,22790,22812,22838,22864,22876,22890,22904,22920,22948,22974,22994,23052,23086,23106,23136,23150,23168,23190,23202,23226,23278,23326,23344,23376,23398,23416,23446,23460,23484,23500,23516,23544,23610,23638,23674,23712,23744,23770,23790,23826,23838,23866,23876,23886,23952,24036,24120'
$script:ObfStringBlobSize = 50232

# 1.11.0 补丁结构期望（onebot/REPORT.md + onebot/tools/check_output_32.ps1:40-41）
$script:PatchExpectations = [ordered]@{
    TypeName        = 'WeComConsoleServer.Core.WxWebSocketClient'
    Methods         = 186   # GetMethods(184) + GetConstructors(2)
    Fields          = 72
    NestedTypes     = 9
    Properties      = 3     # IsConnected / StatusText / StatusBackground
    Events          = 1     # StatusChanged
    Interfaces      = 1     # IDisposable
    IsPublic        = $true
    IsSealed        = $true
    OriginalTypes   = 537
    ResourceCount   = 4
    ResourceSizes   = @(256, 49442954, 4552, 50232)
    AdditiveMethods = 177   # 90 原有 + 87 ob_*
}

# 1.11.0 运行集身份（onebot/smoke/dll/951a.../build-info.json + 实测）
$script:BuildInfoV111 = [ordered]@{
    ClientVersion = '5.0.13.6005'
    ClientSha256  = '9F7DCB2A085C9A379ADBC9A3375D6D314F6CF101F2517B211F1902A261C9F242'
    Architecture  = 'x86'
    EntryDll      = 'msimg32.dll'
    EntrySha256   = '05EB5FFA03C8B7A5C0697FBFAA9FA6C261317424F2A87CCF27DAF074F01C2363'
    CoreDll       = 'WeComBridge.dll'
    CoreSha256    = '10451D5F91A2A19445F7D5501BC867652A44AAD7BF8989D71FD75A8418595088'
    InjectExe     = 'wecom_inject.exe'
    InjectSha256  = '96199A8F60DBE5A51DDA29FE0C947A6CE92846E92C22A61FB5EC119B85CBCD24'
    Validation    = 'compiled; actual client message flow not implied'
}

# 已知不兼容组合（legacy/docs/NATIVE_DLLS.md:35）
$script:HelperIncompatibleClients = @('4.0.0.6024', '5.0.3.6005', '5.0.12.6018', '5.0.13.6005')

# 分类顺序（输出/汇总用）
$script:CategoryOrder = @(
    '环境',
    '企微客户端',
    '已知 build 表',
    '微灵主程序',
    '原生 DLL',
    '偏移量/补丁结构',
    '配置/完整性',
    '兼容性判定'
)

# ===========================================================================
# 通用工具函数（PowerShell 5.1 / 7 双兼容，不依赖外部模块）
# ===========================================================================

function Get-DoctorDisplayWidth {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return 0 }
    $width = 0
    foreach ($ch in $Text.ToCharArray()) {
        $code = [int]$ch
        if (($code -ge 0x1100 -and $code -le 0x115F) -or
            ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
            ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
            ($code -ge 0xF900 -and $code -le 0xFAFF) -or
            ($code -ge 0xFE30 -and $code -le 0xFE4F) -or
            ($code -ge 0xFF00 -and $code -le 0xFF60) -or
            ($code -ge 0xFFE0 -and $code -le 0xFFE6)) {
            $width += 2
        } elseif ($code -eq 9) {
            $width += 4
        } else {
            $width += 1
        }
    }
    return $width
}

function Format-DoctorPadRight {
    param([string]$Text, [int]$Width)
    if ($null -eq $Text) { $Text = '' }
    $dw = Get-DoctorDisplayWidth $Text
    if ($dw -ge $Width) { return $Text }
    return $Text + (' ' * ($Width - $dw))
}

function Cut-DoctorText {
    param([string]$Text, [int]$MaxWidth)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    if ($MaxWidth -le 3) { return '' }
    if ((Get-DoctorDisplayWidth $Text) -le $MaxWidth) { return $Text }
    $sb = New-Object System.Text.StringBuilder
    $w = 0
    foreach ($ch in $Text.ToCharArray()) {
        $cw = Get-DoctorDisplayWidth ([string]$ch)
        if (($w + $cw) -gt ($MaxWidth - 3)) { break }
        [void]$sb.Append($ch)
        $w += $cw
    }
    [void]$sb.Append('...')
    return $sb.ToString()
}

function Write-DoctorLine {
    param([string]$Text, [string]$Color = 'Gray')
    if ($script:JsonMode) { return }
    if ($script:NoColorMode) {
        Write-Host $Text
    } else {
        Write-Host $Text -ForegroundColor $Color
    }
}

function Get-DoctorColorForStatus {
    param([string]$Status)
    switch ($Status) {
        'PASS' { return 'Green' }
        'WARN' { return 'Yellow' }
        'FAIL' { return 'Red' }
        'INFO' { return 'Cyan' }
        'SKIP' { return 'DarkGray' }
        default { return 'Gray' }
    }
}

function Add-DoctorResult {
    param(
        [string]$Category,
        [string]$Item,
        [string]$Status,
        [string]$Detail
    )
    $row = [pscustomobject][ordered]@{
        Category = $Category
        Item     = $Item
        Status   = $Status
        Detail   = $Detail
    }
    [void]$script:Results.Add($row)
}

function Add-DoctorAdvice {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    foreach ($existing in $script:Advice) {
        if ($existing -eq $Text) { return }
    }
    [void]$script:Advice.Add($Text)
}

function Write-DoctorResultsTable {
    param([string]$Category)
    if ($script:JsonMode) { return }
    if ($script:PrintedCategories.ContainsKey($Category)) { return }
    $script:PrintedCategories[$Category] = $true

    $rows = @($script:Results | Where-Object { $_.Category -eq $Category })
    if ($rows.Count -eq 0) { return }

    $width = 118
    try {
        $consoleWidth = $Host.UI.RawUI.WindowSize.Width
        if ($consoleWidth -ge 100) { $width = [Math]::Min([int]$consoleWidth, 150) }
    } catch { }

    $itemWidth = 22
    foreach ($row in $rows) {
        $dw = Get-DoctorDisplayWidth $row.Item
        if ($dw -gt $itemWidth) { $itemWidth = $dw }
    }
    if ($itemWidth -gt 34) { $itemWidth = 34 }
    $detailWidth = $width - 4 - 2 - $itemWidth - 2
    if ($detailWidth -lt 30) { $detailWidth = 30 }

    $index = [array]::IndexOf($script:CategoryOrder, $Category) + 1
    $total = $script:CategoryOrder.Count
    Write-DoctorLine ''
    Write-DoctorLine ('== [{0}/{1}] {2} ==' -f $index, $total, $Category) 'Cyan'
    Write-DoctorLine ((Format-DoctorPadRight '状态' 4) + '  ' + (Format-DoctorPadRight '检查项' $itemWidth) + '  说明') 'DarkGray'
    Write-DoctorLine ('-' * [Math]::Min($width, (4 + 2 + $itemWidth + 2 + $detailWidth))) 'DarkGray'
    foreach ($row in $rows) {
        $statusText = Format-DoctorPadRight $row.Status 4
        $itemText = Format-DoctorPadRight (Cut-DoctorText $row.Item ($itemWidth + 4)) $itemWidth
        $detailText = Cut-DoctorText $row.Detail $detailWidth
        $line = $statusText + '  ' + $itemText + '  ' + $detailText
        $color = Get-DoctorColorForStatus $row.Status
        if ($script:NoColorMode) {
            Write-Host $line
        } else {
            Write-Host $line -ForegroundColor $color
        }
    }
}

function Format-DoctorBytes {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
    return ('{0} B' -f $Bytes)
}

function Get-DoctorFullPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    try { return [IO.Path]::GetFullPath($Path) } catch { return $Path }
}

function Get-DoctorNormalizedVersion {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return '' }
    $match = [regex]::Match($Text, '\d+(?:\.\d+){1,3}')
    if ($match.Success) { return $match.Value }
    return ''
}

function Get-DoctorFileSha256 {
    param([string]$Path)
    try {
        $item = Get-Item -LiteralPath $Path -ErrorAction Stop
        $hash = Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop
        return [pscustomobject][ordered]@{
            Ok     = $true
            Hash   = ([string]$hash.Hash).ToUpperInvariant()
            Length = [long]$item.Length
            Error  = ''
        }
    } catch {
        return [pscustomobject][ordered]@{
            Ok     = $false
            Hash   = ''
            Length = [long]0
            Error  = $_.Exception.Message
        }
    }
}

function Get-DoctorFileSha256Cached {
    param([string]$Path)
    $full = Get-DoctorFullPath $Path
    $key = $full.ToLowerInvariant()
    if ($script:HashCache.ContainsKey($key)) { return $script:HashCache[$key] }
    $info = Get-DoctorFileSha256 -Path $full
    $script:HashCache[$key] = $info
    return $info
}

function Get-DoctorFileVersionInfo {
    param([string]$Path)
    try {
        $item = Get-Item -LiteralPath $Path -ErrorAction Stop
        return [pscustomobject][ordered]@{
            FileVersion      = [string]$item.VersionInfo.FileVersion
            ProductVersion   = [string]$item.VersionInfo.ProductVersion
            FileDescription  = [string]$item.VersionInfo.FileDescription
            Size             = [long]$item.Length
        }
    } catch {
        return $null
    }
}

function Get-DoctorKnownBuild {
    param([string]$Version)
    if ([string]::IsNullOrWhiteSpace($Version)) { return $null }
    foreach ($build in $script:KnownBuilds) {
        if ($build.Version -eq $Version) { return $build }
    }
    return $null
}

function Get-DoctorKnownProgramByHash {
    param([string]$Hash)
    if ([string]::IsNullOrWhiteSpace($Hash)) { return $null }
    foreach ($prog in $script:KnownPrograms) {
        if ($prog.Sha -eq $Hash) { return $prog }
    }
    return $null
}

function Get-DoctorKnownDllByHash {
    param([string]$Hash)
    if ([string]::IsNullOrWhiteSpace($Hash)) { return $null }
    foreach ($dll in $script:KnownDlls) {
        if ($dll.Sha -eq $Hash) { return $dll }
    }
    return $null
}

function Get-DoctorKnownDllByName {
    param([string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
    foreach ($dll in $script:KnownDlls) {
        if ($dll.Name -ieq $Name) { return $dll }
        foreach ($alias in $dll.Aliases) {
            if ($alias -ieq $Name) { return $dll }
        }
    }
    return $null
}

function ConvertFrom-DoctorIniText {
    param([string]$Text)
    $result = [ordered]@{}
    if ([string]::IsNullOrEmpty($Text)) { return $result }
    foreach ($line in ($Text -split "`r?`n")) {
        $trim = $line.Trim()
        if ($trim.Length -eq 0) { continue }
        if ($trim.StartsWith(';') -or $trim.StartsWith('#') -or $trim.StartsWith('[')) { continue }
        $eq = $trim.IndexOf('=')
        if ($eq -lt 1) { continue }
        $key = $trim.Substring(0, $eq).Trim()
        $value = $trim.Substring($eq + 1).Trim()
        if ($key.Length -gt 0) { $result[$key] = $value }
    }
    return $result
}

function Read-DoctorIniFile {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    # config.ini 含 GBK 中文注释，键/值均为 ASCII；用 ISO-8859-1 逐字节映射，
    # 避免 PowerShell 7 缺少 GBK(936) 编码提供程序时抛异常。
    $text = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
    return ConvertFrom-DoctorIniText -Text $text
}

# --- PE 解析（纯字节实现，不依赖 System.Reflection.Metadata）-----------------

function Convert-DoctorRvaToFileOffset {
    param($Sections, [uint32]$Rva)
    if ($null -eq $Sections) { return [long]-1 }
    foreach ($section in $Sections) {
        $virtualSize = [uint32]$section.VirtualSize
        $rawSize = [uint32]$section.RawSize
        $size = [Math]::Max($virtualSize, $rawSize)
        if ($size -eq 0) { continue }
        $start = [uint32]$section.VirtualAddress
        if ($Rva -ge $start -and $Rva -lt ($start + $size)) {
            if ($rawSize -eq 0 -or [uint32]$section.RawPointer -eq 0) { return [long]-1 }
            $delta = [long]$Rva - [long]$start
            if ($delta -ge [long]$rawSize) { return [long]-1 }
            return ([long]$section.RawPointer + $delta)
        }
    }
    return [long]-1
}

function Get-DoctorPeInfo {
    param(
        [string]$Path,
        [byte[]]$Bytes
    )
    $stream = $null
    $reader = $null
    try {
        if ($null -ne $Bytes) {
            $stream = [IO.MemoryStream]::new($Bytes)
        } else {
            if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
            $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        }
        if ($stream.Length -lt 64) { return $null }
        $reader = [IO.BinaryReader]::new($stream)

        $stream.Position = 0x3C
        $lfanew = $reader.ReadInt32()
        if ($lfanew -lt 0 -or ($lfanew + 24) -gt $stream.Length) { return $null }
        $stream.Position = $lfanew
        if ($reader.ReadUInt32() -ne 0x00004550) { return $null }

        $machine = $reader.ReadUInt16()
        $numberOfSections = $reader.ReadUInt16()
        [void]$reader.ReadUInt32()
        [void]$reader.ReadUInt32()
        [void]$reader.ReadUInt32()
        $sizeOfOptionalHeader = $reader.ReadUInt16()
        $characteristics = $reader.ReadUInt16()

        $optionalStart = $lfanew + 24
        $stream.Position = $optionalStart
        $optionalMagic = $reader.ReadUInt16()
        $isPe32Plus = ($optionalMagic -eq 0x020B)
        $isPe32 = ($optionalMagic -eq 0x010B)
        if (-not ($isPe32Plus -or $isPe32)) { return $null }

        $dotNetDirectoryStart = $optionalStart + 96
        if ($isPe32Plus) { $dotNetDirectoryStart = $optionalStart + 112 }
        $clrRva = [uint32]0
        $clrSize = [uint32]0
        if (($dotNetDirectoryStart + 14 * 8 + 8) -le $stream.Length) {
            $stream.Position = $dotNetDirectoryStart + 14 * 8
            $clrRva = $reader.ReadUInt32()
            $clrSize = $reader.ReadUInt32()
        }

        $sectionStart = $optionalStart + $sizeOfOptionalHeader
        $sections = @()
        for ($i = 0; $i -lt $numberOfSections; $i++) {
            $position = $sectionStart + $i * 40
            if (($position + 40) -gt $stream.Length) { break }
            $stream.Position = $position
            $nameBytes = $reader.ReadBytes(8)
            $sectionName = ([Text.Encoding]::ASCII.GetString($nameBytes)).Trim([char]0)
            $virtualSize = $reader.ReadUInt32()
            $virtualAddress = $reader.ReadUInt32()
            $rawSize = $reader.ReadUInt32()
            $rawPointer = $reader.ReadUInt32()
            $sections += [pscustomobject][ordered]@{
                Name           = $sectionName
                VirtualSize    = $virtualSize
                VirtualAddress = $virtualAddress
                RawSize        = $rawSize
                RawPointer     = $rawPointer
            }
        }

        $isDotNet = ($clrRva -ne 0 -and $clrSize -ne 0)
        $corFlags = [uint32]0
        if ($isDotNet) {
            try {
                $corOffset = Convert-DoctorRvaToFileOffset -Sections $sections -Rva $clrRva
                if ($corOffset -ge 0 -and ($corOffset + 20) -le $stream.Length) {
                    $stream.Position = $corOffset + 16
                    $corFlags = $reader.ReadUInt32()
                }
            } catch { }
        }

        $machineName = switch ($machine) {
            0x014C { 'x86' }
            0x8664 { 'x64' }
            0x01C4 { 'ARM' }
            0xAA64 { 'ARM64' }
            0x0200 { 'IA64' }
            default { ('unknown(0x{0:X4})' -f $machine) }
        }

        return [pscustomobject][ordered]@{
            IsPe               = $true
            Machine            = $machine
            MachineName        = $machineName
            NumberOfSections   = $numberOfSections
            OptionalMagic      = $optionalMagic
            IsPe32Plus         = $isPe32Plus
            Characteristics    = $characteristics
            IsDotNet           = $isDotNet
            CorFlags           = $corFlags
            ClrDirectoryRva    = $clrRva
            ClrDirectorySize   = $clrSize
            IsIlOnly           = (($isDotNet) -and (($corFlags -band 0x1) -ne 0))
            Is32BitRequired    = (($isDotNet) -and (($corFlags -band 0x2) -ne 0))
            Is32BitPreferred   = (($isDotNet) -and (($corFlags -band 0x20000) -ne 0))
            Sections           = $sections
        }
    } catch {
        return $null
    } finally {
        if ($null -ne $reader) { try { $reader.Dispose() } catch { } }
        elseif ($null -ne $stream) { try { $stream.Dispose() } catch { } }
    }
}

function Get-DoctorBitnessLabel {
    param($PeInfo)
    if ($null -eq $PeInfo) { return '未知（无法解析 PE 头）' }
    if ($PeInfo.IsDotNet) {
        if ($PeInfo.Is32BitRequired) { return 'x86（32BITREQUIRED）' }
        if ($PeInfo.Is32BitPreferred) { return 'AnyCPU（首选32位）' }
        if ($PeInfo.IsIlOnly) { return 'AnyCPU' }
        return '未知（.NET 但 CorFlags=0x{0:X}）' -f $PeInfo.CorFlags
    }
    switch ($PeInfo.Machine) {
        0x014C { return 'x86' }
        0x8664 { return 'x64' }
        0x01C4 { return 'ARM' }
        0xAA64 { return 'ARM64' }
        0x0200 { return 'IA64' }
        default { return ('未知（Machine=0x{0:X4}）' -f $PeInfo.Machine) }
    }
}

# --- 路径/注册表探测 -------------------------------------------------------

function Add-DoctorCandidate {
    param($List, $Seen, [string]$Path, [string]$Source)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $full = ''
    try { $full = [IO.Path]::GetFullPath($Path) } catch { return }
    $key = $full.ToLowerInvariant()
    if ($Seen.ContainsKey($key)) { return }
    $Seen[$key] = $true
    [void]$List.Add([pscustomobject][ordered]@{ Path = $full; Source = $Source })
}

function Resolve-DoctorWeComExe {
    param([string]$Explicit)

    $candidates = New-Object System.Collections.ArrayList
    $seen = @{}

    if (-not [string]::IsNullOrWhiteSpace($Explicit)) {
        # 用户显式指定时不再自动探测：路径不对就是错，避免“悄悄回退到别的安装”造成误判
        $explicitFull = Get-DoctorFullPath $Explicit
        $explicitFile = $explicitFull
        if (Test-Path -LiteralPath $explicitFull -PathType Container) {
            $explicitFile = Join-Path $explicitFull 'WXWork.exe'
        }
        $explicitExists = Test-Path -LiteralPath $explicitFile -PathType Leaf
        return [pscustomobject][ordered]@{
            Found    = $explicitExists
            Path     = $(if ($explicitExists) { $explicitFile } else { '' })
            Source   = '-WeComExe'
            Tried    = @($explicitFile)
            Explicit = $true
        }
    }

    $registryPaths = @(
        'HKCU:\SOFTWARE\Tencent\WXWork',
        'HKLM:\SOFTWARE\WOW6432Node\Tencent\WXWork',
        'HKLM:\SOFTWARE\Tencent\WXWork',
        'HKCU:\SOFTWARE\WOW6432Node\Tencent\WXWork'
    )
    foreach ($regPath in $registryPaths) {
        try {
            $item = Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop
        } catch {
            continue
        }
        foreach ($propertyName in @('Executable', 'ExecutablePath', 'InstallPath', 'InstallDirectory', 'InstallLocation', 'WxLoaderPath')) {
            $property = $item.PSObject.Properties[$propertyName]
            if ($null -eq $property) { continue }
            $value = [string]$property.Value
            if ([string]::IsNullOrWhiteSpace($value)) { continue }
            if ($value -match '\.exe$') {
                Add-DoctorCandidate $candidates $seen $value ('注册表 ' + $regPath)
            } else {
                Add-DoctorCandidate $candidates $seen (Join-Path $value 'WXWork.exe') ('注册表 ' + $regPath)
            }
        }
    }

    $commonPaths = @()
    if (-not [string]::IsNullOrEmpty(${env:ProgramFiles(x86)})) {
        $commonPaths += (Join-Path ${env:ProgramFiles(x86)} 'WXWork\WXWork.exe')
        $commonPaths += (Join-Path ${env:ProgramFiles(x86)} 'Tencent\WXWork\WXWork.exe')
    }
    if (-not [string]::IsNullOrEmpty($env:ProgramFiles)) {
        $commonPaths += (Join-Path $env:ProgramFiles 'WXWork\WXWork.exe')
        $commonPaths += (Join-Path $env:ProgramFiles 'Tencent\WXWork\WXWork.exe')
    }
    $commonPaths += 'D:\Program Files\WXWork\WXWork.exe'
    $commonPaths += 'D:\Program Files (x86)\WXWork\WXWork.exe'
    $commonPaths += 'C:\WXWork\WXWork.exe'
    foreach ($commonPath in $commonPaths) {
        Add-DoctorCandidate $candidates $seen $commonPath '常见安装路径'
    }

    $resolved = $null
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate.Path -PathType Leaf) {
            $resolved = $candidate
            break
        }
    }

    return [pscustomobject][ordered]@{
        Found      = ($null -ne $resolved)
        Path       = $(if ($null -ne $resolved) { $resolved.Path } else { '' })
        Source     = $(if ($null -ne $resolved) { $resolved.Source } else { '' })
        Tried      = @($candidates | ForEach-Object { $_.Path })
        Explicit   = (-not [string]::IsNullOrWhiteSpace($Explicit))
    }
}

function Find-DoctorMainPrograms {
    param([string[]]$Directories)
    $found = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($directory in $Directories) {
        if ([string]::IsNullOrWhiteSpace($directory)) { continue }
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
        try {
            $files = @(Get-ChildItem -LiteralPath $directory -File -ErrorAction Stop)
        } catch {
            continue
        }
        foreach ($file in $files) {
            if ($file.Extension -ine '.exe') { continue }
            if ($file.Name -notlike '微灵*') { continue }
            if ($file.Name -match '安装|依赖|闪退|uninst|setup|installer') { continue }
            $key = $file.FullName.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            [void]$found.Add($file)
        }
    }
    return @($found)
}

function Find-DoctorRuntimeSet {
    param([string[]]$Directories)
    foreach ($directory in $Directories) {
        if ([string]::IsNullOrWhiteSpace($directory)) { continue }
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
        $entry = Join-Path $directory 'msimg32.dll'
        $core = Join-Path $directory 'WeComBridge.dll'
        if ((Test-Path -LiteralPath $entry -PathType Leaf) -and (Test-Path -LiteralPath $core -PathType Leaf)) {
            return (Get-DoctorFullPath $directory)
        }
    }
    return ''
}

function Get-DoctorStatusSummary {
    param($Results)
    $counts = [ordered]@{ PASS = 0; WARN = 0; FAIL = 0; INFO = 0; SKIP = 0 }
    foreach ($row in @($Results)) {
        $status = [string]$row.Status
        if ($counts.Contains($status)) {
            $counts[$status] = $counts[$status] + 1
        } else {
            $counts['INFO'] = $counts['INFO'] + 1
        }
    }
    $overall = 'PASS'
    $exitCode = 0
    if ($counts['FAIL'] -gt 0) {
        $overall = 'FAIL'
        $exitCode = 2
    } elseif ($counts['WARN'] -gt 0) {
        $overall = 'WARN'
        $exitCode = 1
    }
    return [pscustomobject][ordered]@{
        Pass     = $counts['PASS']
        Warn     = $counts['WARN']
        Fail     = $counts['FAIL']
        Info     = $counts['INFO']
        Skip     = $counts['SKIP']
        Status   = $overall
        ExitCode = $exitCode
    }
}

# ===========================================================================
# 内置自检（-SelfTest）
# ===========================================================================

function New-DoctorSyntheticPeBytes {
    $size = 0x800
    $bytes = New-Object byte[] $size
    $bytes[0] = 0x4D
    $bytes[1] = 0x5A
    $lfanew = 0x40
    [BitConverter]::GetBytes([int]$lfanew).CopyTo($bytes, 0x3C)
    $bytes[$lfanew] = 0x50
    $bytes[$lfanew + 1] = 0x45
    $bytes[$lfanew + 2] = 0x00
    $bytes[$lfanew + 3] = 0x00
    [BitConverter]::GetBytes([uint16]0x014C).CopyTo($bytes, $lfanew + 4)
    [BitConverter]::GetBytes([uint16]1).CopyTo($bytes, $lfanew + 6)
    [BitConverter]::GetBytes([uint16]224).CopyTo($bytes, $lfanew + 20)
    [BitConverter]::GetBytes([uint16]0x010B).CopyTo($bytes, $lfanew + 24)
    $section = $lfanew + 24 + 224
    [Text.Encoding]::ASCII.GetBytes('.text').CopyTo($bytes, $section)
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($bytes, $section + 8)
    [BitConverter]::GetBytes([uint32]0x1000).CopyTo($bytes, $section + 12)
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($bytes, $section + 16)
    [BitConverter]::GetBytes([uint32]0x200).CopyTo($bytes, $section + 20)
    $bytes[0x200] = 0x55
    return $bytes
}

function Invoke-DoctorSelfTest {
    $tests = New-Object System.Collections.ArrayList
    $addTest = {
        param([string]$Name, [bool]$Ok, [string]$Detail)
        [void]$tests.Add([pscustomobject][ordered]@{
            Name   = $Name
            Status = $(if ($Ok) { 'PASS' } else { 'FAIL' })
            Detail = $Detail
        })
    }

    # 1. 已知 build 表
    $buildOk = ($script:KnownBuilds.Count -ge 5)
    $buildOk = $buildOk -and ($null -ne (Get-DoctorKnownBuild '5.0.13.6005'))
    $buildOk = $buildOk -and ($null -ne (Get-DoctorKnownBuild '5.0.0.6008'))
    $buildOk = $buildOk -and ($null -eq (Get-DoctorKnownBuild '9.9.9.9'))
    & $addTest '已知 build 表查询' $buildOk ('共 {0} 条；5.0.13.6005 / 5.0.0.6008 可查，未知版本返回空' -f $script:KnownBuilds.Count)

    # 2. SHA256 常量格式
    $hashOk = $true
    foreach ($program in $script:KnownPrograms) {
        if ($program.Sha -notmatch '^[0-9A-F]{64}$') { $hashOk = $false }
    }
    foreach ($dll in $script:KnownDlls) {
        if ($dll.Sha -notmatch '^[0-9A-F]{64}$') { $hashOk = $false }
    }
    foreach ($key in @('ClientSha256', 'EntrySha256', 'CoreSha256', 'InjectSha256')) {
        if ($script:BuildInfoV111[$key] -notmatch '^[0-9A-F]{64}$') { $hashOk = $false }
    }
    & $addTest '内嵌 SHA256 常量格式' $hashOk ('{0} 个程序 / {1} 个 DLL / build-info 4 项均为 64 位大写十六进制' -f $script:KnownPrograms.Count, $script:KnownDlls.Count)

    # 3. 混淆字符串偏移表完整性
    $mainOffsets = @(ConvertFrom-DoctorOffsetList $script:ObfStringMainText)
    $bridgeOffsets = @(ConvertFrom-DoctorOffsetList $script:ObfStringBridgeText)
    $offsetOk = ($mainOffsets.Count -eq 269) -and ($bridgeOffsets.Count -eq 138)
    foreach ($list in @($mainOffsets, $bridgeOffsets)) {
        for ($i = 1; $i -lt $list.Count; $i++) {
            if ($list[$i] -le $list[$i - 1]) { $offsetOk = $false }
        }
        foreach ($value in $list) {
            if ($value -lt 0 -or $value -ge $script:ObfStringBlobSize) { $offsetOk = $false }
        }
    }
    & $addTest '混淆字符串偏移表完整性' $offsetOk ('main={0} 项，bridge={1} 项，严格递增且 < blob {2} 字节' -f $mainOffsets.Count, $bridgeOffsets.Count, $script:ObfStringBlobSize)

    # 4. PE 解析器（合成 PE）
    $testPe = New-DoctorSyntheticPeBytes
    $pe = Get-DoctorPeInfo -Bytes $testPe
    $peOk = ($null -ne $pe) -and ($pe.Machine -eq 0x014C) -and ($pe.MachineName -eq 'x86') -and (-not $pe.IsDotNet) -and ($pe.Sections.Count -eq 1)
    if ($peOk) {
        $mapped = Convert-DoctorRvaToFileOffset -Sections $pe.Sections -Rva 0x1000
        $unmapped = Convert-DoctorRvaToFileOffset -Sections $pe.Sections -Rva 0x1FFF
        $mappedOk = ($mapped -eq 0x200) -and ($unmapped -eq -1)
        & $addTest 'PE 解析与 RVA 映射' $mappedOk ('Machine=x86，节表 1 个，RVA 0x1000 -> 文件 0x{0:X}，越界 RVA 返回 -1' -f $mapped)
    } else {
        & $addTest 'PE 解析与 RVA 映射' $false '合成 PE 解析失败'
    }

    # 5. INI 解析
    $iniText = "; comment`r`n[main]`r`nPort=8060`r`nWeComVersion=5.0.13.6005`r`n`r`nCallbackUrl="
    $ini = ConvertFrom-DoctorIniText $iniText
    $iniOk = ($ini['Port'] -eq '8060') -and ($ini['WeComVersion'] -eq '5.0.13.6005') -and ($ini.Contains('CallbackUrl'))
    & $addTest 'config.ini 解析' $iniOk '注释/节/空行被忽略，键值正确'

    # 6. 版本规范化
    $versionOk = ((Get-DoctorNormalizedVersion ' v5.0.13.6005 (build) ') -eq '5.0.13.6005') -and
                 ((Get-DoctorNormalizedVersion '5.0.0.6008') -eq '5.0.0.6008') -and
                 ((Get-DoctorNormalizedVersion '') -eq '')
    & $addTest '版本字符串规范化' $versionOk '额外空格/前缀后缀可正确提取四段版本号'

    # 7. JSON 往返
    $jsonOk = $false
    try {
        $sample = [ordered]@{ a = 1; b = @('x', 'y'); c = [ordered]@{ d = $null } }
        $jsonText = ConvertTo-Json -InputObject $sample -Depth 5
        $roundTrip = $jsonText | ConvertFrom-Json
        $jsonOk = ($roundTrip.a -eq 1) -and ($roundTrip.b.Count -eq 2) -and ($null -eq $roundTrip.c.d)
    } catch { }
    & $addTest 'JSON 序列化往返' $jsonOk 'ConvertTo-Json / ConvertFrom-Json 在 5.1 与 7 下结构一致'

    # 8. 退出码汇总逻辑
    $summaryOk = $false
    try {
        $allPass = Get-DoctorStatusSummary @([pscustomobject]@{ Status = 'PASS' }, [pscustomobject]@{ Status = 'INFO' }, [pscustomobject]@{ Status = 'SKIP' })
        $withWarn = Get-DoctorStatusSummary @([pscustomobject]@{ Status = 'PASS' }, [pscustomobject]@{ Status = 'WARN' })
        $withFail = Get-DoctorStatusSummary @([pscustomobject]@{ Status = 'WARN' }, [pscustomobject]@{ Status = 'FAIL' })
        $summaryOk = ($allPass.ExitCode -eq 0) -and ($withWarn.ExitCode -eq 1) -and ($withFail.ExitCode -eq 2) -and ($withFail.Status -eq 'FAIL')
    } catch { }
    & $addTest 'PASS/WARN/FAIL 退出码逻辑' $summaryOk '全 PASS/INFO/SKIP=0，有 WARN=1，有 FAIL=2'

    # 9. 路径健壮性
    $robustOk = $false
    try {
        $missingPath = Join-Path ([IO.Path]::GetTempPath()) ('doctor-does-not-exist-' + [guid]::NewGuid().ToString('N') + '.exe')
        $missingPe = Get-DoctorPeInfo -Path $missingPath
        $missingHash = Get-DoctorFileSha256 -Path $missingPath
        $robustOk = ($null -eq $missingPe) -and (-not $missingHash.Ok)
    } catch { }
    & $addTest '不存在路径的容错' $robustOk 'PE 解析返回空、SHA256 返回 Ok=False，不抛异常'

    # 10. 补丁结构常量自洽
    $patchOk = ($script:PatchExpectations.Methods -eq 186) -and
               ($script:PatchExpectations.Fields -eq 72) -and
               ($script:PatchExpectations.NestedTypes -eq 9) -and
               ($script:PatchExpectations.Properties -eq 3) -and
               ($script:PatchExpectations.Events -eq 1) -and
               ($script:PatchExpectations.Interfaces -eq 1) -and
               ($script:PatchExpectations.ResourceSizes.Count -eq $script:PatchExpectations.ResourceCount) -and
               ($script:PatchExpectations.AdditiveMethods -eq 177)
    & $addTest '1.11.0 补丁结构常量' $patchOk 'methods=186 fields=72 nested=9 props=3 events=1 iface=1 resources=4 additive=177'

    # 11. 已知 DLL 哈希查找
    $lookupOk = $false
    try {
        $loader = Get-DoctorKnownDllByHash 'CE4557BF449FD53078F2EAA9BECBF43B6F2BF40F16199E1A4BD6088AB233A65A'
        $helper = Get-DoctorKnownDllByHash '038E16A76F6F29E4BB41A811585F027D5506AA1A50E3CD67381A38DCFDB58438'
        $unknown = Get-DoctorKnownDllByHash ('0' * 64)
        $lookupOk = ($loader.Name -eq 'Loader.dll') -and ($helper.Name -eq 'Helper_5.0.0.6008.dll') -and ($null -eq $unknown)
    } catch { }
    & $addTest '已知 DLL 哈希查找' $lookupOk 'Loader.dll / Helper_5.0.0.6008.dll 可按 SHA256 命中，未知哈希返回空'

    # 12. 文件版本/位数辅助函数
    $versionHelperOk = ((Get-DoctorBitnessLabel $null) -like '未知*')
    & $addTest '位数标签降级' $versionHelperOk '空 PE 信息返回“未知（无法解析 PE 头）”而不是抛异常'

    $summary = Get-DoctorStatusSummary @($tests)
    return [pscustomobject][ordered]@{
        Mode     = 'selftest'
        Tool     = 'doctor.ps1'
        Version  = $script:ScriptVersion
        Tests    = @($tests)
        Summary  = $summary
        ExitCode = $summary.ExitCode
    }
}

function ConvertFrom-DoctorOffsetList {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return @() }
    $values = @()
    foreach ($part in ($Text -split ',')) {
        $trim = $part.Trim()
        if ($trim.Length -eq 0) { continue }
        $values += [int]$trim
    }
    return $values
}

# ===========================================================================
# 检查 1/8：环境
# ===========================================================================

function Test-DoctorEnvironment {
    $category = '环境'

    $psVersion = $PSVersionTable.PSVersion.ToString()
    $psEditionName = 'Desktop'
    if ($PSVersionTable.ContainsKey('PSEdition')) { $psEditionName = [string]$PSVersionTable.PSEdition }
    Add-DoctorResult $category 'PowerShell 版本' 'PASS' ('{0} ({1})，{2} 位进程；脚本要求 >= 5.1' -f $psVersion, $psEditionName, $(if ([Environment]::Is64BitProcess) { 64 } else { 32 }))

    $osText = '未知'
    try { $osText = [Environment]::OSVersion.VersionString } catch { }
    Add-DoctorResult $category '操作系统' 'INFO' ($osText + '；' + $env:PROCESSOR_ARCHITECTURE)

    $isAdmin = $false
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { }
    $script:IsAdmin = [bool]$isAdmin
    if ($isAdmin) {
        Add-DoctorResult $category '管理员权限' 'PASS' '当前已以管理员身份运行'
    } else {
        Add-DoctorResult $category '管理员权限' 'WARN' '当前不是管理员：注入/服务操作/写 HKLM 可能失败，请右键“以管理员身份运行”'
        Add-DoctorAdvice '用管理员权限重新运行 doctor.ps1 和微灵（issue 模板要求的字段之一）。'
    }

    try {
        $executionPolicy = Get-ExecutionPolicy
        Add-DoctorResult $category '执行策略' 'INFO' ('CurrentUser 生效策略：' + $executionPolicy)
    } catch { }

    $defenderChecked = $false
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $defenderChecked = $true
    } catch {
        $mp = $null
    }
    if ($defenderChecked -and $null -ne $mp) {
        $realTime = $null
        $antiVirus = $null
        try { $realTime = [bool]$mp.RealTimeProtectionEnabled } catch { }
        try { $antiVirus = [bool]$mp.AntivirusEnabled } catch { }
        if ($realTime -eq $true) {
            Add-DoctorResult $category 'Defender 实时保护' 'WARN' '实时保护已开启，可能拦截 DLL 注入；建议为微灵目录和企业微信进程添加排除项'
            Add-DoctorAdvice '在 Windows 安全中心为微灵安装目录与 WXWork.exe 添加排除项（实时保护可能拦截注入）。'
        } elseif ($realTime -eq $false) {
            Add-DoctorResult $category 'Defender 实时保护' 'PASS' '实时保护未开启，注入被拦截风险较低'
        } else {
            Add-DoctorResult $category 'Defender 实时保护' 'INFO' '无法读取实时保护状态'
        }
        if ($antiVirus -eq $true) {
            $signature = ''
            try { $signature = [string]$mp.AntivirusSignatureVersion } catch { }
            Add-DoctorResult $category 'Defender 防病毒' 'INFO' ('防病毒已启用；特征库版本：' + $signature)
        }
    } else {
        Add-DoctorResult $category 'Defender 状态' 'SKIP' 'Get-MpComputerStatus 不可用（非 Windows / 无 Defender），已跳过'
    }
}

# ===========================================================================
# 检查 2/8：企微客户端
# ===========================================================================

function Test-DoctorWeComClient {
    param($Resolution)
    $category = '企微客户端'

    if (-not $Resolution.Found) {
        if ($Resolution.Explicit) {
            $explicitPath = ''
            if (@($Resolution.Tried).Count -gt 0) { $explicitPath = [string]@($Resolution.Tried)[0] }
            Add-DoctorResult $category '客户端路径' 'FAIL' ('-WeComExe 指定的路径不存在或不是 WXWork.exe：' + $explicitPath)
            Add-DoctorAdvice '检查 -WeComExe 的路径拼写，或改为不传该参数让脚本自动探测。'
        } else {
            Add-DoctorResult $category '客户端路径' 'FAIL' ('未找到 WXWork.exe（已尝试 {0} 个位置）；请用 -WeComExe <path> 显式指定' -f @($Resolution.Tried).Count)
            Add-DoctorAdvice '用 -WeComExe "C:\...\WXWork.exe" 指定企业微信路径，或先安装受支持的企微版本。'
        }
        return $null
    }

    $path = $Resolution.Path
    $info = [ordered]@{
        Path               = $path
        Source             = $Resolution.Source
        Exists             = $true
        FileVersion        = ''
        ProductVersion     = ''
        NormalizedVersion  = ''
        KnownBuild         = $null
        Bitness            = '未知'
        PeMachine          = $null
        Sha256             = ''
        Sha256MatchesBuild = $null
        Size               = 0
    }

    Add-DoctorResult $category '客户端路径' 'PASS' ($path + '（来源：' + $Resolution.Source + '）')

    $versionInfo = Get-DoctorFileVersionInfo -Path $path
    $pe = Get-DoctorPeInfo -Path $path
    if ($null -ne $versionInfo) {
        $info.FileVersion = $versionInfo.FileVersion
        $info.ProductVersion = $versionInfo.ProductVersion
        $info.Size = $versionInfo.Size
        $normalized = Get-DoctorNormalizedVersion $versionInfo.FileVersion
        if ([string]::IsNullOrEmpty($normalized)) {
            $normalized = Get-DoctorNormalizedVersion $versionInfo.ProductVersion
        }
        $info.NormalizedVersion = $normalized
        if ([string]::IsNullOrEmpty($versionInfo.FileVersion)) {
            Add-DoctorResult $category 'FileVersion' 'WARN' '读不到 FileVersion（文件可能被占用/无权限/非标准 PE）'
        } else {
            Add-DoctorResult $category 'FileVersion' 'PASS' ([string]$versionInfo.FileVersion)
        }
        $productDisplay = [string]$versionInfo.ProductVersion
        if ([string]::IsNullOrWhiteSpace($productDisplay)) { $productDisplay = '（空）' }
        Add-DoctorResult $category 'ProductVersion' 'INFO' $productDisplay
    } else {
        Add-DoctorResult $category '文件版本信息' 'WARN' '无法读取版本信息（文件被占用或权限不足）'
    }

    if ($null -ne $pe) {
        $info.PeMachine = $pe.Machine
        $bitness = Get-DoctorBitnessLabel $pe
        $info.Bitness = $bitness
        if ($bitness -eq 'x86') {
            Add-DoctorResult $category '客户端位数' 'PASS' ('x86（PE Machine 0x014C），与 x86 Helper 匹配')
        } elseif ($bitness -eq 'x64' -or $bitness -eq 'ARM64') {
            Add-DoctorResult $category '客户端位数' 'FAIL' ('客户端为 {0}；原生 Helper/Loader 只支持 x86' -f $bitness)
            Add-DoctorAdvice '安装 x86 版企业微信（官方客户端通常为 x86；x64 版本不兼容）。'
        } else {
            Add-DoctorResult $category '客户端位数' 'WARN' ('无法确定为 x86/x64：' + $bitness)
        }
    } else {
        Add-DoctorResult $category '客户端位数' 'WARN' 'PE 头解析失败，无法判定位数'
    }

    $knownBuild = Get-DoctorKnownBuild $info.NormalizedVersion
    $info.KnownBuild = $knownBuild
    if ($null -eq $knownBuild) {
        if ([string]::IsNullOrEmpty($info.NormalizedVersion)) {
            Add-DoctorResult $category '版本识别' 'FAIL' '无法识别客户端版本号（读到空值）'
            Add-DoctorAdvice '确认 WXWork.exe 完整、未被杀软破坏，并重新读取版本信息。'
        } else {
            Add-DoctorResult $category '版本识别' 'WARN' ('版本 {0} 不在已知 build 表，可能不兼容' -f $info.NormalizedVersion)
            Add-DoctorAdvice ('客户端版本 {0} 未知；建议安装 5.0.13.6005（1.11.0 路径）或 5.0.0.6008（旧版原生路径）。' -f $info.NormalizedVersion)
        }
    } elseif ($knownBuild.Verdict -like '支持*') {
        Add-DoctorResult $category '版本识别' 'PASS' ('{0} = {1}；{2}' -f $knownBuild.Version, $knownBuild.Path, $knownBuild.Note)
    } else {
        Add-DoctorResult $category '版本识别' 'FAIL' ('{0} 属于已知不兼容版本：{1}' -f $knownBuild.Version, $knownBuild.Note)
        Add-DoctorAdvice ('卸载/更换客户端：{0} 不兼容，需 5.0.13.6005 或 5.0.0.6008。' -f $knownBuild.Version)
    }

    # 客户端 SHA256（1.11.0 路径的最强证据）
    if ($info.NormalizedVersion -eq $script:BuildInfoV111.ClientVersion -and -not $SkipClientHash) {
        $hash = Get-DoctorFileSha256Cached $path
        if ($hash.Ok) {
            $info.Sha256 = $hash.Hash
            if ($hash.Hash -eq $script:BuildInfoV111.ClientSha256) {
                $info.Sha256MatchesBuild = $true
                Add-DoctorResult $category '客户端 SHA256' 'PASS' ('与 1.11.0 build-info.json 记录的 client_sha256 一致：' + $hash.Hash)
            } else {
                $info.Sha256MatchesBuild = $false
                Add-DoctorResult $category '客户端 SHA256' 'WARN' ('与 build-info.json 的 client_sha256 不同（实际 {0}，期望 {1}）；可能是更新过的客户端' -f $hash.Hash, $script:BuildInfoV111.ClientSha256)
                Add-DoctorAdvice '客户端 SHA256 与 1.11.0 构建记录不一致：若功能异常，请安装与构建记录一致的企微 5.0.13.6005。'
            }
        } else {
            Add-DoctorResult $category '客户端 SHA256' 'WARN' ('SHA256 计算失败：' + $hash.Error)
        }
    } elseif ($info.NormalizedVersion -eq $script:BuildInfoV111.ClientVersion -and $SkipClientHash) {
        Add-DoctorResult $category '客户端 SHA256' 'SKIP' '已按 -SkipClientHash 跳过客户端哈希计算'
    } else {
        Add-DoctorResult $category '客户端 SHA256' 'SKIP' '非 1.11.0 目标版本或无客户端，未计算客户端哈希'
    }

    return $info
}

# ===========================================================================
# 检查 3/8：已知 build 表
# ===========================================================================

function Test-DoctorBuildTable {
    param($ClientInfo)
    $category = '已知 build 表'
    $current = ''
    if ($null -ne $ClientInfo) { $current = $ClientInfo.NormalizedVersion }

    foreach ($build in $script:KnownBuilds) {
        $isMatch = (-not [string]::IsNullOrEmpty($current)) -and ($current -eq $build.Version)
        $detail = ('{0}｜{1}｜{2}' -f $build.Path, $build.Arch, $build.Note)
        if ($isMatch) {
            if ($build.Verdict -like '支持*') {
                Add-DoctorResult $category ('build ' + $build.Version) 'PASS' ('当前客户端精确匹配：' + $detail)
            } else {
                Add-DoctorResult $category ('build ' + $build.Version) 'FAIL' ('当前客户端命中已知不兼容版本：' + $detail)
            }
        } else {
            if ([string]::IsNullOrEmpty($current)) {
                Add-DoctorResult $category ('build ' + $build.Version) 'SKIP' ('未检测到客户端，无法比对：' + $detail)
            } else {
                Add-DoctorResult $category ('build ' + $build.Version) 'INFO' ('不匹配（当前 {0}）：{1}' -f $current, $detail)
            }
        }
    }
}

# ===========================================================================
# 检查 4/8：微灵主程序
# ===========================================================================

function Test-DoctorMainPrograms {
    param([string[]]$Directories)
    $category = '微灵主程序'
    $programs = New-Object System.Collections.ArrayList

    $files = @(Find-DoctorMainPrograms -Directories $Directories)
    if ($files.Count -eq 0) {
        Add-DoctorResult $category '主程序文件' 'WARN' '未在候选目录找到 微灵*.exe；请用 -WeComLingExe 指定'
        Add-DoctorAdvice '用 -WeComLingExe 指向要运行的微灵主程序（微灵.exe / 微灵-OneBotV11-1.11.0.exe）。'
        return @()
    }

    foreach ($file in $files) {
        $versionInfo = Get-DoctorFileVersionInfo -Path $file.FullName
        $hash = Get-DoctorFileSha256Cached $file.FullName
        $known = $null
        if ($hash.Ok) { $known = Get-DoctorKnownProgramByHash $hash.Hash }

        $record = [ordered]@{
            Path        = $file.FullName
            Name        = $file.Name
            Size        = [long]$file.Length
            FileVersion = $(if ($null -ne $versionInfo) { $versionInfo.FileVersion } else { '' })
            Sha256      = $(if ($hash.Ok) { $hash.Hash } else { '' })
            KnownLabel  = $(if ($null -ne $known) { $known.Label } else { '' })
            Verdict     = $(if ($null -ne $known) { $known.Verdict } else { '' })
            Kind        = $(if ($null -ne $known) { $known.Kind } else { 'unknown' })
        }
        [void]$programs.Add($record)

        $sizeText = Format-DoctorBytes $record.Size
        $versionText = $record.FileVersion
        if ([string]::IsNullOrWhiteSpace($versionText)) { $versionText = '版本未知' }

        if ($null -eq $known) {
            Add-DoctorResult $category $record.Name 'WARN' ('{0}，{1}；SHA256 {2} 不在已知程序表（被修改或来源不明）' -f $versionText, $sizeText, $(if ($hash.Ok) { $hash.Hash } else { '计算失败' }))
            Add-DoctorAdvice ('主程序 {0} 的 SHA256 未知，请核对来源；官方构建哈希见 onebot/REPORT.md。' -f $record.Name)
        } elseif ($known.Kind -eq 'onebot-patched') {
            Add-DoctorResult $category $record.Name 'PASS' ('{0}，{1}；{2}，SHA256 匹配最终补丁版' -f $versionText, $sizeText, $known.Verdict)
        } elseif ($known.Kind -eq 'onebot-original') {
            Add-DoctorResult $category $record.Name 'INFO' ('{0}，{1}；{2}（需替换为 微灵-OneBotV11-1.11.0.exe）' -f $versionText, $sizeText, $known.Verdict)
        } elseif ($known.Kind -eq 'old-native') {
            Add-DoctorResult $category $record.Name 'PASS' ('{0}，{1}；{2}' -f $versionText, $sizeText, $known.Verdict)
        } elseif ($known.Kind -eq 'superseded') {
            Add-DoctorResult $category $record.Name 'WARN' ('{0}，{1}；{2}：{3}' -f $versionText, $sizeText, $known.Label, $known.Verdict)
            Add-DoctorAdvice '删除历史补丁构建，避免误分发；最终版为 微灵-OneBotV11-1.11.0.exe。'
        } else {
            Add-DoctorResult $category $record.Name 'INFO' ('{0}，{1}；{2}' -f $versionText, $sizeText, $known.Verdict)
        }
    }

    # 同目录依赖提示
    foreach ($record in $programs) {
        $directory = Split-Path -Parent $record.Path
        if ($record.Kind -eq 'old-native') {
            $loader = Join-Path $directory 'Loader.dll'
            $helper = Join-Path $directory 'Helper_5.0.0.6008.dll'
            $missing = @()
            if (-not (Test-Path -LiteralPath $loader -PathType Leaf)) { $missing += 'Loader.dll' }
            if (-not (Test-Path -LiteralPath $helper -PathType Leaf)) { $missing += 'Helper_5.0.0.6008.dll' }
            if ($missing.Count -gt 0) {
                Add-DoctorResult $category '旧版同目录依赖' 'WARN' ('{0} 缺少：{1}（Loader/Helper 必须与 微灵.exe 同目录）' -f $directory, ($missing -join '、'))
                Add-DoctorAdvice '把 Loader.dll、Helper_5.0.0.6008.dll 与 微灵.exe 放在同一目录。'
            } else {
                Add-DoctorResult $category '旧版同目录依赖' 'PASS' 'Loader.dll 与 Helper_5.0.0.6008.dll 均与主程序同目录'
            }
        }
        if ($record.Kind -eq 'onebot-patched') {
            # 运行集允许直接放在主程序目录，或放在其 dll 子目录（与启动脚本一致）
            $runtimeHere = ''
            foreach ($candidate in @($directory, (Join-Path $directory 'dll'))) {
                $entry = Join-Path $candidate 'msimg32.dll'
                $core = Join-Path $candidate 'WeComBridge.dll'
                if ((Test-Path -LiteralPath $entry -PathType Leaf) -and (Test-Path -LiteralPath $core -PathType Leaf)) {
                    $runtimeHere = $candidate
                    break
                }
            }
            if (-not [string]::IsNullOrEmpty($runtimeHere)) {
                Add-DoctorResult $category '1.11.0 同目录运行集' 'PASS' ('msimg32.dll 与 WeComBridge.dll 均与主程序同目录：' + $runtimeHere)
            } else {
                Add-DoctorResult $category '1.11.0 同目录运行集' 'WARN' ('{0} 缺少 msimg32.dll / WeComBridge.dll；1.11.0 运行集需与主程序同目录（可从仓库 dll 运行集复制）' -f $directory)
                Add-DoctorAdvice '把 1.11.0 运行集（msimg32.dll、WeComBridge.dll、wecom_inject.exe 等）复制到微灵主程序同目录。'
            }
            if ($record.Path -like '*\wecom-ling\*') {
                Add-DoctorResult $category '1.11.0 运行目录' 'WARN' '主程序位于仓库目录内：onebot/REPORT.md 要求 1.11.0 从非受限目录运行（如 D:\微灵OneBotV11），否则 8060 绑定/注入可能失败'
                Add-DoctorAdvice '把 1.11.0 安装/复制到非仓库目录（如 D:\微灵OneBotV11）再运行，避免目录限制导致 8060 绑定失败。'
            }
        }
    }

    return @($programs)
}

# ===========================================================================
# 检查 5/8：原生 DLL
# ===========================================================================

function Test-DoctorNativeDlls {
    param([string]$PrimaryDllDir, [string[]]$CandidateDirs, $ClientInfo, $Programs)
    $category = '原生 DLL'
    $results = [ordered]@{
        DllDir      = $PrimaryDllDir
        Expected    = (New-Object System.Collections.ArrayList)
        Loader      = $null
        Helper      = $null
        RuntimeSet  = @()
    }

    if ([string]::IsNullOrWhiteSpace($PrimaryDllDir) -or -not (Test-Path -LiteralPath $PrimaryDllDir -PathType Container)) {
        $message = 'DLL 目录不存在：' + $PrimaryDllDir
        if (Test-Path -LiteralPath $PrimaryDllDir -PathType Leaf) {
            $message = 'DllDir 指向的是文件而不是目录：' + $PrimaryDllDir
        }
        Add-DoctorResult $category 'DLL 目录' 'FAIL' $message
        Add-DoctorAdvice '用 -DllDir 指向包含 Loader.dll / Helper_5.0.0.6008.dll 的目录（默认 ..\legacy\native\bin）。'
    } else {
        Add-DoctorResult $category 'DLL 目录' 'PASS' $PrimaryDllDir

        $expectedNames = @('Loader.dll', 'Helper_5.0.0.6008.dll')
        foreach ($expectedName in $expectedNames) {
            $filePath = Join-Path $PrimaryDllDir $expectedName
            $known = Get-DoctorKnownDllByName $expectedName
            if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
                $status = 'WARN'
                if ($expectedName -eq 'Loader.dll') { $status = 'FAIL' }
                Add-DoctorResult $category $expectedName $status ('文件不存在（期望 SHA256 {0}，{1} 字节）' -f $known.Sha, $known.Size)
                if ($expectedName -eq 'Loader.dll') {
                    Add-DoctorAdvice '补回 Loader.dll（旧版原生路径必需）；可从 legacy\native\bin 或发布包获取。'
                } elseif ($null -ne $ClientInfo -and $ClientInfo.NormalizedVersion -eq '5.0.0.6008') {
                    Add-DoctorAdvice '补回 Helper_5.0.0.6008.dll（企微 5.0.0.6008 原生注入必需）。'
                }
                continue
            }
            $hash = Get-DoctorFileSha256Cached $filePath
            $item = Get-Item -LiteralPath $filePath -ErrorAction SilentlyContinue
            $size = 0
            if ($null -ne $item) { $size = [long]$item.Length }
            $record = [ordered]@{
                Path       = $filePath
                Name       = $expectedName
                Size       = $size
                Sha256     = $(if ($hash.Ok) { $hash.Hash } else { '' })
                KnownLabel = $known.Label
                KnownSha   = $known.Sha
                Match      = ''
            }
            if (-not $hash.Ok) {
                $record.Match = 'error'
                Add-DoctorResult $category $expectedName 'WARN' ('SHA256 计算失败：' + $hash.Error)
            } elseif ($hash.Hash -eq $known.Sha) {
                $record.Match = 'exact'
                Add-DoctorResult $category $expectedName 'PASS' ('SHA256 与已知值一致（{0}，{1}）' -f $hash.Hash, (Format-DoctorBytes $size))
            } else {
                $record.Match = 'mismatch'
                if ($size -eq $known.Size) {
                    Add-DoctorResult $category $expectedName 'WARN' ('大小一致但 SHA256 不同（实际 {0}，期望 {1}）：文件被修改或为其他构建' -f $hash.Hash, $known.Sha)
                } else {
                    Add-DoctorResult $category $expectedName 'WARN' ('大小 {0} 与已知 {1} 不同，SHA256 为 {2}；不是已知版本' -f $size, $known.Size, $hash.Hash)
                }
                Add-DoctorAdvice ('替换 {0} 为官方原版（SHA256 {1}），否则偏移/注入行为不可预期。' -f $expectedName, $known.Sha)
            }

            if ($expectedName -eq 'Helper_5.0.0.6008.dll' -and $null -ne $ClientInfo -and $null -ne $hash) {
                if ($null -ne $ClientInfo.NormalizedVersion -and $ClientInfo.NormalizedVersion -ne '5.0.0.6008' -and $script:HelperIncompatibleClients -contains $ClientInfo.NormalizedVersion) {
                    Add-DoctorResult $category 'Helper 版本绑定' 'WARN' ('Helper_5.0.0.6008.dll 只适配企微 5.0.0.6008；当前客户端 {0} 已被实测为不兼容' -f $ClientInfo.NormalizedVersion)
                    Add-DoctorAdvice '当前客户端与 Helper_5.0.0.6008 不匹配：旧版原生路径请用企微 5.0.0.6008；1.11.0 路径请用其自带运行集。'
                }
            }
            if ($expectedName -eq 'Loader.dll') { $results.Loader = $record }
            if ($expectedName -eq 'Helper_5.0.0.6008.dll') { $results.Helper = $record }
            [void]$results.Expected.Add($record)
        }

        # 已知/未知 DLL 扫描
        $knownHitCount = 0
        $unknownDlls = @()
        $scanned = @()
        try {
            $scanned = @(Get-ChildItem -LiteralPath $PrimaryDllDir -File -Filter '*.dll' -ErrorAction Stop | Sort-Object Name)
        } catch {
            Add-DoctorResult $category 'DLL 扫描' 'WARN' ('目录不可读或权限不足：' + $_.Exception.Message)
        }
        foreach ($dllFile in $scanned) {
            if ($dllFile.Name -ieq 'Loader.dll' -or $dllFile.Name -ieq 'Helper_5.0.0.6008.dll') { continue }
            $hash = Get-DoctorFileSha256Cached $dllFile.FullName
            if (-not $hash.Ok) { continue }
            $known = Get-DoctorKnownDllByHash $hash.Hash
            if ($null -ne $known) {
                $knownHitCount++
                Add-DoctorResult $category $dllFile.Name 'PASS' ('内容匹配已知 {0}（{1}）' -f $known.Label, $hash.Hash)
            } else {
                $unknownDlls += $dllFile.Name
            }
        }
        if ($unknownDlls.Count -gt 0) {
            Add-DoctorResult $category '未收录 DLL' 'INFO' ('{0} 个文件未在已知 DLL 表中：{1}' -f $unknownDlls.Count, ($unknownDlls -join '、'))
        }
    }

    # 1.11.0 运行集
    $runtimeDirs = New-Object System.Collections.ArrayList
    foreach ($directory in $CandidateDirs) {
        if ([string]::IsNullOrWhiteSpace($directory)) { continue }
        Add-DoctorCandidate $runtimeDirs @{} $directory '候选目录'
        Add-DoctorCandidate $runtimeDirs @{} (Join-Path $directory 'dll') '候选目录\dll'
    }
    foreach ($program in @($Programs)) {
        $programDir = Split-Path -Parent $program.Path
        Add-DoctorCandidate $runtimeDirs @{} $programDir '主程序目录'
        Add-DoctorCandidate $runtimeDirs @{} (Join-Path $programDir 'dll') '主程序目录\dll'
    }
    $runtimeSetPath = ''
    foreach ($runtimeCandidate in $runtimeDirs) {
        $entry = Join-Path $runtimeCandidate.Path 'msimg32.dll'
        $core = Join-Path $runtimeCandidate.Path 'WeComBridge.dll'
        if ((Test-Path -LiteralPath $entry -PathType Leaf) -and (Test-Path -LiteralPath $core -PathType Leaf)) {
            $runtimeSetPath = $runtimeCandidate.Path
            break
        }
    }

    if (-not [string]::IsNullOrEmpty($runtimeSetPath)) {
        $entryHash = Get-DoctorFileSha256Cached (Join-Path $runtimeSetPath 'msimg32.dll')
        $coreHash = Get-DoctorFileSha256Cached (Join-Path $runtimeSetPath 'WeComBridge.dll')
        $entryOk = ($entryHash.Ok) -and ($entryHash.Hash -eq $script:BuildInfoV111.EntrySha256)
        $coreOk = ($coreHash.Ok) -and ($coreHash.Hash -eq $script:BuildInfoV111.CoreSha256)
        $record = [ordered]@{
            Path      = $runtimeSetPath
            EntryDll  = 'msimg32.dll'
            EntrySha  = $(if ($entryHash.Ok) { $entryHash.Hash } else { '' })
            EntryOk   = $entryOk
            CoreDll   = 'WeComBridge.dll'
            CoreSha   = $(if ($coreHash.Ok) { $coreHash.Hash } else { '' })
            CoreOk    = $coreOk
        }
        if ($entryOk -and $coreOk) {
            Add-DoctorResult $category '1.11.0 运行集' 'PASS' ('{0}：msimg32.dll / WeComBridge.dll SHA256 与 build-info.json 一致' -f $runtimeSetPath)
        } else {
            Add-DoctorResult $category '1.11.0 运行集' 'WARN' ('{0}：msimg32={1}，WeComBridge={2}（与 build-info.json 不一致）' -f $runtimeSetPath, $(if ($entryOk) { '匹配' } else { '不匹配' }), $(if ($coreOk) { '匹配' } else { '不匹配' }))
            Add-DoctorAdvice '1.11.0 运行集 SHA256 与构建记录不一致，请重新构建或使用与 build-info.json 匹配的运行集。'
        }
        $results.RuntimeSet = @($record)
    } else {
        Add-DoctorResult $category '1.11.0 运行集' 'INFO' '未找到 msimg32.dll + WeComBridge.dll 运行集（仅旧版原生路径需要 Loader/Helper，可忽略）'
    }

    return $results
}

# ===========================================================================
# 检查 6/8：偏移量 / 补丁结构
# ===========================================================================

function Test-DoctorOffsets {
    param($DllInfo, $Programs)
    $category = '偏移量/补丁结构'

    # 6.1 Loader 偏移表（内嵌）与可校验性
    Add-DoctorResult $category 'Loader 偏移表' 'INFO' ('内嵌 {0} 个入口（模块句柄 + offset）：19216 InitializeWeChatSocket / 20096 OpenWechatMutexTwo / 20688 InjectWeChatPid / 22528 SendMessage' -f $script:LoaderOffsets.Count)

    $loader = $null
    if ($null -ne $DllInfo) { $loader = $DllInfo.Loader }
    if ($null -ne $loader -and $null -ne $loader.Path -and (Test-Path -LiteralPath $loader.Path -PathType Leaf)) {
        if ($loader.Match -eq 'exact') {
            Add-DoctorResult $category 'Loader 身份' 'PASS' 'SHA256 匹配 legacy/docs/NATIVE_DLLS.md 记录的 Loader.dll，内嵌 base+offset 偏移表适用于该二进制'
        } elseif ($loader.Match -eq 'mismatch') {
            Add-DoctorResult $category 'Loader 身份' 'WARN' 'Loader.dll SHA256 与已知值不同，内嵌偏移表可能不适用（偏移是链接期固定的）'
        }
        $pe = Get-DoctorPeInfo -Path $loader.Path
        if ($null -eq $pe) {
            Add-DoctorResult $category 'Loader 偏移校验' 'SKIP' 'PE 头解析失败，未校验；请以 SHA256 身份为准'
        } else {
            $mappedCount = 0
            $observed = @()
            foreach ($entry in $script:LoaderOffsets) {
                $fileOffset = Convert-DoctorRvaToFileOffset -Sections $pe.Sections -Rva ([uint32]$entry.Offset)
                if ($fileOffset -ge 0) { $mappedCount++ }
                $observed += ('{0}->{1}' -f $entry.Offset, $(if ($fileOffset -ge 0) { ('0x{0:X}' -f $fileOffset) } else { '未映射' }))
            }
            if ($mappedCount -eq 0) {
                Add-DoctorResult $category 'Loader 偏移校验' 'SKIP' ('未校验：Loader.dll 节表异常/加壳（{0} 个节），RVA 无法映射到文件数据；以 SHA256 身份为准' -f $pe.NumberOfSections)
            } elseif ($mappedCount -eq $script:LoaderOffsets.Count) {
                $firstBytes = @()
                try {
                    $stream = [IO.File]::Open($loader.Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                    $reader = [IO.BinaryReader]::new($stream)
                    foreach ($entry in $script:LoaderOffsets) {
                        $fileOffset = Convert-DoctorRvaToFileOffset -Sections $pe.Sections -Rva ([uint32]$entry.Offset)
                        $stream.Position = $fileOffset
                        $bytes = $reader.ReadBytes(4)
                        $firstBytes += (($bytes | ForEach-Object { '{0:X2}' -f $_ }) -join ' ')
                    }
                    $reader.Dispose()
                    $stream.Dispose()
                } catch { }
                Add-DoctorResult $category 'Loader 偏移校验' 'INFO' ('4 个偏移均可映射到文件（{0}）；首字节：{1}。函数身份需反汇编人工确认，脚本不做断言' -f ($observed -join '，'), ($firstBytes -join ' | '))
            } else {
                Add-DoctorResult $category 'Loader 偏移校验' 'SKIP' ('未校验：{0}/4 个偏移无法映射（节表异常/加壳）；以 SHA256 身份为准' -f ($script:LoaderOffsets.Count - $mappedCount))
            }
        }
    } else {
        Add-DoctorResult $category 'Loader 偏移校验' 'SKIP' '未校验（无 Loader.dll）；期望值见 JSON 的 embedded.loaderOffsets'
    }

    # 6.2 混淆字符串偏移表（内嵌）
    $mainOffsets = @(ConvertFrom-DoctorOffsetList $script:ObfStringMainText)
    $bridgeOffsets = @(ConvertFrom-DoctorOffsetList $script:ObfStringBridgeText)
    $offsetTableOk = ($mainOffsets.Count -eq 269) -and ($bridgeOffsets.Count -eq 138)
    if ($offsetTableOk) {
        Add-DoctorResult $category '混淆字符串偏移表' 'PASS' ('内嵌 offsets.json {0} 项（{1}..{2}）/ offsets_bridge.json {3} 项（{4}..{5}）；均为 1.11.0 混淆字符串表字节偏移，非 RVA' -f $mainOffsets.Count, $mainOffsets[0], $mainOffsets[$mainOffsets.Count - 1], $bridgeOffsets.Count, $bridgeOffsets[0], $bridgeOffsets[$bridgeOffsets.Count - 1])
    } else {
        Add-DoctorResult $category '混淆字符串偏移表' 'WARN' ('内嵌偏移表数量异常：main={0}，bridge={1}' -f $mainOffsets.Count, $bridgeOffsets.Count)
    }

    # 6.3 1.11.0 补丁结构实测（反射）
    $patchedProgram = $null
    $originalProgram = $null
    foreach ($program in @($Programs)) {
        if ($program.Kind -eq 'onebot-patched') { $patchedProgram = $program; break }
    }
    foreach ($program in @($Programs)) {
        if ($program.Kind -eq 'onebot-original') { $originalProgram = $program; break }
    }

    $structureCheckDone = $false
    if ($null -ne $patchedProgram) {
        $structure = Test-DoctorOneBotStructure -ExePath $patchedProgram.Path
        if ($structure.Found) {
            $structureCheckDone = $true
            $stats = $structure.Stats
            $expect = $script:PatchExpectations
            $mismatches = @()
            if ($stats.Methods -ne $expect.Methods) { $mismatches += ('方法 {0}≠{1}' -f $stats.Methods, $expect.Methods) }
            if ($stats.Fields -ne $expect.Fields) { $mismatches += ('字段 {0}≠{1}' -f $stats.Fields, $expect.Fields) }
            if ($stats.Nested -ne $expect.NestedTypes) { $mismatches += ('嵌套 {0}≠{1}' -f $stats.Nested, $expect.NestedTypes) }
            if ($stats.Properties -ne $expect.Properties) { $mismatches += ('属性 {0}≠{1}' -f $stats.Properties, $expect.Properties) }
            if ($stats.Events -ne $expect.Events) { $mismatches += ('事件 {0}≠{1}' -f $stats.Events, $expect.Events) }
            if ($stats.Interfaces -ne $expect.Interfaces) { $mismatches += ('接口 {0}≠{1}' -f $stats.Interfaces, $expect.Interfaces) }
            if ($stats.IsPublic -ne $expect.IsPublic) { $mismatches += '类型不是 public' }
            if ($stats.IsSealed -ne $expect.IsSealed) { $mismatches += '类型不是 sealed' }
            if ($mismatches.Count -eq 0) {
                Add-DoctorResult $category '1.11.0 补丁结构' 'PASS' ('{0}：方法 {1} / 字段 {2} / 嵌套 {3} / 属性 {4} / 事件 {5} / 接口 {6}，与 REPORT/check_output_32.ps1 期望一致' -f $expect.TypeName, $stats.Methods, $stats.Fields, $stats.Nested, $stats.Properties, $stats.Events, $stats.Interfaces)
            } else {
                Add-DoctorResult $category '1.11.0 补丁结构' 'FAIL' ('{0} 结构不符：{1}' -f $expect.TypeName, ($mismatches -join '；'))
                Add-DoctorAdvice '当前 1.11.0 主程序结构与补丁期望不符，不要用于生产；重新构建/获取最终补丁版。'
            }
        } elseif (-not [string]::IsNullOrEmpty($structure.Error)) {
            Add-DoctorResult $category '1.11.0 补丁结构' 'WARN' ('反射加载失败，未能校验结构：' + $structure.Error)
        } else {
            Add-DoctorResult $category '1.11.0 补丁结构' 'FAIL' ('未找到目标类型 {0}，补丁可能未生效' -f $script:PatchExpectations.TypeName)
            Add-DoctorAdvice '重新应用 1.11.0 补丁（onebot/tools/build.ps1），确保目标类型存在。'
        }
    } elseif ($null -ne $originalProgram) {
        Add-DoctorResult $category '1.11.0 补丁结构' 'SKIP' ('只找到未打补丁原版（{0}），结构校验不适用；需使用 微灵-OneBotV11-1.11.0.exe' -f $originalProgram.Name)
        Add-DoctorAdvice '使用 微灵-OneBotV11-1.11.0.exe（最终补丁版），不要直接运行未打补丁原版。'
    } else {
        Add-DoctorResult $category '1.11.0 补丁结构' 'SKIP' '未找到 1.11.0 主程序，未校验结构'
    }
    if ($structureCheckDone) {
        Add-DoctorResult $category '1.11.0 期望结构' 'INFO' ('期望：方法 186（184 + 2 构造）/ 字段 72 / 嵌套 9 / 属性 3 / 事件 1 / 接口 1；原版共 537 类型、4 个嵌入资源（256 / 49,442,954 / 4,552 / 50,232 字节）')
    }
}

function Test-DoctorOneBotStructure {
    param([string]$ExePath)
    try {
        $bytes = [IO.File]::ReadAllBytes($ExePath)
        $assembly = [Reflection.Assembly]::Load($bytes)
        $type = $assembly.GetType($script:PatchExpectations.TypeName, $false)
        if ($null -eq $type) {
            return [pscustomobject][ordered]@{ Found = $false; Error = ''; Stats = $null }
        }
        $flags = [Reflection.BindingFlags]::Public -bor [Reflection.BindingFlags]::NonPublic -bor [Reflection.BindingFlags]::Instance -bor [Reflection.BindingFlags]::Static -bor [Reflection.BindingFlags]::DeclaredOnly
        $methods = @($type.GetMethods($flags))
        $constructors = @($type.GetConstructors($flags))
        $fields = @($type.GetFields($flags))
        $properties = @($type.GetProperties($flags))
        $events = @($type.GetEvents($flags))
        $nested = @($type.GetNestedTypes($flags))
        $interfaces = @($type.GetInterfaces())
        $stats = [pscustomobject][ordered]@{
            Methods    = $methods.Count + $constructors.Count
            Fields     = $fields.Count
            Nested     = $nested.Count
            Properties = $properties.Count
            Events     = $events.Count
            Interfaces = $interfaces.Count
            IsPublic   = [bool]$type.IsPublic
            IsSealed   = [bool]$type.IsSealed
        }
        return [pscustomobject][ordered]@{ Found = $true; Error = ''; Stats = $stats }
    } catch {
        return [pscustomobject][ordered]@{ Found = $false; Error = $_.Exception.Message; Stats = $null }
    }
}

# ===========================================================================
# 检查 7/8：配置 / 完整性
# ===========================================================================

function Test-DoctorConfig {
    param([string[]]$Directories, $ClientInfo, $Programs)
    $category = '配置/完整性'
    $configInfo = [ordered]@{ Path = ''; Port = ''; WeComVersion = ''; PortAvailable = $null; Keys = @() }

    $candidates = New-Object System.Collections.ArrayList
    $seen = @{}
    foreach ($directory in @($Directories)) {
        if ([string]::IsNullOrWhiteSpace($directory)) { continue }
        Add-DoctorCandidate $candidates $seen (Join-Path $directory 'config.ini') '候选目录'
    }
    Add-DoctorCandidate $candidates $seen (Join-Path $script:RepoRoot 'config.ini') '仓库根目录'

    $configPath = ''
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate.Path -PathType Leaf) {
            $configPath = $candidate.Path
            break
        }
    }

    if ([string]::IsNullOrEmpty($configPath)) {
        Add-DoctorResult $category 'config.ini' 'WARN' '未找到 config.ini（在主程序目录/仓库根目录均未找到）'
        Add-DoctorAdvice '在微灵主程序同目录放置 config.ini（Port / WeComVersion 等键）。'
        return $configInfo
    }

    $configInfo.Path = $configPath
    Add-DoctorResult $category 'config.ini' 'PASS' $configPath

    try {
        $ini = Read-DoctorIniFile -Path $configPath
    } catch {
        Add-DoctorResult $category 'config.ini 读取' 'WARN' ('读取失败（被占用/权限不足）：' + $_.Exception.Message)
        return $configInfo
    }

    $keys = @($ini.Keys)
    $configInfo.Keys = $keys
    Add-DoctorResult $category '配置键' 'INFO' ('{0} 个键：{1}' -f $keys.Count, ($keys -join '、'))

    # Port
    if ($ini.Contains('Port')) {
        $portText = [string]$ini['Port']
        $configInfo.Port = $portText
        $port = 0
        if ([int]::TryParse($portText, [ref]$port) -and $port -ge 1 -and $port -le 65535) {
            Add-DoctorResult $category 'Port 配置' 'PASS' ('Port = {0}' -f $port)
            $available = $null
            try {
                $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $port)
                $listener.Start()
                $listener.Stop()
                $available = $true
            } catch {
                $available = $false
                $message = $_.Exception.Message
            }
            $configInfo.PortAvailable = $available
            if ($available -eq $true) {
                Add-DoctorResult $category '端口可用性' 'PASS' ('{0} 端口当前可绑定' -f $port)
            } else {
                Add-DoctorResult $category '端口可用性' 'WARN' ('{0} 端口无法绑定（可能已被占用）；若微灵已在运行可忽略，否则会启动失败' -f $port)
                Add-DoctorAdvice ('端口 {0} 被占用：关闭占用进程或修改 config.ini 的 Port。' -f $port)
            }
        } else {
            Add-DoctorResult $category 'Port 配置' 'WARN' ('Port 值无效：{0}（应为 1-65535 的整数）' -f $portText)
            Add-DoctorAdvice '修正 config.ini 的 Port 为 1-65535 的整数（默认 8060）。'
        }
    } else {
        Add-DoctorResult $category 'Port 配置' 'WARN' '缺少 Port 键（默认 8060）'
        Add-DoctorAdvice '在 config.ini 中补上 Port=8060（或自定义端口）。'
    }

    # WeComVersion
    if ($ini.Contains('WeComVersion')) {
        $configVersion = Get-DoctorNormalizedVersion ([string]$ini['WeComVersion'])
        $configInfo.WeComVersion = $configVersion
        if ($null -ne $ClientInfo -and -not [string]::IsNullOrEmpty($ClientInfo.NormalizedVersion)) {
            if ($configVersion -eq $ClientInfo.NormalizedVersion) {
                Add-DoctorResult $category 'WeComVersion' 'PASS' ('config.ini {0} 与客户端版本一致' -f $configVersion)
            } else {
                Add-DoctorResult $category 'WeComVersion' 'WARN' ('config.ini 记录 {0}，实际客户端 {1}；1.11.0 会按此值选择运行库' -f $configVersion, $ClientInfo.NormalizedVersion)
                Add-DoctorAdvice ('把 config.ini 的 WeComVersion 改成实际客户端版本 {0}。' -f $ClientInfo.NormalizedVersion)
            }
        } else {
            Add-DoctorResult $category 'WeComVersion' 'INFO' ('config.ini WeComVersion = {0}（未检测到客户端，无法比对）' -f $configVersion)
        }
    } else {
        $hasOneBot = $false
        foreach ($program in @($Programs)) {
            if ($program.Kind -eq 'onebot-patched' -or $program.Kind -eq 'onebot-original') { $hasOneBot = $true; break }
        }
        if ($hasOneBot) {
            Add-DoctorResult $category 'WeComVersion' 'WARN' '1.11.0 配置缺少 WeComVersion 键'
            Add-DoctorAdvice '在 config.ini 中加入 WeComVersion=5.0.13.6005（与客户端一致）。'
        } else {
            Add-DoctorResult $category 'WeComVersion' 'INFO' '旧版原生配置不需要 WeComVersion（未设置）'
        }
    }

    # 其他键仅显示存在性，避免泄露 Token/Callback
    $optionalKeys = @('CallbackUrl', 'TcpPort', 'WeComUseWebSocket', 'PersonalUseWebSocket', 'WxWsAutoConnect', 'WxWsUrl', 'WxWsToken')
    $presentOptional = @()
    foreach ($key in $optionalKeys) {
        if ($ini.Contains($key)) { $presentOptional += $key }
    }
    if ($presentOptional.Count -gt 0) {
        Add-DoctorResult $category '其他配置键' 'INFO' ('存在：{0}（值可能含 Token，不在此显示）' -f ($presentOptional -join '、'))
    }

    return $configInfo
}

# ===========================================================================
# 检查 8/8：兼容性判定（结论）
# ===========================================================================

function Test-DoctorCompatibility {
    param($ClientInfo, $Programs, $DllInfo, $RuntimeSetPath)
    $category = '兼容性判定'

    if ($null -eq $ClientInfo -or [string]::IsNullOrEmpty($ClientInfo.NormalizedVersion)) {
        Add-DoctorResult $category '总体结论' 'FAIL' '无企微客户端版本信息，无法判定兼容性'
        return
    }
    $clientVersion = $ClientInfo.NormalizedVersion

    $patched = $null
    $oldNative = $null
    $originalOnly = $null
    foreach ($program in @($Programs)) {
        if ($program.Kind -eq 'onebot-patched') { $patched = $program }
        if ($program.Kind -eq 'old-native') { $oldNative = $program }
        if ($program.Kind -eq 'onebot-original') { $originalOnly = $program }
    }

    $loaderOk = ($null -ne $DllInfo -and $null -ne $DllInfo.Loader -and $DllInfo.Loader.Match -eq 'exact')
    $helperOk = ($null -ne $DllInfo -and $null -ne $DllInfo.Helper -and $DllInfo.Helper.Match -eq 'exact')
    $runtimeOk = $false
    if (-not [string]::IsNullOrEmpty($RuntimeSetPath) -and $null -ne $DllInfo -and $DllInfo.RuntimeSet.Count -gt 0) {
        $runtimeOk = ([bool]$DllInfo.RuntimeSet[0].EntryOk) -and ([bool]$DllInfo.RuntimeSet[0].CoreOk)
    }
    # 运行集必须与补丁版主程序同目录（或主程序下的 dll 子目录）才能被加载
    $runtimeBeside = $false
    if ($runtimeOk -and $null -ne $patched) {
        $patchedDir = Split-Path -Parent $patched.Path
        $runtimeBeside = ($RuntimeSetPath -eq $patchedDir) -or ($RuntimeSetPath -eq (Join-Path $patchedDir 'dll'))
    }

    if ($clientVersion -eq '5.0.13.6005') {
        if ($null -ne $patched -and $runtimeOk -and $runtimeBeside) {
            Add-DoctorResult $category '总体结论' 'PASS' '客户端 5.0.13.6005 + 微灵-OneBotV11-1.11.0.exe + 1.11.0 运行集 三者匹配，可继续（OneBot v11 路径）'
            Add-DoctorAdvice '环境匹配 1.11.0 OneBot 路径，可继续；若启动失败先看 8060 端口/管理员/Defender 排除项。'
        } elseif ($null -ne $patched -and $runtimeOk -and -not $runtimeBeside) {
            Add-DoctorResult $category '总体结论' 'WARN' ('客户端与补丁版主程序匹配，运行集 SHA256 也正确，但运行集不在主程序目录：{0}（主程序目录 {1}）' -f $RuntimeSetPath, (Split-Path -Parent $patched.Path))
            Add-DoctorAdvice ('把 1.11.0 运行集从 {0} 复制到主程序目录 {1} 后再运行。' -f $RuntimeSetPath, (Split-Path -Parent $patched.Path))
        } elseif ($null -ne $patched -and -not $runtimeOk) {
            Add-DoctorResult $category '总体结论' 'WARN' '客户端与补丁版主程序匹配，但未找到/未验证 1.11.0 运行集（msimg32.dll + WeComBridge.dll）'
            Add-DoctorAdvice '补齐 1.11.0 运行集并与主程序放在同一目录（参考 onebot/REPORT.md）。'
        } elseif ($null -ne $originalOnly) {
            Add-DoctorResult $category '总体结论' 'WARN' '客户端 5.0.13.6005 正确，但只有未打补丁原版；需使用 微灵-OneBotV11-1.11.0.exe'
            Add-DoctorAdvice '使用最终补丁版 微灵-OneBotV11-1.11.0.exe（SHA256 3A54DF0E...DED8）。'
        } else {
            Add-DoctorResult $category '总体结论' 'WARN' '客户端版本正确，但未找到可用的 1.11.0 主程序'
            Add-DoctorAdvice '用 -WeComLingExe 指定 微灵-OneBotV11-1.11.0.exe，或安装 1.11.0 包。'
        }
        return
    }

    if ($clientVersion -eq '5.0.0.6008') {
        if ($null -ne $oldNative -and $loaderOk -and $helperOk) {
            Add-DoctorResult $category '总体结论' 'PASS' '客户端 5.0.0.6008 + 微灵 v1.0.1.0 + Loader.dll/Helper_5.0.0.6008.dll（SHA256 均匹配）可继续（旧版原生路径）'
            Add-DoctorAdvice '环境匹配旧版原生路径，可继续；务必以管理员运行并保证三个文件同目录。'
        } else {
            $missingParts = @()
            if ($null -eq $oldNative) { $missingParts += '微灵 v1.0.1.0 主程序' }
            if (-not $loaderOk) { $missingParts += 'Loader.dll（哈希匹配）' }
            if (-not $helperOk) { $missingParts += 'Helper_5.0.0.6008.dll（哈希匹配）' }
            Add-DoctorResult $category '总体结论' 'WARN' ('客户端 5.0.0.6008 正确，但缺少：' + ($missingParts -join '、'))
            Add-DoctorAdvice '补齐旧版原生路径所需文件：微灵.exe(v1.0.1.0) + Loader.dll + Helper_5.0.0.6008.dll（同目录）。'
        }
        return
    }

    $known = Get-DoctorKnownBuild $clientVersion
    if ($null -ne $known -and $known.Verdict -eq '已知不兼容') {
        Add-DoctorResult $category '总体结论' 'FAIL' ('客户端 {0} 已知不兼容（Helper 只支持 5.0.0.6008；1.11.0 只支持 5.0.13.6005）' -f $clientVersion)
        Add-DoctorAdvice ('安装受支持的客户端：5.0.13.6005（1.11.0 路径）或 5.0.0.6008（旧版原生路径）；当前 {0} 不兼容。' -f $clientVersion)
    } else {
        Add-DoctorResult $category '总体结论' 'WARN' ('客户端 {0} 不在已知 build 表，无法确认兼容性' -f $clientVersion)
        Add-DoctorAdvice ('客户端 {0} 未知：如需稳定使用，请安装 5.0.13.6005 或 5.0.0.6008。' -f $clientVersion)
    }
}

# ===========================================================================
# 文本输出辅助
# ===========================================================================

function Write-DoctorLoaderOffsetTable {
    if ($script:JsonMode) { return }
    Write-DoctorLine ''
    Write-DoctorLine '内嵌 v1.0.1.0 Loader 偏移表（legacy/docs/NATIVE_DLLS.md:16-23，模块句柄 + offset，x86）：' 'DarkGray'
    foreach ($entry in $script:LoaderOffsets) {
        Write-DoctorLine ('  {0,-7} {1,6}  {2,-22} {3}' -f $entry.Version, $entry.Offset, $entry.Name, $entry.Signature)
    }
    Write-DoctorLine ('  说明：Loader.dll 为加壳/节表异常镜像，脚本只按 SHA256 校验身份，不直接读写这些 offset。') 'DarkGray'
    Write-DoctorLine ('  1.11.0 路径的偏移数据见 JSON embedded.obfuscatedStringOffsets（混淆字符串表字节偏移，非 RVA；blob {0} 字节）。' -f $script:ObfStringBlobSize) 'DarkGray'
}

function Write-DoctorPatchExpectationTable {
    if ($script:JsonMode) { return }
    $expect = $script:PatchExpectations
    Write-DoctorLine ''
    Write-DoctorLine '内嵌 1.11.0 补丁结构期望（onebot/REPORT.md，check_output_32.ps1:40-41）：' 'DarkGray'
    Write-DoctorLine ('  类型：{0}（public sealed）' -f $expect.TypeName)
    Write-DoctorLine ('  方法 {0} / 字段 {1} / 嵌套 {2} / 属性 {3} / 事件 {4} / 接口 {5}' -f $expect.Methods, $expect.Fields, $expect.NestedTypes, $expect.Properties, $expect.Events, $expect.Interfaces)
    Write-DoctorLine ('  原版共 {0} 类型、{1} 个嵌入资源（{2} 字节）' -f $expect.OriginalTypes, $expect.ResourceCount, ($expect.ResourceSizes -join ' / '))
}

# ===========================================================================
# 主流程
# ===========================================================================

$exitCode = 0

if ($SelfTest) {
    $selfTestResult = Invoke-DoctorSelfTest
    if ($Json) {
        ConvertTo-Json -InputObject $selfTestResult -Depth 8
    } else {
        Write-DoctorLine ''
        Write-DoctorLine ('doctor.ps1 自检 v{0}（{1}，{2}）' -f $script:ScriptVersion, $PSVersionTable.PSVersion.ToString(), $PSVersionTable.PSEdition) 'Cyan'
        Write-DoctorLine ''
        foreach ($test in $selfTestResult.Tests) {
            $color = Get-DoctorColorForStatus $test.Status
            $line = (Format-DoctorPadRight $test.Status 4) + '  ' + (Format-DoctorPadRight (Cut-DoctorText $test.Name 28) 28) + '  ' + $test.Detail
            if ($script:NoColorMode) { Write-Host $line } else { Write-Host $line -ForegroundColor $color }
        }
        Write-DoctorLine ''
        Write-DoctorLine ('自检结果：{0}（PASS={1} WARN={2} FAIL={3}）退出码={4}' -f $selfTestResult.Summary.Status, $selfTestResult.Summary.Pass, $selfTestResult.Summary.Warn, $selfTestResult.Summary.Fail, $selfTestResult.Summary.ExitCode) ($(if ($selfTestResult.Summary.Status -eq 'PASS') { 'Green' } else { 'Red' }))
    }
    exit $selfTestResult.ExitCode
}

# 运行模式
$startedAt = Get-Date
if (-not $Json) {
    $modeText = '文本'
    if ($Json) { $modeText = 'JSON' }
    Write-DoctorLine ''
    Write-DoctorLine ('微灵环境自检 doctor.ps1 v{0}    {1}    {2}' -f $script:ScriptVersion, ('PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' ' + $PSVersionTable.PSEdition), $startedAt.ToString('yyyy-MM-dd HH:mm:ss')) 'Cyan'
    Write-DoctorLine ('仓库：{0}    模式：{1}    退出码约定：0=PASS / 1=WARN / 2=FAIL' -f $script:RepoRoot, $modeText) 'DarkGray'
}

# 1) 环境
Test-DoctorEnvironment
Write-DoctorResultsTable '环境'

# 2) 企微客户端
$weComResolution = Resolve-DoctorWeComExe -Explicit $WeComExe
$clientInfo = Test-DoctorWeComClient -Resolution $weComResolution
Write-DoctorResultsTable '企微客户端'

# 3) 已知 build 表
Test-DoctorBuildTable -ClientInfo $clientInfo
Write-DoctorResultsTable '已知 build 表'

# 4) 微灵主程序
$dllDirFull = ''
if (-not [string]::IsNullOrWhiteSpace($DllDir)) {
    $dllDirFull = Get-DoctorFullPath $DllDir
} else {
    $dllDirFull = Get-DoctorFullPath (Join-Path $script:ScriptDir '..\legacy\native\bin')
}

$mainDirectories = New-Object System.Collections.ArrayList
$mainSeen = @{}
Add-DoctorCandidate $mainDirectories $mainSeen $dllDirFull '默认 DLL 目录'
Add-DoctorCandidate $mainDirectories $mainSeen $script:RepoRoot '仓库根目录'
Add-DoctorCandidate $mainDirectories $mainSeen (Get-Location).Path '当前目录'
if (-not [string]::IsNullOrWhiteSpace($WeComLingExe)) {
    $weComLingFull = Get-DoctorFullPath $WeComLingExe
    Add-DoctorCandidate $mainDirectories $mainSeen $weComLingFull '-WeComLingExe'
    Add-DoctorCandidate $mainDirectories $mainSeen (Split-Path -Parent $weComLingFull) '-WeComLingExe 所在目录'
}
if (-not [string]::IsNullOrWhiteSpace($weComResolution.Path)) {
    Add-DoctorCandidate $mainDirectories $mainSeen (Split-Path -Parent $weComResolution.Path) '企微安装目录'
}
# 注册表中的 WxLoaderPath（可能在别处）
foreach ($regPath in @('HKCU:\SOFTWARE\Tencent\WXWork', 'HKLM:\SOFTWARE\WOW6432Node\Tencent\WXWork', 'HKLM:\SOFTWARE\Tencent\WXWork')) {
    try {
        $regItem = Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop
        $loaderProperty = $regItem.PSObject.Properties['WxLoaderPath']
        if ($null -ne $loaderProperty -and -not [string]::IsNullOrWhiteSpace([string]$loaderProperty.Value)) {
            $loaderValue = [string]$loaderProperty.Value
            if ($loaderValue -match '\.exe$') {
                Add-DoctorCandidate $mainDirectories $mainSeen (Split-Path -Parent $loaderValue) '注册表 WxLoaderPath'
                Add-DoctorCandidate $mainDirectories $mainSeen $loaderValue '注册表 WxLoaderPath'
            }
        }
    } catch { }
}

$mainPrograms = @(Test-DoctorMainPrograms -Directories @($mainDirectories | ForEach-Object { $_.Path }))
Write-DoctorResultsTable '微灵主程序'

# 5) 原生 DLL
$dllCandidateDirs = @()
$dllCandidateDirs += $dllDirFull
$dllCandidateDirs += (Join-Path $dllDirFull 'dll')
$dllCandidateDirs += (Join-Path $script:RepoRoot 'dll')
$dllCandidateDirs += (Join-Path $script:RepoRoot 'onebot\smoke\dll')
# 1.11.0 运行集实际位于 onebot/smoke/dll/<build-hash>/ 下，补充一层子目录候选
$smokeDllRoot = Join-Path $script:RepoRoot 'onebot\smoke\dll'
if (Test-Path -LiteralPath $smokeDllRoot -PathType Container) {
    try {
        foreach ($child in @(Get-ChildItem -LiteralPath $smokeDllRoot -Directory -ErrorAction SilentlyContinue)) {
            $dllCandidateDirs += $child.FullName
        }
    } catch { }
}
$smokeRoot = Join-Path $script:RepoRoot 'onebot\smoke'
if (Test-Path -LiteralPath $smokeRoot -PathType Container) {
    try {
        foreach ($child in @(Get-ChildItem -LiteralPath $smokeRoot -Directory -ErrorAction SilentlyContinue)) {
            $dllCandidateDirs += (Join-Path $child.FullName 'dll')
        }
    } catch { }
}
foreach ($program in $mainPrograms) {
    $dllCandidateDirs += (Split-Path -Parent $program.Path)
}
$dllInfo = Test-DoctorNativeDlls -PrimaryDllDir $dllDirFull -CandidateDirs $dllCandidateDirs -ClientInfo $clientInfo -Programs $mainPrograms
Write-DoctorResultsTable '原生 DLL'

# 6) 偏移量/补丁结构
Test-DoctorOffsets -DllInfo $dllInfo -Programs $mainPrograms
Write-DoctorResultsTable '偏移量/补丁结构'
Write-DoctorLoaderOffsetTable
Write-DoctorPatchExpectationTable

# 7) 配置/完整性
$configDirectories = @()
foreach ($program in $mainPrograms) { $configDirectories += (Split-Path -Parent $program.Path) }
$configDirectories += $dllDirFull
$configInfo = Test-DoctorConfig -Directories $configDirectories -ClientInfo $clientInfo -Programs $mainPrograms
Write-DoctorResultsTable '配置/完整性'

# 8) 兼容性判定
$runtimeSetPath = ''
if ($null -ne $dllInfo -and $dllInfo.RuntimeSet.Count -gt 0) {
    $runtimeSetPath = $dllInfo.RuntimeSet[0].Path
}
Test-DoctorCompatibility -ClientInfo $clientInfo -Programs $mainPrograms -DllInfo $dllInfo -RuntimeSetPath $runtimeSetPath
Write-DoctorResultsTable '兼容性判定'

# 汇总
$summary = Get-DoctorStatusSummary -Results $script:Results
$exitCode = $summary.ExitCode

if ($Json) {
    $jsonDocument = [ordered]@{
        tool            = 'wecom-ling-doctor'
        scriptVersion   = $script:ScriptVersion
        schemaVersion   = 1
        generatedAt     = $startedAt.ToString('o')
        host            = [ordered]@{
            computerName  = $env:COMPUTERNAME
            os            = $(try { [Environment]::OSVersion.VersionString } catch { '' })
            psVersion     = $PSVersionTable.PSVersion.ToString()
            psEdition     = $(if ($PSVersionTable.ContainsKey('PSEdition')) { [string]$PSVersionTable.PSEdition } else { 'Desktop' })
            is64BitProcess = [Environment]::Is64BitProcess
            is64BitOs     = [Environment]::Is64BitOperatingSystem
            isAdmin       = [bool]$script:IsAdmin
            processorArch = $env:PROCESSOR_ARCHITECTURE
        }
        parameters      = [ordered]@{
            weComExe      = $WeComExe
            dllDir        = $dllDirFull
            weComLingExe  = $WeComLingExe
            skipClientHash = [bool]$SkipClientHash
        }
        client          = $clientInfo
        programs        = @($mainPrograms)
        dlls            = [ordered]@{
            dllDir      = $dllInfo.DllDir
            expected    = @($dllInfo.Expected)
            loader      = $dllInfo.Loader
            helper      = $dllInfo.Helper
            runtimeSet  = @($dllInfo.RuntimeSet)
        }
        config          = $configInfo
        checks          = @($script:Results)
        embedded        = [ordered]@{
            knownBuilds      = @($script:KnownBuilds)
            knownPrograms    = @($script:KnownPrograms)
            knownDlls        = @($script:KnownDlls)
            loaderOffsets    = @($script:LoaderOffsets)
            patchExpectations = $script:PatchExpectations
            buildInfoV111    = $script:BuildInfoV111
            obfuscatedStringOffsets = [ordered]@{
                blobSize = $script:ObfStringBlobSize
                main     = [ordered]@{ source = 'onebot/analysis/offsets.json'; count = @(ConvertFrom-DoctorOffsetList $script:ObfStringMainText).Count; values = @(ConvertFrom-DoctorOffsetList $script:ObfStringMainText) }
                bridge   = [ordered]@{ source = 'onebot/analysis/offsets_bridge.json'; count = @(ConvertFrom-DoctorOffsetList $script:ObfStringBridgeText).Count; values = @(ConvertFrom-DoctorOffsetList $script:ObfStringBridgeText) }
            }
            helperIncompatibleClients = @($script:HelperIncompatibleClients)
        }
        summary         = $summary
        advice          = @($script:Advice)
    }
    ConvertTo-Json -InputObject $jsonDocument -Depth 12
} else {
    $summaryColor = 'Green'
    if ($summary.Status -eq 'WARN') { $summaryColor = 'Yellow' }
    if ($summary.Status -eq 'FAIL') { $summaryColor = 'Red' }
    Write-DoctorLine ''
    Write-DoctorLine ('== 汇总 ==') 'Cyan'
    Write-DoctorLine ('结果：{0}    PASS={1}  WARN={2}  FAIL={3}  INFO={4}  SKIP={5}    退出码={6}' -f $summary.Status, $summary.Pass, $summary.Warn, $summary.Fail, $summary.Info, $summary.Skip, $summary.ExitCode) $summaryColor
    if ($script:Advice.Count -gt 0) {
        Write-DoctorLine ''
        Write-DoctorLine '建议：' 'Cyan'
        foreach ($adviceItem in $script:Advice) {
            Write-DoctorLine ('  - ' + $adviceItem) 'Gray'
        }
    }
    Write-DoctorLine ''
    Write-DoctorLine ('提示：JSON 输出请用 -Json；自检请用 -SelfTest。退出码：0=PASS/INFO/SKIP，1=WARN，2=FAIL。') 'DarkGray'
}

exit $exitCode
