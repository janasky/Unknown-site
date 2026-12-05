<#
.SYNOPSIS
    一键装上 Unknown 控制台：从 GitHub Release 取最新的 exe，落到本机，加进 PATH。

.DESCRIPTION
    只连 github.com / api.github.com，不经过任何网盘或镜像。
    装到的位置：%LOCALAPPDATA%\Programs\Unknown\Unknown.exe
    装完开一个新的终端窗口，直接打 Unknown 就能用。

.EXAMPLE
    irm https://raw.githubusercontent.com/janasky/Unknown/master/install.ps1 | iex

.EXAMPLE
    .\install.ps1 -Version 2.28.2     装指定版本
    .\install.ps1 -Force              已经装了就重装（覆盖）
#>
[CmdletBinding()]
param(
    [string]$Version = "",
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$Repo    = "janasky/Unknown"
$DirName = "Unknown"
$ExeName = "Unknown.exe"
$Dest    = Join-Path $env:LOCALAPPDATA "Programs\$DirName"
$ExePath = Join-Path $Dest $ExeName

function Info($m) { Write-Host "  $m" }
function Bad($m)  { Write-Host "  ! $m" -ForegroundColor Red }

Write-Host ""
Write-Host "  Unknown 一键安装" -ForegroundColor Cyan
Write-Host "  ---------------------------------------------"

# 1. 找版本
$api = if ($Version) {
    "https://api.github.com/repos/$Repo/releases/tags/$Version"
} else {
    "https://api.github.com/repos/$Repo/releases/latest"
}
Info "查版本 $api"
try {
    $rel = Invoke-RestMethod -Uri $api -Headers @{ "User-Agent" = "unknown-install" } -TimeoutSec 40
} catch {
    Bad "连不上 GitHub（$($_.Exception.Message)）"
    Bad "也可以手动下：https://github.com/$Repo/releases"
    exit 1
}
$tag = $rel.tag_name
Info "最新版本 $tag"

# 2. 挑附件（只要单文件 exe，不要 fast.zip）
$asset = $rel.assets | Where-Object { $_.name -like "*.exe" } | Select-Object -First 1
if (-not $asset) {
    Bad "这个 Release 里没有 exe 附件，去页面手动下：$($rel.html_url)"
    exit 1
}
Info "附件 $($asset.name)  $([math]::Round($asset.size / 1MB, 1)) MB"

if ((Test-Path $ExePath) -and -not $Force) {
    $old = (Get-Item $ExePath).VersionInfo.FileVersion
    Info "本机已经有 $ExePath（$old），要覆盖就加 -Force"
    exit 0
}

# 3. 下载
New-Item -ItemType Directory -Force -Path $Dest | Out-Null
$tmp = Join-Path $env:TEMP "unknown-$tag.exe"
Info "下载 → $tmp"
try {
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $tmp -TimeoutSec 300
} catch {
    Bad "下载失败：$($_.Exception.Message)"
    exit 1
}
$size = (Get-Item $tmp).Length
if ($size -ne $asset.size) {
    Bad "下下来的大小不对（$size ≠ $($asset.size)），重跑一次"
    Remove-Item $tmp -ErrorAction SilentlyContinue
    exit 1
}

# 4. 落地：换掉正在运行的旧 exe 会失败，先提示
try {
    Move-Item -Force $tmp $ExePath
} catch {
    Bad "写不进 $ExePath —— 控制台可能正开着，关掉再跑一次"
    Remove-Item $tmp -ErrorAction SilentlyContinue
    exit 1
}
Info "装好了 $ExePath"

# 5. 加 PATH（只动用户级 PATH，不碰系统级，不需要管理员）
$userPath = [Environment]::GetEnvironmentVariable("Path", "User")
$parts = @()
if ($userPath) { $parts = $userPath -split ";" | Where-Object { $_ -and $_.Trim() } }
if ($parts -notcontains $Dest) {
    $newPath = (@($parts) + $Dest) -join ";"
    [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
    Info "已把 $Dest 加进用户 PATH"
} else {
    Info "用户 PATH 里已经有 $Dest"
}

# 6. 试跑一下
try {
    $v = & $ExePath -c "ver" 2>$null | Select-Object -First 1
    if ($v) { Info "试跑：$v" }
} catch { }

Write-Host ""
Write-Host "  完事。" -ForegroundColor Green
Write-Host "  开一个新的终端窗口（PATH 才会生效），然后打："
Write-Host "      Unknown" -ForegroundColor Cyan
Write-Host "  卸载：删掉 $Dest 整个文件夹，再把 PATH 里那条删掉即可。"
Write-Host ""
