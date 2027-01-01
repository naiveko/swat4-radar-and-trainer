# SWAT 4 无边框全屏启动（非独占 · 铺满显示器 · 画质全最高）

`无边框全屏启动.ps1` + `无边框全屏启动.bat`：让 **本体** `Swat4.exe` 与 **资料片** `Swat4X.exe` 在分辨率 ≥ 1920×1080 的显示器上，以**非独占模式的全屏**（borderless fullscreen window，无边框窗口）**铺满整块显示器**运行；默认同时把**画质设置全部写成最高**（亮度 / 对比度 / 伽马不动）。

不是 UE2 的 `StartupFullscreen=True` 独占全屏——那个会切桌面分辨率（降到 800×600）并绕过桌面合成，雷达覆盖层会看不见。这里是「窗口 + 去边框」，桌面保持原样，属于非独占模式的全屏。

> **v2（2027-01-01 重写）**：以前窗口写死 1920×1080，在 4K 屏上只占左上角 1/4。现在默认窗口 = 所选显示器的**原始分辨率**（4K 屏就是 3840×2160，真正铺满）；想要旧的 1920×1080 窗口加 `-Width 1920 -Height 1080`。另新增默认「画质全部最高」。

## 用法

- 双击 `无边框全屏启动.bat` → 菜单选 `1` 本体 / `2` 资料片 / `0` 退出；
- 或命令行：
  - `powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 base`
  - `powershell -NoProfile -ExecutionPolicy Bypass -File 无边框全屏启动.ps1 exp`
  - 参数依次认：`base`=`1`=`swat4`=`本体`，`exp`=`2`=`x`=`swat4x`=`资料片`
- 可选参数：
  - `-Width 1920 -Height 1080`：固定窗口尺寸（两个都给；默认都是 0 = 铺满显示器）
  - `-KeepQuality`：本次不改画质，保留 ini 里现有画质
  - `-GameRoot 'G:\SWAT 4'`：游戏根目录
- 脚本不退出，直到游戏退出；期间每 250ms 巡检一次，游戏若把窗口改回带框或改大小就再压回无边框。游戏退出后脚本打印「游戏已退出。」并结束。

## 它做什么

1. **选显示器**：枚举显示器，只看分辨率 ≥ 1920×1080 的（主显示器满足就用主显示器，否则用面积最大的那台）；一台都不满足直接报错退出。
2. **改 ini**（`Content\System\Swat4.ini` / `ContentExpansion\System\Swat4X.ini` 的 `[WinDrv.WindowsClient]`）：
   - `WindowedViewportX=<winW>`、`WindowedViewportY=<winH>`（默认 = 所选显示器原始分辨率）
   - `WindowedViewportXPos=0`、`WindowedViewportYPos=0`
   - `StartupFullscreen=False`
   - `Suppress=WindowedMode` 统一写成 `;Suppress=WindowedMode`
   - 首次修改前把原文件备份为 `<ini>.bak_bfs`
3. **画质全部最高**（默认；`-KeepQuality` 跳过）。只写画质相关键，**`Brightness` / `Contrast` / `Gamma` 不在此列，绝不碰**：
   - `[Engine.RenderConfig]`：`RenderDetail=3`（Very High 预设）、`WorldDetail=High`、`TextureDetail=High`、`Allow20Shaders=True`、`DisableExtraAntiPortalClip=False`、`DisableBspBumpDynamicSpecular=False`、`FluidSurfaceDetail=High`、`DynamicShadowDetail=High`、`GlowEffectDetail=High`、`BumpmapDetail=High`、`UseRealtimeMirrors=True`
   - `[WinDrv.WindowsClient]`：`TextureDetailInterface=High`、`TextureDetailTerrain/WeaponSkin/PlayerSkin/World/RenderMap/Lightmap=UltraHigh`、`ScreenFlashes/Decals/Coronas/DecoLayers/Projectors=True`、`NoLighting=False`、`NoDynamicLights=False`、`NoFractalAnim=False`
   - 注：游戏退出时会把 `[WinDrv.WindowsClient]` 里那几项 `TextureDetail*` 写回 Normal 等旧值，这是游戏自己保存设置；下次用脚本启动会重新写成最高。
