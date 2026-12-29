# SWAT 4 无边框全屏启动（非独占模式 · 1920×1080）

`无边框全屏启动.ps1` + `无边框全屏启动.bat`：让 **本体** `Swat4.exe` 与 **资料片** `Swat4X.exe` 在分辨率 ≥ 1920×1080 的显示器上，以**非独占模式的全屏**（borderless fullscreen window，无边框窗口）运行，游戏渲染分辨率 1920×1080。

不是 UE2 的 `StartupFullscreen=True` 独占全屏——那个会切桌面分辨率（降到 800×600）并绕过桌面合成，雷达覆盖层会看不见。这里是「窗口 + 去边框」，桌面保持原样，属于非独占模式的全屏。

## 用法

- 双击 `无边框全屏启动.bat` → 菜单选 `1` 本体 / `2` 资料片 / `0` 退出；
- 或命令行：
  - `powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 base`
  - `powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 exp`
  - 参数依次认：`base`=`1`=`swat4`=`本体`，`exp`=`2`=`x`=`swat4x`=`资料片`
- 可选参数：`-Width 1920 -Height 1080 -GameRoot 'G:\SWAT 4'`
- 脚本不退出，直到游戏退出；期间每 250ms 巡检一次，游戏若把窗口改回带框就再压回无边框。游戏退出后脚本打印「游戏已退出。」并结束。

## 它做什么

1. **选显示器**：枚举显示器，只看分辨率 ≥ 1920×1080 的（主显示器满足就用主显示器，否则用面积最大的那台）；一台都不满足直接报错退出。
2. **改 ini**（`Content\System\Swat4.ini` / `ContentExpansion\System\Swat4X.ini` 的 `[WinDrv.WindowsClient]`）：
   - `WindowedViewportX=1920`、`WindowedViewportY=1080`
   - `WindowedViewportXPos=0`、`WindowedViewportYPos=0`
   - `StartupFullscreen=False`
   - `Suppress=WindowedMode` 统一写成 `;Suppress=WindowedMode`
   - 首次修改前把原文件备份为 `<ini>.bak_bfs`
3. **资料片补 dgVoodoo2 包装**：`ContentExpansion\System\` 里若没有 `D3D9.dll` / `D3DImm.dll` / `dgVoodoo.conf`，从本体 `Content\System\` 复制过去。
   原因：资料片在窗口化下走系统 d3d9 会**白屏**——日志停在加载完 `swat_splashscene` 之后、画面纯白不进主菜单（独占全屏反而正常）；本体目录自带 dgVoodoo2，所以本体没有这个问题。补上同款 dgVoodoo2 后资料片窗口化正常（主菜单右下角可见 dgVoodoo 水印）。
4. 以 `-windowed -nointro` 启动游戏。
5. **无边框化**：等到游戏窗口出现（窗口类 `Swat4UnrealWWindowsViewportWindow` / `Swat4XUnrealWWindowsViewportWindow`）→ `SetWindowLong(GWL_STYLE)` 改成 `WS_POPUP | WS_VISIBLE`（`0x14CB0000` → `0x94000000`，去掉标题栏/边框/系统菜单/最小化最大化按钮）→ `SetWindowPos` 钉到所选显示器左上角 `(monitor.Left, monitor.Top)`、1920×1080。

## 实测（2026-12-29 ～ 2026-12-30）

测试桌面：2560×1600（≥1920×1080，脚本选 `\\.\DISPLAY1` 通过；本体那轮在 3840×2160@150% 下测）。

| 测试 | 结果 |
| --- | --- |
| 本体 `Swat4.exe` | ✅ 无边框 1920×1080（窗口 `(0,0)-(1920,1080)`、style `0x94000000`），CAREER → Food Wall Restaurant 任务中画面正常，雷达正常出菱形 + 边缘箭头 |
| 资料片 `Swat4X.exe` | ✅ 无边框 1920×1080（同上），CAREER → PLAY CAREER → FunTime Amusements 任务中雷达正常（日志 `TARGET Swat4X(资料片) client=7B2E68 gnames=28E358` → `STATUS ok`；截图 `HP 100 敌人 6 人质 8 队友 4 最近敌人 10.6m`） |
| 游戏内窗口样式 | ✅ 进任务后仍是 `0x94000000` / 1920×1080 @ (0,0)（引擎不重置样式，脚本只应用过一次） |
| 退出 | ✅ 结束游戏进程后脚本打印「游戏已退出。」并退出（exit 0） |

## 备注 / 已知限制

- 资料片窗口化白屏的现象在**补 dgVoodoo2 之前**复现过多次（800×600、1920×1080、带不带无边框都一样白）；补上 `D3D9.dll`/`D3DImm.dll`/`dgVoodoo.conf` 后立刻正常。
- dgVoodoo 会遮挡游戏画面右下角水印（`dgVoodoo`），不影响使用。
- 无边框窗口化后，鼠标按屏幕坐标点即可（1920×1080 窗口 = 屏幕左上角 1:1 像素）。
- 屏幕分辨率小于 1920×1080 时脚本直接报错，不会硬跑。
- 仅支持 1920×1080 窗口（`-Width/-Height` 可改参数，但只实测了 1920×1080）。