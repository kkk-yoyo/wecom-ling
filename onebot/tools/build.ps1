# build.ps1 -- compile OneBot v11 shim from source, then re-patch the original 1.11.0 exe.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File build.ps1 [-NoRun]
#   ONEBOT_ORIG_EXE=C:\path\to\original.exe powershell -File build.ps1
#
# Inputs (not stored in this repo, see legacy/native/README.md):
#   original exe  : 微灵1.11.0_免卡密.exe (SHA256 4F2954A7...5BA24A)
#   WeCom 5.0.13.6005 x86 installed
# Auto-fetched from nuget.org when absent (cached under onebot\lib\cache):
#   dnlib 4.5.0, Newtonsoft.Json 13.0.3
#
# Output:
#   onebot\output\OneBotShim.dll
#   onebot\output\<name>-OneBotV11-1.11.0.exe
param(
    [switch]$NoRun,
    [string]$OriginalExe
)

$ErrorActionPreference = 'Stop'

$ToolsDir  = $PSScriptRoot
$RepoRoot  = Split-Path -Parent (Split-Path -Parent $ToolsDir)
$Csc       = 'C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe'
$NetStd    = 'C:\Windows\Microsoft.NET\Framework\v4.0.30319\netstandard.dll'
$OutDir    = Join-Path $RepoRoot 'onebot\output'
$CacheDir  = Join-Path $RepoRoot 'onebot\lib\cache'
$ShimSrc   = Join-Path $RepoRoot 'onebot\src\WxSocketClient.cs'

if (-not (Test-Path $Csc))    { throw "csc.exe not found: $Csc" }
if (-not (Test-Path $ShimSrc)){ throw "shim source not found: $ShimSrc" }

New-Item -ItemType Directory -Force $OutDir   | Out-Null
New-Item -ItemType Directory -Force $CacheDir | Out-Null

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
function Get-NuGetAsset {
    param(
        [string]$Package,
        [string]$Version,
        [string]$LibRelPath,   # e.g. lib/net45/dnlib.dll
        [string]$FileName
    )
    $expanded = Join-Path $CacheDir ("{0}.{1}" -f $Package, $Version)
    $asset    = Join-Path $expanded ($LibRelPath -replace '/', '\')
    if (Test-Path $asset) { return $asset }

    $nupkg = Join-Path $CacheDir ("{0}.{1}.nupkg" -f $Package, $Version)
    $zip   = Join-Path $CacheDir ("{0}.{1}.zip" -f $Package, $Version)
    if (-not (Test-Path $zip)) {
        $url = "https://api.nuget.org/v3-flatcontainer/$($Package.ToLower())/$Version/$($Package.ToLower()).$Version.nupkg"
        Write-Host "downloading $Package $Version ..." -ForegroundColor Cyan
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri $url -OutFile $nupkg -UseBasicParsing
        } catch {
            throw ("cannot download {0} {1} from nuget.org and no local copy at {2}`n" +
                   "Place {3} there manually (offline). Error: {4}") -f $Package, $Version, $asset, $FileName, $_.Exception.Message
        }
        Move-Item $nupkg $zip -Force
    }
    Expand-Archive -Path $zip -DestinationPath $expanded -Force
    if (-not (Test-Path $asset)) { throw "package $Package $Version missing $LibRelPath" }
    return $asset
}

function Resolve-OriginalExe {
    param([string]$Explicit)
    $candidates = @()
    if ($Explicit)            { $candidates += $Explicit }
    if ($env:ONEBOT_ORIG_EXE) { $candidates += $env:ONEBOT_ORIG_EXE }
    $candidates += @(
        (Join-Path $RepoRoot 'onebot\tests\lib\WeComSever.exe')
    )
    # Auto-detect the pristine 1.11.0 build anywhere at repo root by exact size
    # (the patched output is a few KB larger, so sizes are distinct).
    Get-ChildItem -Path $RepoRoot -File -Filter '*.exe' -ErrorAction SilentlyContinue |
        ForEach-Object { if ($_.Length -eq 51472896) { $candidates += $_.FullName } }
    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return (Resolve-Path $c).Path }
    }
    throw ("original 1.11.0 exe not found. Put the pristine 1.11.0 exe at the repo root, " +
           "or pass -OriginalExe <path>, or set ONEBOT_ORIG_EXE. See legacy/native/README.md.")
}

