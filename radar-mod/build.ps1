param(
    [string]$CscPath = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe',
    [string]$Source = (Join-Path $PSScriptRoot 'src\Swat4Radar.cs'),
    [string]$OutDir = (Join-Path $PSScriptRoot 'bin')
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $CscPath)) { throw "找不到 csc.exe：$CscPath" }
if (-not (Test-Path -LiteralPath $Source)) { throw "找不到源文件：$Source" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# 旧版 csc 对含空格和中文的路径有时解析异常，先复制到无空格临时目录编译
$work = Join-Path $env:TEMP 'Swat4RadarBuild'
New-Item -ItemType Directory -Force -Path $work | Out-Null
$srcCopy = Join-Path $work 'Swat4Radar.cs'
$outExe = Join-Path $work 'Swat4Radar.exe'
Copy-Item -LiteralPath $Source -Destination $srcCopy -Force

$argsList = @(
    '/nologo',
    '/target:winexe',
    '/optimize+',
    '/platform:anycpu',
    '/codepage:65001',
    "/out:$outExe",
    '/r:System.dll',
    '/r:System.Core.dll',
    '/r:System.Drawing.dll',
    '/r:System.Windows.Forms.dll',
    $srcCopy
)

& $CscPath @argsList
if ($LASTEXITCODE -ne 0) { throw "编译失败（csc exit $LASTEXITCODE）" }
Copy-Item -LiteralPath $outExe -Destination (Join-Path $OutDir 'Swat4Radar.exe') -Force

$ini = Join-Path $OutDir 'Swat4Radar.ini'
if (-not (Test-Path -LiteralPath $ini)) {
    @'
; SWAT 4 雷达 Mod 配置文件（UTF-8）
[Radar]
; 标记最大距离（米；按 UnitsPerMeter 换算成游戏单位）
Range=60
; 水平视场角（度）；0 = 自动读取游戏 PlayerController.FovAngle（SWAT 4 默认 85）
Fov=0
; 同屏最多显示多少个标记（屏内标记 + 离屏箭头合计，按距离从近到远取）
MaxMarkers=18
; 开关覆盖层的按键（F8 或 0x77 十六进制写法）
ToggleKey=F8
; 切换“仅最近敌人”的按键
ModeKey=F9
; 标记文字是否带距离数值
ShowDistance=1
; 是否显示 SWAT 队友（1/0）
ShowOfficers=1
; 是否显示人质（1/0）
ShowHostages=1
; 1 米 = 多少 Unreal 单位（SDK 注释：1 meter = 50 Unreal distance units）
UnitsPerMeter=50
; 调试日志路径（留空关闭；排查标定问题时填绝对路径）
Log=
'@ | Set-Content -LiteralPath $ini -Encoding UTF8
}
Write-Host "已编译： $(Join-Path $OutDir 'Swat4Radar.exe')"