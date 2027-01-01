<#
  SWAT 4 无边框全屏启动（非独占 · 铺满整块显示器 · 画质全最高）

  作用：
    1. 枚举显示器，只挑「分辨率 >= 1920x1080」的显示器（主显示器满足就用主显示器，否则用面积最大的那台）；
    2. 把游戏 ini 的 [WinDrv.WindowsClient] 写成窗口化、位置 0,0、StartupFullscreen=False，
       窗口宽高默认 = 所选显示器的原始分辨率（1080p 屏写 1920x1080，4K 屏写 3840x2160）；
    3. 默认把画质设置全部写成最高：
         [Engine.RenderConfig]  RenderDetail=3（Very High 预设）+ 各子项 High + PS2.0 着色器 + 实时镜面反射
         [WinDrv.WindowsClient] 各 TextureDetail*=High/UltraHigh + 动态光源 / 贴花 / 光晕 / 投影 / 雾面动画全开
       亮度 / 对比度 / 伽马（Brightness / Contrast / Gamma）一律不动；
    4. 资料片目录若缺 dgVoodoo2 的 D3D9.dll / D3DImm.dll / dgVoodoo.conf，从本体目录复制过去
       （资料片窗口化走系统 d3d9 会白屏；本体目录自带 dgVoodoo2）；
    5. 以 `-windowed -nointro` 启动游戏（本体 Swat4.exe / 资料片 Swat4X.exe）；
    6. 窗口一出现就改成无边框（WS_POPUP，去掉标题栏/边框/系统菜单/最小化最大化按钮），
       并用 SetWindowPos 钉满所选显示器（monitor.Left / monitor.Top，宽高 = 显示器宽高，默认即整屏）；
       之后每 250ms 巡检一次，游戏若把窗口改回带框或改大小就再压回去。脚本不退出，直到游戏退出。

  为什么「铺满」= 按显示器原始分辨率渲染：
    UE2 的渲染视口就是窗口客户区：窗口尺寸一变，引擎收到 WM_SIZE 就 SetRes 到同尺寸。
    所以无边框铺满 4K 屏时游戏以 3840x2160 渲染（实测 144fps）；没有「窗口 4K、内部 1080p 上采样」的开关。
    （dgVoodoo 的强制分辨率在窗口化下实测无效；fullscreensize 会触发 UE2 SetRes 崩溃；fake 全屏属性也挡不住独占切换。）
    想固定 1920x1080 窗口（在 4K 屏上只占左上角 1/4）：加 -Width 1920 -Height 1080。

  为什么是「无边框窗口」而不是独占全屏：
    SWAT 4（Unreal Engine 2）的 StartupFullscreen=True 是独占全屏，会切桌面分辨率；
    雷达 Mod 的 Layered 覆盖层只在桌面合成（DWM）下可见。本脚本走「窗口 + 去边框」，
    桌面保持原分辨率与缩放，属非独占模式的全屏（borderless fullscreen window）。

  用法：
    powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 base
    powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 exp
    不带参数则交互式选择 1=本体 / 2=资料片。
   可选参数：-Width 1920 -Height 1080（固定窗口尺寸，默认 0 = 铺满显示器）
             -KeepQuality（本次不改画质，保留现有 ini 里的画质设置）
             -GameRoot 'G:\SWAT 4'
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Game = '',
    [int]$Width = 0,
    [int]$Height = 0,
    [switch]$KeepQuality,
    [string]$GameRoot = 'G:\SWAT 4'
)

