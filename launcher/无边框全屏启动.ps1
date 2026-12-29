<#
  SWAT 4 无边框全屏启动（非独占模式 · 1920x1080）

  作用：
    1. 枚举显示器，只挑「分辨率 >= 1920x1080」的显示器（主显示器满足就用主显示器，否则用面积最大的那个）；
    2. 把游戏 ini 的 [WinDrv.WindowsClient] 写成窗口化 1920x1080、位置 0,0、StartupFullscreen=False；
    3. 资料片目录若缺 dgVoodoo2 的 D3D9.dll / D3DImm.dll / dgVoodoo.conf，从本体目录复制过去
       （资料片窗口化走系统 d3d9 会白屏；本体目录自带 dgVoodoo2）；
    4. 以 `-windowed -nointro` 启动游戏（本体 Swat4.exe / 资料片 Swat4X.exe）；
    5. 窗口一出现就改成无边框（WS_POPUP，去掉标题栏/边框/系统菜单/最小化最大化按钮），
       并用 SetWindowPos 钉回所选显示器左上角 (monitor.Left, monitor.Top)、尺寸 1920x1080；
       之后每 250ms 巡检一次，游戏若把窗口改回带框就再压回去。脚本不退出，直到游戏退出。

  为什么是「无边框窗口」而不是独占全屏：
    SWAT 4（Unreal Engine 2）的 StartupFullscreen=True 是独占全屏，会切桌面分辨率；
    雷达 Mod 的 Layered 覆盖层只在桌面合成（DWM）下可见。本脚本走「窗口 + 去边框」，
    桌面保持原分辨率与缩放，属非独占模式的全屏（borderless fullscreen window）。

  用法：
    powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 base
    powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 exp
    不带参数则交互式选择 1=本体 / 2=资料片。
   可选参数：-Width 1920 -Height 1080 -GameRoot 'G:\SWAT 4'
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Game = '',
    [int]$Width = 1920,
    [int]$Height = 1080,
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
        Write-Host '  SWAT 4 无边框全屏启动（非独占模式 · 1920x1080）'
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
$dpiInfo = [Swat4Borderless]::InitDpi()
$mons = @(Get-MonitorList)
$ok = @($mons | Where-Object { $_.Width -ge $Width -and $_.Height -ge $Height })
if ($ok.Count -eq 0) {
    Write-Host "[错误] 没有找到分辨率 >= ${Width}x${Height} 的显示器。当前显示器："
    foreach ($m in $mons) { Write-Host ("  {0}  {1}x{2} @ ({3},{4}){5}" -f $m.Device, $m.Width, $m.Height, $m.Left, $m.Top, $(if ($m.Primary) { '  [主显示器]' } else { '' })) }
    exit 1
}
# 主显示器满足条件就用主显示器，否则用面积最大的那台
$target = $ok | Where-Object { $_.Primary } | Select-Object -First 1
if (-not $target) { $target = $ok | Sort-Object -Property @{ Expression = { $_.Width * $_.Height } } -Descending | Select-Object -First 1 }

# ---------------- 改 ini ----------------
function Set-WindowedIni {
    param([string]$Path, [int]$W, [int]$H)

    $bak = "$Path.bak_bfs"
    if (-not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $Path -Destination $bak }

    $lines = New-Object 'System.Collections.Generic.List[string]'
    foreach ($l in [System.IO.File]::ReadAllLines($Path)) { [void]$lines.Add($l) }

    $wantKeys = @('WindowedViewportX', 'WindowedViewportY', 'WindowedViewportXPos', 'WindowedViewportYPos', 'StartupFullscreen')
    $wantVals = @{ 'WindowedViewportX' = "$W"; 'WindowedViewportY' = "$H"; 'WindowedViewportXPos' = '0'; 'WindowedViewportYPos' = '0'; 'StartupFullscreen' = 'False' }
    $seen = @{}
    $sec = ''
    $hdr = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') {
            $sec = $matches[1]
            if ($sec -eq 'WinDrv.WindowsClient' -and $hdr -lt 0) { $hdr = $i }
            continue
        }
        if ($t -match '^;?\s*Suppress\s*=\s*WindowedMode\s*$') { $lines[$i] = ';Suppress=WindowedMode'; continue }
        if ($sec -eq 'WinDrv.WindowsClient' -and $t -match '^([A-Za-z0-9_]+)\s*=') {
            $k = $matches[1]
            if ($wantVals.ContainsKey($k)) { $lines[$i] = "$k=$($wantVals[$k])"; $seen[$k] = 1 }
        }
    }
    if ($hdr -lt 0) {
        [void]$lines.Add('[WinDrv.WindowsClient]')
        $hdr = $lines.Count - 1
    }
    $insertAt = $hdr + 1
    foreach ($k in $wantKeys) {
        if (-not $seen.ContainsKey($k)) {
            $lines.Insert($insertAt, "$k=$($wantVals[$k])")
            $insertAt++
        }
    }
    [System.IO.File]::WriteAllLines($Path, $lines.ToArray(), [System.Text.Encoding]::ASCII)
}

Set-WindowedIni -Path $ini -W $Width -H $Height

# ---------------- 启动 / 接管 ----------------
$cls = $g.Class
Write-Host ''
Write-Host "游戏      : $($g.Title)"
Write-Host "程序      : $exe"
Write-Host "配置      : $ini  ->  WindowedViewportX=$Width, WindowedViewportY=$Height, StartupFullscreen=False"
Write-Host "显示器    : $($target.Device)  $($target.Width)x$($target.Height) @ ($($target.Left),$($target.Top))$(if ($target.Primary) { '  [主显示器]' } else { '' })"
Write-Host "目标窗口  : 无边框（非独占，WS_POPUP） $Width x $Height @ ($($target.Left),$($target.Top))"
Write-Host ''

$hwnd = [Swat4Borderless]::FindGameWindow($cls)
$proc = Get-Process -Name $g.Proc -ErrorAction SilentlyContinue | Select-Object -First 1

if ([Swat4Borderless]::Exists($hwnd)) {
    Write-Host '检测到游戏窗口已在运行：不重复启动，直接摆成无边框 1920x1080。'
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
Write-Host '保持本窗口开着：游戏若把窗口改回带框，会自动再压成无边框；游戏退出后本脚本自动结束。'
Write-Host ''

# ---------------- 看门狗：每 250ms 检查一次样式 / 位置 / 尺寸 ----------------
while ($true) {
    if (-not [Swat4Borderless]::Exists($hwnd)) {
        if ($proc.HasExited) { break }
        $hwnd = [Swat4Borderless]::FindGameWindow($cls)
        if ($hwnd -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 300; continue }
    }
    try {
        if ([Swat4Borderless]::Apply($hwnd, $target.Left, $target.Top, $Width, $Height)) {
            Write-Host ("[{0}] 已应用无边框 {1}x{2} @ ({3},{4})：{5}" -f (Get-Date -Format 'HH:mm:ss'), $Width, $Height, $target.Left, $target.Top, [Swat4Borderless]::Describe($hwnd))
        }
    } catch {
        # 窗口正在销毁等瞬态错误，忽略，下一轮再看
    }
    Start-Sleep -Milliseconds 250
}

Write-Host '游戏已退出。'
exit 0