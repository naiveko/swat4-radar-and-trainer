# SWAT 4 雷达 Mod v1.2.0

SWAT 4（GOG 黄金版）的**外部只读透明覆盖层**雷达，同一份程序同时支持两个可执行文件：

- 本体 `Swat4.exe`（`Content\System\`）
- 资料片 `Swat4X.exe`（SWAT 4: The Stetchkov Syndicate，`ContentExpansion\System\`）

不注入 DLL、不改游戏内存、不改游戏文件；只以 `PROCESS_VM_READ` 打开游戏进程读内存，自己算屏幕投影，用 WinForms 透明置顶窗口把标记画在游戏窗口上面。

> 无圆形雷达盘：只有「屏内头顶菱形标签 + 屏幕边缘方向箭头 + 顶部状态行」。
>
> v1.1.0：同时找 `Swat4UnrealWWindowsViewportWindow` / `Swat4XUnrealWWindowsViewportWindow` 两个窗口类；按进程模块名（`swat4x.exe`）自动切换 offsets（两版 `Engine.dll` / `Core.dll` 是两次构建，只有两处模块全局偏移不同，字段偏移一致）。
>
> v1.2.0：性能优化 + 4K 适配。覆盖层只重画变化的脏区（不再 30Hz 整窗 3840×2160 清黑重画）、字体缓存复用、去掉 WinForms 双缓冲、进程降为 BelowNormal 优先级、置顶重新压回限流 2 秒一次；新增配置项 `RefreshMs`；已实测 4K 无边框全屏（3840×2160）与简体中文版（汉化补丁只改 .int 文本 / 字体包，偏移不变）下正常。详见「性能（1% low）」。

## 文件结构

```
SWAT 4 雷达Mod\
├─ bin\
│  ├─ Swat4Radar.exe      # 编译产物（.NET Framework 4.x，anycpu）
│  └─ Swat4Radar.ini      # 配置（UTF-8）
├─ src\Swat4Radar.cs      # 全部源码（单文件）
├─ screenshots\
│  ├─ 01-onscreen-markers.png   # 队友蓝色菱形标签（本体）
│  ├─ 02-offscreen-arrows.png   # 屏内标记 + 边缘箭头（本体）
│  ├─ 03-f8-off.png              # 按 F8 关闭覆盖层（本体）
│  └─ 04-expansion-swat4x.png    # 资料片 Swat4X.exe · CAREER → FunTime Amusements
├─ preview.png            # 预览图（= 01）
├─ build.ps1              # 用系统自带 csc.exe 重新编译
├─ 启动雷达.bat
├─ 以管理员身份启动雷达.bat
└─ README.md
```

## 功能

- **敌人（红）/ 人质（绿）/ SWAT 队友（蓝）三类标记**：按对象类名（`SwatEnemy` / `SwatHostage` / `OfficerRedOne` 等）分类，规则见下。
- **屏内**：目标头顶画菱形 + 名字 + 距离（如 `敌人 20.8m`）。
- **屏外**（在背后或超出视野）：贴屏幕左右边缘画三角箭头，按方位角排到左右两列，带名字和距离。
- **顶部状态行**：`HP 100  敌人 4  人质 4  队友 4  最近敌人 20.8m`。
- **F8** 开/关覆盖层（边沿触发，游戏里按下切换；**默认开**）。
- **F9** 切换「仅最近敌人」模式（只留距离最近的那一个敌人，其余不画）。
- 覆盖层窗口：`WS_EX_LAYERED | WS_EX_TRANSPARENT`（点击穿透）+ `WS_EX_NOACTIVATE`（不抢游戏焦点，SWAT 4 是置顶窗口，一失焦就自缩）+ `WS_EX_TOOLWINDOW`；每 2 秒用一次 `SetWindowPos(HWND_TOPMOST, SWP_NOACTIVATE|SWP_NOSIZE|SWP_NOMOVE)` 把覆盖层重新压到置顶带最上层（v1.1.0 是每 tick 一次，v1.2.0 限流）。
- 覆盖层尺寸/位置每 tick 跟随游戏窗口 **客户区**（`GetClientRect` + `ClientToScreen`），窗口移动自动跟。
- **双版本自动识别**：启动后轮询两个窗口类；按窗口 PID 枚举模块，看到 `swat4x.exe` 就是资料片（`Swat4X` 偏移集），否则 `swat4.exe` 本体（`Swat4` 偏移集）。日志里会打 `TARGET Swat4(本体)` 或 `TARGET Swat4X(资料片)`。

## ⚠ 运行前提：游戏必须是「窗口」而不是独占全屏

覆盖层是 Layered 窗口，依赖桌面合成（DWM）。SWAT 4（本体与资料片）一旦走独占全屏（会切桌面分辨率到 800×600），DWM 合成被绕过，**任何外部覆盖层都画不出来**（实测：同一会话里最小化游戏后 Layered 窗口立刻可见，游戏全屏时不可见）。

**最省事：用仓库根目录的 `launcher\无边框全屏启动.bat`**（`1` 本体 / `2` 资料片）——把游戏改成 **无边框全屏（非独占）**：默认铺满整块显示器、按显示器原始分辨率渲染（1080p 屏即 1920×1080，4K 屏即 3840×2160），同时把画质全部写成最高（亮度/对比度/伽马不动）；只选 ≥1920×1080 的显示器，资料片自动补 dgVoodoo2。想固定 1080p 窗口加 `-Width 1920 -Height 1080`。下面的手动改法（800×600 小窗口）仍然有效。

手动改法。**本体**（GOG 版自带 dgVoodoo2，文件在 `G:\SWAT 4\Content\System\`）：

1. **`Swat4.ini`**
   - 把 `Suppress=WindowedMode` 前面加 `;` 注释掉（这一行就是「拒绝窗口模式」的开关，见 SWAT 4 wiki）；
   - `StartupFullscreen=False`；
   - `WindowedViewportX=800`、`WindowedViewportY=600`；
   - `WindowedViewportXPos=0`、`WindowedViewportYPos=0`（让客户区落在屏幕左上角；默认 -4/-23 会把客户区左上角顶到屏幕外 8px）。
2. **`dgVoodoo.conf`**（GOG 版自带的 D3D 包装器）
   - `[General] FullScreenMode = false`；
   - `[GeneralExt] WindowedAttributes = borderless,alwaysontop`（可选：去掉标题栏并保持置顶，看上去和全屏一样）；
   - `[GeneralExt] WindowedAttributes` 留空也行，就是个 800×600 的带框窗口。
3. 或直接带启动参数：`Swat4.exe -windowed -nointro`（`-nointro` 跳过片头）。

**资料片**（`G:\SWAT 4\ContentExpansion\System\`，用自己的 `Swat4X.ini`，首次启动后生成；**窗口化必须在目录里放 dgVoodoo2 的 `D3D9.dll` / `D3DImm.dll` / `dgVoodoo.conf`，从本体 `Content\System\` 复制**——没有这三个文件时资料片窗口化会白屏、卡在加载完 `swat_splashscene` 后不进主菜单，而独占全屏反而正常）：

1. **`Swat4X.ini`**
   - 把 `Suppress=WindowedMode` 前面加 `;` 注释掉；
   - `StartupFullscreen=False`；
   - `WindowedViewportX=800`、`WindowedViewportY=600`；
   - `WindowedViewportXPos=0`、`WindowedViewportYPos=0`（默认 -4/-23）。
2. 或直接带启动参数：`Swat4X.exe -windowed -nointro`。

实测（本机 3840×2160@150%，即逻辑 2560×1440）：按上面配好后桌面保持 2560×1440，游戏窗口为 800×600 物理像素的窗口，雷达覆盖层正常显示、F8 可开关。（改之前：`Suppress=WindowedMode` 没注释时，即使 `FullScreenMode=false` + `StartupFullscreen=False`，游戏仍然会切 800×600 全屏。）

**无边框全屏实测（2026-12-29 ～ 12-30，`launcher\无边框全屏启动.ps1`，非独占 1920×1080）**：

| 版本 | 结果 |
| --- | --- |
| 本体 `Swat4.exe` | ✅ 窗口 `(0,0)-(1920,1080)` style `0x94000000`，Food Wall Restaurant 任务中雷达正常（菱形 + 边缘箭头） |
| 资料片 `Swat4X.exe`（补 dgVoodoo2 后） | ✅ 窗口 `(0,0)-(1920,1080)` style `0x94000000`，FunTime Amusements 任务中雷达正常：日志 `TARGET Swat4X(资料片) client=7B2E68 gnames=28E358` → `STATUS ok`，画面 `HP 100 敌人 6 人质 8 队友 4 最近敌人 10.6m` |
| 资料片（补 dgVoodoo2 前） | ❌ 窗口化白屏（1152×648 / 800×600 / 1920×1080、带不带无边框一样）；补 `D3D9.dll`/`D3DImm.dll`/`dgVoodoo.conf` 后正常 |

**v1.2.0 实测（2027-01-01，3840×2160@144Hz，launcher 铺满 + 画质全最高 + 简体中文补丁 v1.5）**：

| 版本 | 结果 |
| --- | --- |
| 本体 `Swat4.exe` | ✅ 窗口 `(0,0)-(3840,2160)` style `0x94000000`，`Swat4.log`：`Enter SetRes: 3840x2160 Fullscreen 0`；中文界面；CAREER → Food Wall Restaurant 任务中雷达正常（屏内 敌人 17.4m / 人质 13.7m 等 + 右侧离屏箭头 队友 6.6m…） |
| 资料片 `Swat4X.exe` | ✅ 窗口 `(0,0)-(3840,2160)` style `0x94000000`；中文界面；CAREER → FunTime Amusements 任务中雷达正常（人质 36.2m / 敌人 29.2m / 队友 4.5m 等） |
| 汉化补丁后的偏移 | ✅ 补丁只替换 `*.int`（本地化文本，源文件是 .sch）+ `SwatFonts.utx`，`Swat4.exe` / `Swat4X.exe` / `Engine.dll` / `Core.dll` 没动 → 两版偏移集照旧可用（上面两行就是汉化后实测） |

## 使用

1. **主菜单选 `CAREER` 进任务**（不要选 `TRAINING`，训练关里没有任务实体）。本体和资料片都走 `CAREER → CREATE/PLAY CAREER → 选任务 → START`。
2. 双击 `启动雷达.bat`（或 `bin\Swat4Radar.exe`）。游戏没开时覆盖层显示「SWAT 4 雷达：等待进入任务…」，游戏开进任务后自动出标记。不必区分本体/资料片，程序自己认。
3. 游戏里按 `F8` 开/关，按 `F9` 切「仅最近敌人」。
4. 退出：任务管理器结束 `Swat4Radar.exe`，或关游戏后它停在「等待 SWAT 4 窗口」。

## 判定规则与内存依据

### 基址链（每次运行都重新取模块基址，ASLR 后地址会变）

```
【本体 Swat4.exe】
engine.dll + 0x797FF8            -> GameClient（ULevel 里的 UClient）
GameClient + 0xB4                -> Viewport（UViewport）
Viewport   + 0x30                -> PlayerController (PC)
PC         + 0x398               -> Pawn（玩家）
Pawn       + 0xB0                -> Level
Level      + 0x2C                -> Actors TArray  { data*, num, max }