$ErrorActionPreference = 'Stop'

Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class Swat4Borderless
{
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left, Top, Right, Bottom; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct MONITORINFOEX
    {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public int dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szDevice;
    }

    public delegate bool MonitorEnumProc(IntPtr hMonitor, IntPtr hdc, ref RECT lprc, IntPtr lParam);

    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr lprcClip, MonitorEnumProc lpfnEnum, IntPtr dwData);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool GetMonitorInfoW(IntPtr hMonitor, ref MONITORINFOEX lpmi);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr FindWindowW(string lpClassName, string lpWindowName);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT r);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] static extern int SetWindowLongW(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int nIndex);

    // 让本进程按物理像素工作（150% 缩放时也能拿到真实坐标）
    public static string InitDpi()
    {
        bool ctx = false, old = false;
        try { ctx = SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }
        if (!ctx) { try { old = SetProcessDPIAware(); } catch { } }
        return "dpi=" + (ctx || old) + " screen=" + GetSystemMetrics(0) + "x" + GetSystemMetrics(1);
    }

    // 每项："主屏(1/0)|left|top|right|bottom|设备名"
    public static string[] GetMonitors()
    {
        List<string> list = new List<string>();
        MonitorEnumProc cb = delegate(IntPtr hm, IntPtr hdc, ref RECT r, IntPtr data)
        {
            MONITORINFOEX mi = new MONITORINFOEX();
            mi.cbSize = Marshal.SizeOf(typeof(MONITORINFOEX));
            if (GetMonitorInfoW(hm, ref mi))
            {
                list.Add(((mi.dwFlags & 1) != 0 ? "1" : "0") + "|" + mi.rcMonitor.Left + "|" + mi.rcMonitor.Top + "|" + mi.rcMonitor.Right + "|" + mi.rcMonitor.Bottom + "|" + mi.szDevice);
            }
            return true;
        };
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, cb, IntPtr.Zero);
        GC.KeepAlive(cb);
        return list.ToArray();
    }

    public static IntPtr FindGameWindow(string cls)
    {
        return FindWindowW(cls, null);
    }

    public static bool Exists(IntPtr h)
    {
        return h != IntPtr.Zero && IsWindow(h);
    }

    // 设成无边框并把窗口摆到 (x,y) 尺寸 w x hh；返回 true 表示这次真的改了什么
    public static bool Apply(IntPtr h, int x, int y, int w, int hh)
    {
        int style = GetWindowLongW(h, -16); // GWL_STYLE
        // 去掉 WS_CAPTION(0xC00000=WS_BORDER|WS_DLGFRAME)、WS_THICKFRAME(0x40000)、WS_SYSMENU(0x80000)、WS_MINIMIZEBOX(0x20000)、WS_MAXIMIZEBOX(0x10000)
        int newStyle = (style & ~0x00CF0000) | unchecked((int)0x80000000) | 0x10000000; // WS_POPUP | WS_VISIBLE
        bool changed = false;
        if (newStyle != style) { SetWindowLongW(h, -16, newStyle); changed = true; }
        RECT r;
        GetWindowRect(h, out r);
        if (r.Left != x || r.Top != y || (r.Right - r.Left) != w || (r.Bottom - r.Top) != hh)
        {
            SetWindowPos(h, IntPtr.Zero, x, y, w, hh, 0x0020 | 0x0040 | 0x0010); // SWP_FRAMECHANGED|SWP_SHOWWINDOW|SWP_NOACTIVATE
            changed = true;
        }
        else if (changed)
        {
            SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, 0x0020 | 0x0040 | 0x0010 | 0x0001 | 0x0002); // +NOSIZE|NOMOVE
        }
        return changed;
    }

    public static string Describe(IntPtr h)
    {
        if (h == IntPtr.Zero || !IsWindow(h)) return "(no window)";
        RECT r;
        GetWindowRect(h, out r);
        return "win=(" + r.Left + "," + r.Top + ")-(" + r.Right + "," + r.Bottom + ") size=" + (r.Right - r.Left) + "x" + (r.Bottom - r.Top) + " style=0x" + GetWindowLongW(h, -16).ToString("X8");
    }
}
'@

# ---------------- 显示器 ----------------
function Get-MonitorList {
    $list = @()
    foreach ($s in [Swat4Borderless]::GetMonitors()) {
        $p = $s -split '\|'
        $list += [pscustomobject]@{
            Primary = ($p[0] -eq '1')
            Left    = [int]$p[1]
            Top     = [int]$p[2]
            Right   = [int]$p[3]
            Bottom  = [int]$p[4]
            Width   = [int]$p[3] - [int]$p[1]
            Height  = [int]$p[4] - [int]$p[2]
            Device  = $p[5]
        }
    }
    return $list
}

# ---------------- 选游戏 ----------------
$games = @{
    'base' = [pscustomobject]@{ Key = 'base'; Title = 'SWAT 4（本体）'; Exe = 'Swat4.exe'; Dir = 'Content\System'; Ini = 'Swat4.ini'; Class = 'Swat4UnrealWWindowsViewportWindow'; Proc = 'Swat4' }
    'exp'  = [pscustomobject]@{ Key = 'exp'; Title = 'SWAT 4: The Stetchkov Syndicate（资料片）'; Exe = 'Swat4X.exe'; Dir = 'ContentExpansion\System'; Ini = 'Swat4X.ini'; Class = 'Swat4XUnrealWWindowsViewportWindow'; Proc = 'Swat4X' }
}

