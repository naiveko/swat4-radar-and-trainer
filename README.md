# SWAT 4 雷达 Mod 与 Cheat Engine 修改器

SWAT 4（GOG 黄金版，32 位 Unreal Engine 2）的两个单机工具，**同一份产物同时支持本体与资料片**：

- **本体** `Swat4.exe`（`Content\System\`）
- **资料片** `Swat4X.exe`（SWAT 4: The Stetchkov Syndicate，`ContentExpansion\System\`）

两个工具：

- **外部雷达 Mod v1.2.0**：C# WinForms 透明置顶覆盖层，按世界坐标实时标出敌人（红）、人质（绿）、SWAT 队友（蓝）：屏内画头顶菱形 + 名字 + 距离，屏外贴左右边缘画方向箭头；F8 开/关，F9 只留最近敌人。只读 `PROCESS_VM_READ`，不注入 DLL、不改游戏内存、不改游戏文件。**无圆形雷达盘**。按窗口类名（`Swat4UnrealWWindowsViewportWindow` / `Swat4XUnrealWWindowsViewportWindow`）+ 进程模块名自动选偏移集。v1.2.0：脏区刷新 + 字体缓存 + 无 WinForms 双缓冲 + `RefreshMs` 配置（4K 下 1% low 从 26 回到 72，详见 `radar-mod/README.md`「性能」）。
- **Cheat Engine 修改器 v1.2.0**：CE 7.6 `.CT` 表，双版本自动识别：本体走 `engine.dll+0x797FF8 → +0xB4 → +0x30 → +0x398`，资料片走 `engine.dll+0x7B2E68 → +0xB4 → +0x30 → +0x398`；一键 = 无限生命（玩家）+ 无限弹药（当前武器）+ 队友锁血（4 名 SWAT 队员）+ 无限道具（投掷物 / C2 破门炸药 / 开锁器 / 破门楔 / 手铐 / 胡椒喷雾等可用标志位与弹数写回）。另含只读状态显示：玩家生命值、当前弹匣剩余、弹匣容量。

> 仅用于单人离线游戏与学习交流，请自备正版游戏。本仓库不包含游戏本体或任何游戏资源文件。本项目与游戏开发商、发行商无关联。

## 仓库内容

| 路径 | 内容 |
| --- | --- |
| `radar-mod/` | 外部雷达 Mod：C# 源码、编译脚本、可执行文件、启动脚本、配置与详细说明 |
| `radar-mod/bin/Swat4Radar.exe` | 雷达 Mod 可执行文件（.NET Framework 4.x / WinForms，无需额外运行库；本体 + 资料片通用） |
| `radar-mod/bin/Swat4Radar.ini` | 默认配置（Range / Fov / MaxMarkers / ToggleKey=F8 / ModeKey=F9 / ShowDistance / ShowOfficers / ShowHostages / UnitsPerMeter / Log / RefreshMs） |
| `radar-mod/README.md` | 内存依据（含两版偏移）、分类规则、投影公式、运行前提（两版都要窗口模式）、配置项、实机验证记录与已知限制 |
| `cheat-table/SWAT 4 修改器.CT` | Cheat Engine 7.6 修改表（v1.2.0，本体 + 资料片通用，运行期按进程自动选偏移集） |
| `cheat-table/启动游戏并加载修改器.bat` | 未检测到 `Swat4.exe` 时先启动本体，再启动 CE 并加载本表 |
| `cheat-table/启动资料片并加载修改器.bat` | 同上，启动的是 `ContentExpansion\System\Swat4X.exe` |
| `cheat-table/使用说明.md` | 修改器功能、两版偏移对照表、一键脚本逻辑、CE 内实测记录（本体 + 资料片）与未验证项 |
| `launcher/无边框全屏启动.ps1` | 无边框全屏启动脚本（非独占，铺满整块显示器 = 按显示器原始分辨率渲染，1080p 屏 1920×1080、4K 屏 3840×2160；`-Width/-Height` 可固定窗口；默认把画质全部写成最高，`-KeepQuality` 可跳过，亮度/对比度/伽马不动；本体 + 资料片；只选 ≥1920×1080 的显示器，资料片自动补 dgVoodoo2 包装，窗口出现后压成 WS_POPUP 无边框） |
| `launcher/无边框全屏启动.bat` | 双击入口：转发到同目录 .ps1（菜单选 1 本体 / 2 资料片） |
| `launcher/README.md` | 启动脚本用法、原理与实测记录 |
| `LICENSE` | GNU GPL-3.0 |

## 雷达 Mod

### 功能

- **敌人 / 人质 / 队友三类标记**：`SwatEnemy`（红 255,70,70）、`SwatHostage`（绿 110,255,150）、`OfficerRedOne/RedTwo/BlueOne/BlueTwo`（蓝 90,170,255）。
- 屏内：头顶菱形 + 名字 + 距离（`敌人 20.8m`）；屏外：左右边缘三角箭头 + 名字 + 距离，两侧各按方位角排一列（合计最多 8 个箭头）。
- 顶部状态行：`SWAT 4 雷达  HP 100  敌人 4  人质 4  队友 4  最近敌人 20.8m`。
- **F8** 开关覆盖层（默认开）；**F9** 切换「仅最近敌人」（只留距离最近的那个敌人）。
- 置顶无边框、`WS_EX_TRANSPARENT` 点击穿透、`WS_EX_NOACTIVATE` 不抢焦点（SWAT 4 是置顶窗口，一失焦就自缩）；跟随游戏客户区移动/缩放；`SetProcessDPIAware` 按物理像素绘制（150% 缩放实测对齐）。
- 不做圆形雷达盘，只用颜色标记 + 标签。

### 使用（重要：游戏必须窗口化或非独占无边框全屏）

覆盖层是 Layered 窗口，要靠桌面合成才能显示。SWAT 4 若以独占全屏运行（会切桌面到 800×600）就看不到任何覆盖层。

**推荐：一键无边框全屏（非独占，默认铺满显示器 + 画质全最高）** —— 双击 `launcher\无边框全屏启动.bat`，菜单选 `1` 本体 / `2` 资料片（或命令行 `powershell -NoProfile -ExecutionPolicy Bypass -File launcher\无边框全屏启动.ps1 base|exp`）：
自动把游戏 ini 写成窗口化（`StartupFullscreen=False`、`;Suppress=WindowedMode`、`XPos/YPos=0`、首次改前备份 `.bak_bfs`），窗口宽高默认 = 所选显示器原始分辨率（4K 屏 3840×2160，铺满整屏；UE2 视口 = 窗口客户区，所以 4K 铺满 = 以 3840×2160 渲染；想要 1920×1080 窗口加 `-Width 1920 -Height 1080`，在 4K 屏上只占左上 1/4）；默认把画质全部写成最高（`RenderDetail=3` + 各子项 High + 纹理 UltraHigh + 动态光源/贴花/投影/镜面全开，**亮度/对比度/伽马不动**，`-KeepQuality` 可跳过）；**资料片自动从本体复制 dgVoodoo2 三件套**（资料片窗口化走系统 d3d9 会白屏，补 dgVoodoo2 后正常）；以 `-windowed -nointro` 启动并把窗口压成无边框（WS_POPUP，`0x94000000`）钉在显示器左上角。详见 `launcher/README.md`。

手动改法（800×600 小窗口也能用）：

1. **本体** `Swat4.ini`：把 `Suppress=WindowedMode` 改成 `;Suppress=WindowedMode`；`StartupFullscreen=False`；`WindowedViewportX=800`、`WindowedViewportY=600`；`WindowedViewportXPos=0`、`WindowedViewportYPos=0`。`dgVoodoo.conf`：`FullScreenMode = false`，`WindowedAttributes = borderless,alwaysontop`（可选）。
2. **资料片** `Swat4X.ini`：同样改 `;Suppress=WindowedMode`、`StartupFullscreen=False`、`WindowedViewportX/Y=800/600`、`WindowedViewportXPos/YPos=0`；资料片目录没有 dgVoodoo 三件套时窗口化会白屏，需从本体 `Content\System\` 复制 `D3D9.dll` / `D3DImm.dll` / `dgVoodoo.conf` 过去（`launcher` 脚本会自动做）。
3. 或带参数启动：`Swat4.exe -windowed -nointro` / `Swat4X.exe -windowed -nointro`。

进游戏后：主菜单选 **CAREER** → 任务（不要选 TRAINING）→ 运行 `radar-mod\bin\Swat4Radar.exe` 或 `radar-mod\启动雷达.bat`（本体/资料片同一个 exe，自动识别）。

**实测**：本体与资料片在 3840×2160 无边框铺满（4K + 画质全最高）下雷达覆盖层均正常；装简体中文补丁（v1.5）后同样正常（补丁只替换 `*.int` 文本 + `SwatFonts.utx`，不动 exe/dll，偏移不变）。本体 Food Wall Restaurant、资料片 FunTime Amusements 任务中雷达均正常（资料片日志 `TARGET Swat4X(资料片) client=7B2E68 gnames=28E358` → `STATUS ok`）。

**性能（1% low）**：4K 全最高画质下，无雷达 FPS 144 / 1% low 128；开雷达 v1.1.0 时 1% low 26（每帧整窗清黑重画）；v1.2.0 改脏区刷新后 1% low 72（FPS 仍 144）。这个 72 是「分层覆盖层持续改动全屏范围内像素」的合成代价，与刷新频率、CPU 占用无关；按 F8 关掉覆盖层即回到 ~140。详见 `radar-mod/README.md`「性能（1% low）」。

### 截图

CAREER → Food Wall Restaurant（Normal），出生点走廊里 4 名队友近在眼前：

![onscreen markers](radar-mod/screenshots/01-onscreen-markers.png)

出生点面向餐厅后巷：屏内 4 个菱形（`敌人 20.8m` / `敌人 41.3m` / `人质 26.3m` / `人质 40.0m`）+ 左侧 7 个、右侧 5 个离屏箭头：

![offscreen arrows](radar-mod/screenshots/02-offscreen-arrows.png)

按 F8 关闭覆盖层后的纯游戏画面：

![f8 off](radar-mod/screenshots/03-f8-off.png)

**资料片** `Swat4X.exe` · CAREER → FunTime Amusements 出生点（同一 exe，自动切到资料片偏移集）：`HP 100 敌人 7 人质 9 队友 4 最近敌人 11.2m`：

![expansion](radar-mod/screenshots/04-expansion-swat4x.png)

### 实现与限制（摘要，完整见 `radar-mod/README.md`）

- 基址链（**两版只有模块全局偏移不同**）：本体 `engine.dll+0x797FF8` / 资料片 `engine.dll+0x7B2E68` → `+0xB4` → `+0x30` → `+0x398`(Pawn)；`Pawn+0xB0`(Level) → `+0x2C`(Actors TArray)；`Pawn+0x174` 坐标 / `+0x4FC` 生命 / `+0x4D8` EyeHeight；`PC+0x180` Pitch/Yaw（**Pawn 的 Pitch 恒 0，要用 PC 的**）/ `PC+0x3A4` FovAngle；GNames：本体 `core.dll+0x28C2C0` / 资料片 `core.dll+0x28E358`；窗口类：`Swat4UnrealWWindowsViewportWindow` / `Swat4XUnrealWWindowsViewportWindow`。
- 模块基址用 Toolhelp32 取（64 位 .NET 读 WOW64 目标的 `Process.Modules` 拿不到 32 位模块）。
- 只按世界坐标投影，不做视线遮挡（隔墙也显示）；`z+68` 当头顶；同屏标签挤在一起会叠字；1 秒一次实体表重扫（刷怪点新刷的敌人最迟 1 秒后出现）。
- 未验证：本体/资料片各自其它任务的逐关验证。

## Cheat Engine 修改器

- 表内 5 段脚本（4 个单项 + 1 个一键），激活后每 40ms 写回：`Pawn+0x4FC` Health=100；`Pawn+0x3F4`（资料片 `+0x418`）的 `Available` 位域 bit0（按 `S.pocketLocked` 槽位 4–9、12–14、16、17 锁）；`PepperSpray`（`RoundBasedWeapon` 子类）`+0x3D4/+0x3D8`（资料片 `+0x3D8/+0x3DC`）写 10/999；`GObjObjects`（本体 `core.dll+0x294354` / 资料片 `core.dll+0x2963EC`）按类名找 `OfficerRedOne/RedTwo/BlueOne/BlueTwo` 写 Health。
- **投掷物 / 破门道具 / 开锁器 / 手铐 / 胡椒喷雾 全部走「无限道具」**（SWAT 4 没有门卡这类道具）。
- 已验证（CE 7.6 内，`使用说明.md` 有逐项表）：本体与资料片都是「单项激活 → 人为破坏 HP/位/弹数 → 10 tick 全恢复；取消激活后不再恢复；`★ 一键开启` 4/4 子项全开；关闭后全部停；结束恢复内存原值」。
- 未验证：投掷物逐个丢出数数、训练关、资料片其它任务。

## 兼容性

| 项目 | 说明 |
| --- | --- |
| 游戏版本 | SWAT 4 GOG 黄金版：本体 `Swat4.exe`（2016-12-19 构建）+ 资料片 `Swat4X.exe`（The Stetchkov Syndicate，`ContentExpansion\System\`），两版都支持 |
| 系统 | Windows 10/11 x64；.NET Framework 4.x（WinForms） |
| 运行环境 | 雷达覆盖层要求窗口化或非独占无边框全屏窗口（`launcher\无边框全屏启动.bat` 一键达成：默认铺满显示器、按显示器原始分辨率渲染；CE 修改器不要求） |
| 汉化补丁 | 简体中文补丁（`SWAT 4 原版+资料片简体中文补丁包 v1.5`，不随本仓库分发）只替换 `*.int` 本地化文本与 `SwatFonts.utx` 字体包，不动 exe/dll → 雷达偏移、CE 偏移、启动器都不受影响；已在本体 + 资料片 4K 无边框下实测通过（补丁本体为 `*.sch`，装法：改名 `.sch`→`.int` 覆盖 `Content\System\` / `ContentExpansion\System\`，`SwatFonts.sch_utx`→`SwatFonts.utx` 覆盖 `Content\Textures\`） |
| 游戏目录 | 本体 `G:\SWAT 4\Content\System\`（`Swat4.exe`、`Engine.dll`、`Core.dll`、dgVoodoo2 的 `D3D9.dll` / `D3DImm.dll` / `dgVoodoo.conf`）；资料片 `G:\SWAT 4\ContentExpansion\System\`（`Swat4X.exe`、自己的 `Engine.dll` / `Core.dll`、`Swat4X.ini`；窗口化需从本体复制 dgVoodoo2 三件套，`launcher` 脚本会自动复制） |

## 许可协议

GNU GPL-3.0，见 [LICENSE](LICENSE)。

## 免责声明

本项目仅供单人离线游戏、逆向学习与 Mod 开发交流，不得用于多人对战或任何商业用途。使用修改器/覆盖层前请自行评估风险；作者不对使用本工具造成的任何后果负责。游戏及相关素材版权归其各自权利人所有。