【资料片 Swat4X.exe】（v1.1.0 实测）
engine.dll + 0x7B2E68            -> WindowsClient（类名 WindowsClient）
WindowsClient + 0xB4             -> Viewport（类名 WindowsViewport）
Viewport   + 0x30                -> PlayerController（SwatGamePlayerController）
PC         + 0x398               -> Pawn（SwatPlayer）
Pawn       + 0xB0                -> Level
Level      + 0x2C                -> Actors TArray  { data*, num, max }
```

- **两版只有模块全局偏移不同**：指向 Client 的 `engine.dll` 全局（本体 `0x797FF8` / 资料片 `0x7B2E68`）和 `core.dll` 的 `GNames`（本体 `0x28C2C0` / 资料片 `0x28E358`）。资料片的 `Engine.dll`（2005-11-22 构建，6733824 B）与本体（2005-06-08，6615040 B）不是同一份文件，`Core.dll` 也一样（1101824 vs 1093632 B）；`SwatGame.dll` / `SwatEquipment.dll` 等所有模块全部重新编译过，但 **Pawn/PC/Level 的字段偏移实测完全一致**（`Health`、`Location`、`EyeHeight`、`Rotation`、`FovAngle`、`Level`、`Actors`、类名 `SwatEnemy`/`SwatHostage`/`OfficerRedOne…` 都对得上）。
- 窗口类名：本体 `Swat4UnrealWWindowsViewportWindow`；资料片 `Swat4XUnrealWWindowsViewportWindow`（标题 `Swat 4 - The Stetchkov Syndicate`）。
- 模块基址用 `CreateToolhelp32Snapshot(TH32CS_SNAPMODULE|TH32CS_SNAPMODULE32)` + `Module32FirstW/NextW` 取 `engine.dll` / `core.dll`（本进程是 64 位 .NET，`Process.Modules` 拿不到 WOW64 目标的 32 位模块，踩过这个坑）。同一个快照里看到 `swat4x.exe` 即资料片。
- 名称字符串：`Class + 0x20 = FName`（index），`core.dll + GNames`（本体 `0x28C2C0` / 资料片 `0x28E358`），`ent* + 0x0C` 是 UTF-16 字符串。
- 对象头：`Actor + 0x24 = Class`。

### 字段偏移（本体 / 资料片相同）

| 字段 | 偏移 | 说明 |
|---|---|---|
| Pawn.Location | +0x174 | x,y,z `float`（z 为脚底高度） |
| Pawn.Health | +0x4FC | int，`1..200` 才认为是「已进任务」 |
| Pawn.EyeHeight | +0x4D8 | float，实测 46~57 浮动（蹲/站） |
| PC.Rotation | +0x180 | `Pitch, Yaw, Roll` 三个 int，65536 = 360°（**取 PC 的，不取 Pawn 的**：Pawn+0x180 的 Pitch 恒为 0，不随俯仰更新，踩过坑） |
| PC.FovAngle | +0x3A4 | float，默认 85（水平 FOV） |
| Actor 坐标 | +0x174 | 同类位置（实体 x,y,z） |

比例：SDK 注释 `1 meter = 50 Unreal distance units`（`ReactiveWorldObject.uc:45`），`UnitsPerMeter=50` 可改。

### 分类规则（`KindOf`）

| 类名 | 类别 | 颜色 |
|---|---|---|
| `SwatEnemy` | 敌人 | 红 (255,70,70) |
| `SwatHostage` | 人质 | 绿 (110,255,150) |
| `OfficerRedOne` / `RedTwo` / `BlueOne` / `BlueTwo` | 队友·红1/红2/蓝1/蓝2 | 蓝 (90,170,255) |

其余 `EnemySpawner`、`HostageSpawner`、`SwatAIController`、`SniperPawn` 等不标记；`Health<=0` 的不标记。资料片里这些类名与本体一致，`SwatEnemy`/`SwatHostage`/`OfficerRedOne…` 都能按类名匹配到（资料片任务里同样有 7 敌人 / 9 人质 / 4 队友）。

### 屏幕投影（覆盖层自己算，不读游戏投影矩阵）

```
cam  = (px, py, pz + EyeHeight)
fwd  = (cosP·cosY, cosP·sinY, sinP)
right= (-sinY, cosY, 0)
up   = (-sinP·cosY, -sinP·sinY, cosP)
d    = (ent.x - cam.x, ent.y - cam.y, ent.z + HEAD_OFFSET - cam.z)   // HEAD_OFFSET = 68（头顶）
fwdv = d·fwd;  rgt = d·right;  upv = d·up;  ang = atan2(rgt, fwdv)
halfFov = Fov/2;  focal = (W/2)/tan(halfFov);  cx=W/2, cy=H/2
屏内：fwdv > 5 且 |ang| <= halfFov × 0.92
      sx = cx + focal·(rgt/fwdv)
      sy = cy - focal·(upv/fwdv)