function Resolve-GameKey([string]$s) {
    $t = $s.Trim().ToLowerInvariant()
    switch ($t) {
        '1' { return 'base' }
        'base' { return 'base' }
        'swat4' { return 'base' }
        '本体' { return 'base' }
        '2' { return 'exp' }
        'exp' { return 'exp' }
        'x' { return 'exp' }
        'swat4x' { return 'exp' }
        '资料片' { return 'exp' }
    }
    return ''
}

$key = ''
if ($Game.Trim() -ne '') {
    $key = Resolve-GameKey $Game
    if ($key -eq '') {
        Write-Host "[错误] 不认识的参数 '$Game'。可用：base（本体）/ exp（资料片）"
        exit 2
    }
} else {
    while ($true) {
        Write-Host ''
        Write-Host '=============================================================='
        Write-Host '  SWAT 4 无边框全屏启动（非独占 · 铺满显示器 · 画质最高）'
        Write-Host '=============================================================='
        Write-Host '  [1] 本体     SWAT 4（Swat4.exe）'
        Write-Host '  [2] 资料片   SWAT 4: The Stetchkov Syndicate（Swat4X.exe）'
        Write-Host '  [0] 退出'
        Write-Host ''
        $ans = ''
        try { $ans = Read-Host '请选择 1 / 2' } catch { Write-Host '[错误] 没有输入。也可以在命令行带参数：base 或 exp'; exit 2 }
        if ($ans.Trim() -eq '0' -or $ans.Trim() -eq 'q') { exit 0 }
        $key = Resolve-GameKey $ans
        if ($key -ne '') { break }
        Write-Host '输入无效，请重新选择。'
    }
}

$g = $games[$key]
$dir = Join-Path $GameRoot $g.Dir
$exe = Join-Path $dir $g.Exe
$ini = Join-Path $dir $g.Ini

if (-not (Test-Path -LiteralPath $exe)) { Write-Host "[错误] 找不到游戏程序：$exe"; exit 1 }
if (-not (Test-Path -LiteralPath $ini)) { Write-Host "[错误] 找不到配置文件：$ini"; exit 1 }

# ---------------- 资料片：补 dgVoodoo2 D3D9 包装 ----------------
# 本体目录里自带 dgVoodoo2（D3D9.dll / D3DImm.dll / dgVoodoo.conf）；资料片目录没有。
# 资料片在窗口化下走系统 d3d9 会白屏（卡在已加载完 swat_splashscene 的画面），
# 补上和本体同款的 dgVoodoo2 包装后窗口化正常，主菜单带 dgVoodoo 水印。
if ($key -eq 'exp') {
    $baseDir = Join-Path $GameRoot 'Content\System'
    foreach ($f in 'D3D9.dll', 'D3DImm.dll', 'dgVoodoo.conf') {
        $dst = Join-Path $dir $f
        if (-not (Test-Path -LiteralPath $dst)) {
            $src = Join-Path $baseDir $f
            if (Test-Path -LiteralPath $src) {
                Copy-Item -LiteralPath $src -Destination $dst
                Write-Host "已复制 $f（dgVoodoo2，来自本体目录）"
            } else {
                Write-Host "[警告] 缺少 $f：资料片窗口化可能白屏（本体目录也找不到该文件）。"
            }
        }
    }
}

# ---------------- 选显示器（>= 1920x1080） ----------------
$minW = 1920
$minH = 1080
$dpiInfo = [Swat4Borderless]::InitDpi()
$mons = @(Get-MonitorList)
$ok = @($mons | Where-Object { $_.Width -ge $minW -and $_.Height -ge $minH })
if ($ok.Count -eq 0) {
    Write-Host "[错误] 没有找到分辨率 >= ${minW}x${minH} 的显示器。当前显示器："
    foreach ($m in $mons) { Write-Host ("  {0}  {1}x{2} @ ({3},{4}){5}" -f $m.Device, $m.Width, $m.Height, $m.Left, $m.Top, $(if ($m.Primary) { '  [主显示器]' } else { '' })) }
    exit 1
}
# 主显示器满足条件就用主显示器，否则用面积最大的那台
$target = $ok | Where-Object { $_.Primary } | Select-Object -First 1
if (-not $target) { $target = $ok | Sort-Object -Property @{ Expression = { $_.Width * $_.Height } } -Descending | Select-Object -First 1 }