function Assert-Sha256 {
    param([string]$Path, [string]$Expected, [string]$What)
    $actual = (Get-FileHash -Path $Path -Algorithm SHA256).Hash
    if ($actual -ne $Expected) {
        throw ("$What SHA256 mismatch`n  file    : $Path`n  expected: $Expected`n  actual  : $actual`n" +
               "Refusing to patch a different build; see legacy/native/README.md.")
    }
    Write-Host "  SHA256 OK: $What" -ForegroundColor Green
}

# ---------------------------------------------------------------------------
# 1. dependencies
# ---------------------------------------------------------------------------
Write-Host "== dependencies ==" -ForegroundColor Cyan
$Newtonsoft = Join-Path $RepoRoot 'onebot\tests\lib\Newtonsoft.Json.dll'
if (-not (Test-Path $Newtonsoft)) {
    $Newtonsoft = Get-NuGetAsset -Package 'Newtonsoft.Json' -Version '13.0.3' -LibRelPath 'lib/net45/Newtonsoft.Json.dll' -FileName 'Newtonsoft.Json.dll'
}
$Dnlib = Join-Path $RepoRoot 'onebot\lib\dnlib\lib\net45\dnlib.dll'
if (-not (Test-Path $Dnlib)) {
    $Dnlib = Get-NuGetAsset -Package 'dnlib' -Version '4.5.0' -LibRelPath 'lib/net45/dnlib.dll' -FileName 'dnlib.dll'
}
$DnlibDst = Join-Path $ToolsDir 'dnlib.dll'
Copy-Item $Dnlib $DnlibDst -Force
Write-Host "  newtonsoft = $Newtonsoft"
Write-Host "  dnlib      = $Dnlib"

# ---------------------------------------------------------------------------
# 2. original exe (input, verified before and after patching)
# ---------------------------------------------------------------------------
Write-Host "== original exe ==" -ForegroundColor Cyan
$Original = Resolve-OriginalExe -Explicit $OriginalExe
Write-Host "  original = $Original"
Assert-Sha256 -Path $Original -Expected '4F2954A7149B318B4A69F7D407302EAED67A2911F27084C289DD35BF0F5BA24A' -What 'original exe'

# ---------------------------------------------------------------------------
# 3. compile shim (C# 5, x86; needs the original exe only as reference assembly)
# ---------------------------------------------------------------------------
Write-Host "== compile shim ==" -ForegroundColor Cyan
$ShimOut = Join-Path $OutDir 'OneBotShim.dll'
& $Csc /nologo /platform:x86 /target:library "/out:$ShimOut" `
    "/r:$Newtonsoft" "/r:$Original" `
    /r:System.dll /r:System.Core.dll /r:System.Xml.dll $ShimSrc
if ($LASTEXITCODE -ne 0) { throw "shim compile failed (exit $LASTEXITCODE)" }
Write-Host ("  shim = {0} ({1} bytes)" -f $ShimOut, (Get-Item $ShimOut).Length) -ForegroundColor Green

# ---------------------------------------------------------------------------
# 4. compile and run PatchOneBot
# ---------------------------------------------------------------------------
Write-Host "== compile patcher ==" -ForegroundColor Cyan
$PatchExe = Join-Path $ToolsDir 'PatchOneBot.exe'
& $Csc /nologo /target:exe "/out:$PatchExe" "/r:$NetStd" "/r:$DnlibDst" (Join-Path $ToolsDir 'PatchOneBot.cs')
if ($LASTEXITCODE -ne 0) { throw "patcher compile failed (exit $LASTEXITCODE)" }
Write-Host "  patcher = $PatchExe" -ForegroundColor Green

if ($NoRun) { Write-Host "NoRun: stopping before patch step." -ForegroundColor Yellow; return }

Write-Host "== run patch ==" -ForegroundColor Cyan
$env:ONEBOT_ORIG_EXE = $Original
Push-Location $ToolsDir
try {
    & $PatchExe
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
if ($code -ne 0) { throw "PatchOneBot failed (exit $code)" }

$OutputExe = Get-ChildItem -Path $OutDir -File -Filter '*-OneBotV11-1.11.0.exe' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime | Select-Object -Last 1 | ForEach-Object { $_.FullName }
if (-not $OutputExe -or -not (Test-Path $OutputExe)) { throw "output exe missing in $OutDir" }
Write-Host ("BUILD OK -> {0} ({1} bytes)" -f $OutputExe, (Get-Item $OutputExe).Length) -ForegroundColor Green