屏外：ang > 0 画右边缘 (W-44, 130 + 槽位×30)，否则画左边缘 (44, 130 + 槽位×30)
```

实机标定：把准星瞄到 `队友·蓝1` 的 `z+68`（yaw 63.3°、pitch 6.8°）时，准星正好压在蓝1 头盔顶上，菱形落在准星中心；队友在右前方时菱形也在画面右侧（`right` 符号没反）。左右边缘箭头已逐个用 `atan2` 核过（例：yaw 63.3° 时 `敌人 18.9m` 相对方位 +157° → 右边缘）。资料片同一套投影同样对齐（见截图 04）。

## 配置项（`bin\Swat4Radar.ini`，UTF-8）

| 键 | 默认 | 说明 |
|---|---|---|
| `Range` | 60 | 最大标记距离（米） |
| `Fov` | 0 | 水平 FOV（度）；0 = 自动读 `PC.FovAngle` |
| `MaxMarkers` | 18 | 同屏最多标记数（屏内 + 箭头合计，按距离近→远取） |
| `ToggleKey` | F8 | 开/关键（`F8` 或 `0x77`） |
| `ModeKey` | F9 | 「仅最近敌人」键 |
| `ShowDistance` | 1 | 标签带不带距离 |
| `ShowOfficers` | 1 | 显示不显示队友 |
| `ShowHostages` | 1 | 显示不显示人质 |
| `UnitsPerMeter` | 50 | 1 米换算多少 Unreal 单位 |
| `Log` | （空） | 调试日志绝对路径；留空关闭。交付版为空 |
| `RefreshMs` | 33 | 覆盖层刷新间隔（毫秒）；33 ≈ 30Hz。调大能降低雷达进程 CPU（150 → 约 4% 单核），但不会改善游戏 1% low（实测与刷新频率无关） |

## 性能（1% low）

测试环境：3840×2160@144Hz，资料片 4K 无边框铺满 + 画质全最高 + 中文补丁。读数取自 NVIDIA 覆盖层顶栏的 `FPS xx  yy (1%L)`。

| 场景 | FPS | 1% low |
| --- | --- | --- |
| 任务内，**无雷达** | 144 | 124 ～ 128 |
| 任务内，静态覆盖层（画完一帧后不再刷新） | 144 | 142 |
| 任务内，v1.1.0 雷达：每 33ms 整窗 3840×2160 清黑 + 重画 | 129 | **26** |
| 任务内，v1.2.0 雷达：脏区刷新，18 个标记散在屏幕上（`RefreshMs=33`） | 144 | **72** |
| 同上，`RefreshMs=150`（约 7Hz，CPU 4%） | 144 | 72 |
| 同上，只显示 1 个标记（刷新面只在左上角一小块） | 144 | 142 |
| 菜单界面，v1.2.0 雷达（只有顶部两行字要刷） | 144 | 143 |

结论（每一条都做了对照实验）：

- **1% low 掉到 30 的元凶是雷达覆盖层的重绘**：不是 4K 分辨率、不是画质全最高、不是中文补丁、不是 dgVoodoo、也不是启动器。无雷达时 1% low 124～128。
- v1.1.0 每帧整窗清黑重画 → 26；v1.2.0 只重画「上一帧矩形 ∪ 本帧矩形」并按文本实际尺寸收紧 → 26 → 72。
- 余下的 72 是**刷新面积**的代价，其它旋钮都试过、都没用：刷新频率（33ms 与 150ms 同为 72）、雷达进程 CPU（21% 与 4% 同为 72）、`SetWindowPos` 限流、实体每秒重扫、文本绘制换 GDI / 去掉文字、WinForms 双缓冲、多矩形 Region vs 单包围盒。只要刷新区域铺开到全屏（18 个标记散在屏幕上）就是 72；缩到左上角一小块（1 个标记 / 菜单）就是 142～143。这是「半透明分层窗口盖在翻转全屏的游戏上、且持续改动全屏范围内的像素」时 DWM 合成的固定代价，程序侧没有开关能消掉。
- 影响：FPS 仍是 144（不卡顿），只有 1% low 这个统计值变差。要 1% low 好看：任务里按 **F8** 关掉覆盖层（不再刷新 → 等同静态覆盖层，1% low 回到 ~140），或把 `MaxMarkers` 调小。

## 实机验证记录（SWAT 4 GOG 黄金版 · Swat4.exe · CAREER → Food Wall Restaurant / Normal）

| 项目 | 结果 |
|---|---|
| 启动 / 找窗口 / 取 32 位模块基址（engine.dll、core.dll） | ✅ 日志 `BOOT` → `TARGET Swat4(本体) client=797FF8 gnames=28C2C0` → `STATUS ok` |
| 进 CAREER 任务后读到玩家（HP/坐标/朝向/眼高/FOV） | ✅ HP 100，eye 46~57，Fov 85 |
| Actors 表扫描 + 分类：敌人 4 / 人质 4 / 队友 4（共 12） | ✅ 与 `Spawned` 数量一致（`SwatEnemy`×4、`SwatHostage`×4、`OfficerRedOne/RedTwo/BlueOne/BlueTwo`） |
| 屏内菱形位置（对准 `队友·蓝1` z+68 时菱形在准星正中，头盔顶在准星处） | ✅ `screenshots\01-onscreen-markers.png` |
| 屏外左右箭头（左右侧与 atan2 相对方位逐个核对） | ✅ `screenshots\02-offscreen-arrows.png` |
| F8 开/关（边沿触发） | ✅ `screenshots\03-f8-off.png`（关掉后只剩游戏画面） |
| 覆盖层不抢焦点（WS_EX_NOACTIVATE）、不激活游戏窗口、不把游戏顶最小化 | ✅ 游戏一直前台，鼠标键盘不受影响；每 tick 重压 TOPMOST 后 z-order 采样 100/100 覆盖层在游戏之上 |
| 覆盖层跟随客户区（游戏窗口化 800×600） | ✅ 移动到 (0,0) 客户区对齐；改窗口大小/位置会跟 |
| 俯仰（PC.Rotation Pitch） | ✅ 打了 pitch 修正后 `pitch=6.8` 读得到，投影随俯仰正确上移 |
| 点击穿透 | ✅ WS_EX_TRANSPARENT，鼠标点到的是游戏 |

## 资料片实测（v1.1.0 新增 · Swat4X.exe · The Stetchkov Syndicate · CAREER → FunTime Amusements）（2026-12-29）

| 项目 | 结果 |
|---|---|
| 识别窗口类 `Swat4XUnrealWWindowsViewportWindow` + 模块 `swat4x.exe` | ✅ 日志 `TARGET Swat4X(资料片) client=7B2E68 gnames=28E358` → `STATUS ok` |
| 资料片 `Swat4X.ini` 改窗口化（`;Suppress=WindowedMode`、`StartupFullscreen=False`、`WindowedViewportX/Y=800/600`、`XPos/YPos=0`） | ✅ 桌面保持 3840×2160，窗口 800×600，Layered 覆盖层可见 |
| 读玩家（HP/坐标/朝向/眼高/FOV） | ✅ HP 100，pos (-1118.8, 513.7, -56.1)，yaw 100.1，eye 48.0，fov 85.0 |
| Actors 表扫描 + 分类（FunTime Amusements 出生点） | ✅ 敌人 7 / 人质 9 / 队友 4（共 20：`SwatEnemy`×7、`SwatHostage`×9、`OfficerRedOne/RedTwo/BlueOne/BlueTwo`×4） |
| 屏内菱形 + 左右边缘箭头 + 顶部状态行 | ✅ `screenshots\04-expansion-swat4x.png`（`SWAT 4 雷达 HP 100 敌人 7 人质 9 队友 4 最近敌人 11.2m`） |
| 改回本体 `Swat4.exe` 复测（同一 exe） | ✅ 日志 `TARGET Swat4(本体) client=797FF8 gnames=28C2C0`，Food Wall Restaurant 里照常出标记（敌人 3 / 人质 4 / 队友 4） |

## 未验证与已知限制

| 项目 | 说明 |
|---|---|
| **独占全屏不可用** | 见「运行前提」。必须窗口化（本体改 `Swat4.ini` + `dgVoodoo.conf`；资料片改 `Swat4X.ini`） |
| 资料片其它任务 | 只在 CAREER 第一关 FunTime Amusements 实测（出生点全员满血在场）；其它任务/新武器（如新增的装备）未逐关验证，但类名/偏移同一套 |
| 遮挡/透视 | 只按世界坐标画标记，不做视线遮挡（隔墙也会显示）——这是设计如此 |
| 敌人头部位置的偏移 | 统一用 `z + 68`（CollisionHeight），蹲下/探头时头会低于菱形一点 |
| 屏内标记不防重叠 | 4 名队友挤在一起时标签会叠字（截图 01 可见） |
| 动态出生点 | `EnemySpawner/HostageSpawner` 新刷出的敌人要等下一次 1 秒扫描才出现（`ScanActors` 每 1 s 一次；每 tick 只更新已有实体坐标/血量） |
| 只测了「Food Wall Restaurant / Normal」（本体）与「FunTime Amusements」（资料片） | 其它任务结构相同，但没有逐关验证 |
| 高 DPI | 程序调用 `SetProcessDPIAware()`，坐标按物理像素；150% 缩放下实测对齐 |
| 4K / 1% low | v1.2.0 在 3840×2160 下正常（雷达按客户区 3840×2160 投影）。开着覆盖层刷新时 1% low 约 72（无雷达 128），FPS 仍 144；详见「性能（1% low）」 |
| 无手柄/无 UI 配置面板 | 只能改 ini |

## 重新编译

```powershell
# 直接跑仓库里的脚本（用系统自带 .NET Framework 4.x 的 csc.exe，不需要 SDK/VS）
pwsh -NoProfile -File .\build.ps1
# 产物：bin\Swat4Radar.exe（已有 ini 不会覆盖）
```

## 许可

GPL-3.0（见仓库根 LICENSE）。