# ---------------- 窗口尺寸 ----------------
# 默认铺满整块显示器：宽高 = 显示器原始像素（1080p 屏即 1920x1080，4K 屏即 3840x2160）
if ($Width -gt 0 -and $Height -gt 0) {
    $winW = $Width
    $winH = $Height
    $fillMode = $false
} else {
    $winW = $target.Width
    $winH = $target.Height
    $fillMode = $true
}

# ---------------- 改 ini ----------------
# 通用：按 [段] 改写/补写 键=值。$Groups = 数组，每项 @{ Section='段名'; Keys=[ordered]@{ 键=值 } }
function Set-IniSettings {
    param([string]$Path, [object[]]$Groups)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    foreach ($l in [System.IO.File]::ReadAllLines($Path)) { [void]$lines.Add($l) }

    $sec = ''
    $secHeader = @{}      # 段名小写 -> 段头所在行号
    $seen = @{}           # "段名小写|键名小写" -> $true

    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') {
            $sec = $matches[1].ToLowerInvariant()
            if (-not $secHeader.ContainsKey($sec)) { $secHeader[$sec] = $i }
            continue
        }
        if ($t -match '^;?\s*Suppress\s*=\s*WindowedMode\s*$') { $lines[$i] = ';Suppress=WindowedMode'; continue }
        if ($t -match '^([A-Za-z0-9_]+)\s*=') {
            $k = $matches[1]
            foreach ($g in $Groups) {
                if ($sec -ne $g.Section.ToLowerInvariant()) { continue }
                if ($g.Keys.Contains($k)) {
                    $lines[$i] = "$k=$($g.Keys[$k])"
                    $seen["$sec|$($k.ToLowerInvariant())"] = $true
                }
            }
        }
    }

    foreach ($g in $Groups) {
        $sl = $g.Section.ToLowerInvariant()
        if (-not $secHeader.ContainsKey($sl)) {
            [void]$lines.Add("[$($g.Section)]")
            $secHeader[$sl] = $lines.Count - 1
        }
        $insertAt = $secHeader[$sl] + 1
        $added = 0
        foreach ($k in @($g.Keys.Keys)) {
            if (-not $seen.ContainsKey("$sl|$($k.ToLowerInvariant())")) {
                $lines.Insert($insertAt + $added, "$k=$($g.Keys[$k])")
                $added++
            }
        }
        if ($added -gt 0) {
            # 之后的段头行号顺延
            foreach ($hk in @($secHeader.Keys)) {
                if ($secHeader[$hk] -ge $insertAt) { $secHeader[$hk] = $secHeader[$hk] + $added }
            }
        }
    }

    [System.IO.File]::WriteAllLines($Path, $lines.ToArray(), [System.Text.Encoding]::ASCII)
}

$windowGroups = @(
    @{ Section = 'WinDrv.WindowsClient'; Keys = [ordered]@{
        'WindowedViewportX'    = "$winW"
        'WindowedViewportY'    = "$winH"
        'WindowedViewportXPos' = '0'
        'WindowedViewportYPos' = '0'
        'StartupFullscreen'    = 'False'
    } }
)

# 画质全最高：只写画质相关键；Brightness / Contrast / Gamma 不在此列，绝不碰
$qualityGroups = @(
    @{ Section = 'Engine.RenderConfig'; Keys = [ordered]@{
        'RenderDetail'                  = '3'        # Very High 预设（0=Low 1=Medium 2=High 3=Very High）
        'WorldDetail'                   = 'High'     # 低/中/高 三档里的最高
        'TextureDetail'                 = 'High'     # 1..3 == Low..High
        'Allow20Shaders'                = 'True'     # PS 2.0 着色器
        'DisableExtraAntiPortalClip'    = 'False'
        'DisableBspBumpDynamicSpecular' = 'False'    # 开：BSP 凹凸面上的动态光第二高光通道
        'FluidSurfaceDetail'            = 'High'     # 水面细节
        'DynamicShadowDetail'           = 'High'     # 动态阴影 Off/Low/Medium/High
        'GlowEffectDetail'              = 'High'     # 辉光 Off/Low/Medium/High
        'BumpmapDetail'                 = 'High'     # 凹凸贴图 Off/Low/Medium/High
        'UseRealtimeMirrors'            = 'True'     # 实时镜面反射
    } }
    @{ Section = 'WinDrv.WindowsClient'; Keys = [ordered]@{
        'TextureDetailInterface'   = 'High'
        'TextureDetailTerrain'     = 'UltraHigh'
        'TextureDetailWeaponSkin'  = 'UltraHigh'
        'TextureDetailPlayerSkin'  = 'UltraHigh'
        'TextureDetailWorld'       = 'UltraHigh'
        'TextureDetailRenderMap'   = 'UltraHigh'
        'TextureDetailLightmap'    = 'UltraHigh'
        'ScreenFlashes'            = 'True'
        'NoLighting'               = 'False'
        'Decals'                   = 'True'
        'Coronas'                  = 'True'
        'DecoLayers'               = 'True'
        'Projectors'               = 'True'
        'NoDynamicLights'          = 'False'
        'NoFractalAnim'            = 'False'
    } }
)