4. **资料片补 dgVoodoo2 包装**：`ContentExpansion\System\` 里若没有 `D3D9.dll` / `D3DImm.dll` / `dgVoodoo.conf`，从本体 `Content\System\` 复制过去。
   原因：资料片在窗口化下走系统 d3d9 会**白屏**——日志停在加载完 `swat_splashscene` 之后、画面纯白不进主菜单（独占全屏反而正常）；本体目录自带 dgVoodoo2，所以本体没有这个问题。补上同款 dgVoodoo2 后资料片窗口化正常（主菜单右下角可见 dgVoodoo 水印）。
5. 以 `-windowed -nointro` 启动游戏。
6. **无边框化**：等到游戏窗口出现（窗口类 `Swat4UnrealWWindowsViewportWindow` / `Swat4XUnrealWWindowsViewportWindow`）→ `SetWindowLong(GWL_STYLE)` 改成 `WS_POPUP | WS_VISIBLE`（`0x14CB0000` → `0x94000000`，去掉标题栏/边框/系统菜单/最小化最大化按钮）→ `SetWindowPos` 钉到所选显示器左上角 `(monitor.Left, monitor.Top)`、`winW × winH`（默认整屏）。

## 为什么「铺满」= 按显示器原始分辨率渲染

UE2 的渲染视口就是窗口客户区：窗口尺寸一变，引擎收到 `WM_SIZE` 就 `SetRes` 到同尺寸。所以无边框铺满 4K 屏时游戏以 **3840×2160** 渲染（实测 144fps），没有「窗口 4K、内部 1080p 上采样」的开关。试过、不行的路：

- dgVoodoo 的 `[DirectX] Resolution` 强制分辨率：窗口化下无效；
- dgVoodoo 全屏属性 `AppControlledScreenMode=false + FullScreenMode=false + WindowedAttributes=borderless,fullscreensize + ScalingMode=stretched + StartupFullscreen=True`：窗口被撑成 3840×2146 客户区 → UE2 `SetRes 3840x2146` → `CreateDevice failed (E_OUTOFMEMORY)` → `UD3DRenderDevice::SetRes` 崩溃；
- `FullscreenAttributes=fake` + `StartupFullscreen=True`：回退成带框窗口 1926×1120 黑屏；窗口化后发 Alt+Enter 仍是真实独占切换（桌面降到 1920×1080）；UE2 没有控制台（`~` 无反应）。

想固定 1920×1080 窗口（在 4K 屏上只占左上角 1/4）：加 `-Width 1920 -Height 1080`。

## 实测（2027-01-01，3840×2160@144Hz 150% 缩放）

| 测试 | 结果 |
| --- | --- |
| 本体 `Swat4.exe` | ✅ 窗口 `(0,0)-(3840,2160)`、style `0x94000000`；`Swat4.log`：`Enter SetRes: 3840x2160 Fullscreen 0`；CAREER → Food Wall Restaurant 任务中画面 / 雷达正常 |
| 资料片 `Swat4X.exe` | ✅ 窗口 `(0,0)-(3840,2160)`、style `0x94000000`；中文菜单（生涯 / 新增功能 / 快速行动 / 设置 / 制作人员）；CAREER → FunTime Amusements 任务中雷达正常 |
| 画质（视频设置面板实际显示） | ✅ 渲染细节=非常高；辉光 / 凹凸贴图 / 动态阴影 / 纹理 / 世界细节=高；允许 PS 2.0 着色器=是；渲染镜面反射=是；屏幕分辨率=3840x2160 |
| 亮度 / 对比度 / 伽马 | ✅ 0.60 / 0.60 / 1.20，脚本未改动 |
| 回归 | ✅ 装完简体中文补丁（v1.5）后重测：本体 / 资料片主菜单、生涯界面、任务简报、任务内 HUD 文案全是中文，启动器、雷达覆盖层照常工作 |

装汉化补丁的办法（供参考，不随本仓库分发）：把补丁里的 `*.sch` 改名成 `*.int` 覆盖 `Content\System\` / `ContentExpansion\System\`，`SwatFonts.sch_utx` 改名 `SwatFonts.utx` 覆盖 `Content\Textures\`；只动文本与字体包，不动 exe / dll。

## 备注 / 已知限制

- 资料片窗口化白屏的现象在**补 dgVoodoo2 之前**复现过多次（800×600、1920×1080、带不带无边框都一样白）；补上 `D3D9.dll`/`D3DImm.dll`/`dgVoodoo.conf` 后立刻正常。
- dgVoodoo 会遮挡游戏画面右下角水印（`dgVoodoo`），不影响使用。
- 屏幕分辨率小于 1920×1080 时脚本直接报错，不会硬跑。
- 4K 屏铺满 = 以 3840×2160 渲染。想压回 1080p 渲染只能用 `-Width 1920 -Height 1080`，此时窗口只占屏幕左上角 1/4（无边框窗口不能「窗口 4K、画面 1080p 放大」——见上）。
- 4K + 全最高画质 + 雷达 Mod 下 144fps 稳定，但开着雷达时 1% low 约 72（无雷达 128）——那是雷达覆盖层刷新的代价，与启动器 / 分辨率 / 画质无关，详见 `radar-mod/README.md`「性能」。