$bak = "$ini.bak_bfs"
if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $ini -Destination $bak }

$groups = @($windowGroups)
if (-not $KeepQuality) { $groups += $qualityGroups }
Set-IniSettings -Path $ini -Groups $groups

# ---------------- 启动 / 接管 ----------------
$cls = $g.Class
$modeText = if ($fillMode) { '铺满显示器（无边框全屏窗口）' } else { "固定窗口 $winW x $winH（-Width/-Height 指定）" }
Write-Host ''
Write-Host "游戏      : $($g.Title)"
Write-Host "程序      : $exe"
Write-Host "配置      : $ini  ->  WindowedViewportX=$winW, WindowedViewportY=$winH, StartupFullscreen=False"
Write-Host "显示器    : $($target.Device)  $($target.Width)x$($target.Height) @ ($($target.Left),$($target.Top))$(if ($target.Primary) { '  [主显示器]' } else { '' })"
Write-Host "目标窗口  : 无边框（非独占，WS_POPUP） $winW x $winH @ ($($target.Left),$($target.Top))  [$modeText]"
if ($KeepQuality) { Write-Host '画质      : 未改动（-KeepQuality）' }
else { Write-Host '画质      : 全部最高（RenderDetail=3 Very High、各子项 High、纹理 UltraHigh、动态光源/贴花/投影/镜面全开；亮度/对比度/伽马未动）' }
Write-Host ''

$hwnd = [Swat4Borderless]::FindGameWindow($cls)
$proc = Get-Process -Name $g.Proc -ErrorAction SilentlyContinue | Select-Object -First 1

if ([Swat4Borderless]::Exists($hwnd)) {
    Write-Host "检测到游戏窗口已在运行：不重复启动，直接摆成无边框 $winW x $winH。"
} else {
    Write-Host "启动游戏：$($g.Exe) -windowed -nointro"
    $env:__COMPAT_LAYER = 'RunAsInvoker'
    $proc = Start-Process -FilePath $exe -ArgumentList '-windowed', '-nointro' -WorkingDirectory $dir -PassThru

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 90) {
        $hwnd = [Swat4Borderless]::FindGameWindow($cls)
        if ($hwnd -ne [IntPtr]::Zero) { break }
        if ($proc.HasExited) { Write-Host '[错误] 游戏进程已退出，没有创建游戏窗口。'; exit 1 }
        Start-Sleep -Milliseconds 300
    }
    if ($hwnd -eq [IntPtr]::Zero) { Write-Host "[错误] 90 秒内没等到游戏窗口（$cls）。"; exit 1 }
}

Write-Host ('窗口已找到：' + [Swat4Borderless]::Describe($hwnd))
Write-Host '保持本窗口开着：游戏若把窗口改回带框或改大小，会自动再压回无边框；游戏退出后本脚本自动结束。'
Write-Host ''

# ---------------- 看门狗：每 250ms 检查一次样式 / 位置 / 尺寸 ----------------
while ($true) {
    if (-not [Swat4Borderless]::Exists($hwnd)) {
        if ($proc.HasExited) { break }
        $hwnd = [Swat4Borderless]::FindGameWindow($cls)
        if ($hwnd -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 300; continue }
    }
    try {
        if ([Swat4Borderless]::Apply($hwnd, $target.Left, $target.Top, $winW, $winH)) {
            Write-Host ("[{0}] 已应用无边框 {1}x{2} @ ({3},{4})：{5}" -f (Get-Date -Format 'HH:mm:ss'), $winW, $winH, $target.Left, $target.Top, [Swat4Borderless]::Describe($hwnd))
        }
    } catch {
        # 窗口正在销毁等瞬态错误，忽略，下一轮再看
    }
    Start-Sleep -Milliseconds 250
}

Write-Host '游戏已退出。'
exit 0
