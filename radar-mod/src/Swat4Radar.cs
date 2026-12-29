// SWAT 4 雷达 Mod v1.1.0 —— 外部只读透明覆盖层（本体 Swat4.exe + 资料片 Swat4X.exe 双版本）
// 只读 Swat4.exe / Swat4X.exe（GOG 黄金版，32 位 UE2 引擎）的内存：
//   本体：engine.dll+0x797FF8、core.dll+0x28C2C0(GNames)
//   资料片：engine.dll+0x7B2E68、core.dll+0x28E358(GNames)  —— 其余字段偏移两版相同
//   静态链：Client → +0xB4 (Viewport) → +0x30 (PlayerController) → +0x398 (Pawn)
//   Pawn+0xB0 → Level+0x2C (ULevel.Actors TArray) → 逐个 Actor 的 Class 名字
//   类名 = Class+0x20 (FName) → GNames TArray → UTF-16LE 字符串
// 识别 SwatEnemy（敌人）、SwatHostage（人质）、OfficerRedOne/RedTwo/BlueOne/BlueTwo（队友）。
// 不注入 DLL、不写游戏内存、不改游戏文件。F8 开关覆盖层，F9 只保留最近的存活敌人。
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Swat4Radar
{
    internal static class Native
    {
        public const int PROCESS_VM_READ = 0x0010;
        public const int PROCESS_QUERY_INFORMATION = 0x0400;

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr OpenProcess(int access, bool inherit, int pid);
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", SetLastError = true, EntryPoint = "ReadProcessMemory")]
        public static extern bool ReadProcessMemory(IntPtr hProcess, IntPtr addr, byte[] buf, IntPtr size, out IntPtr read);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern IntPtr FindWindow(string cls, string title);
        [DllImport("user32.dll")]
        public static extern bool GetClientRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")]
        public static extern bool ClientToScreen(IntPtr h, ref POINT p);
        [DllImport("user32.dll")]
        public static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll")]
        public static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")]
        public static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")]
        public static extern short GetAsyncKeyState(int vk);
        [DllImport("user32.dll")]
        public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")]
        public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")]
        public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

        // 64 位进程枚举 32 位目标模块必须用 Toolhelp32（Process.Modules 对 WOW64 目标拿不到 32 位模块）
        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr CreateToolhelp32Snapshot(uint flags, uint pid);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern bool Module32FirstW(IntPtr hSnapshot, ref MODULEENTRY32W lpme);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern bool Module32NextW(IntPtr hSnapshot, ref MODULEENTRY32W lpme);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct MODULEENTRY32W
        {
            public uint dwSize;
            public uint th32ModuleID;
            public uint th32ProcessID;
            public uint GlblcntUsage;
            public uint ProccntUsage;
            public IntPtr modBaseAddr;
            public uint modBaseSize;
            public IntPtr hModule;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)]
            public string szModule;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]
            public string szExePath;
        }

        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int L, T, R, B; }
        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X, Y; }
    }

    internal sealed class Ent
    {
        public uint Addr;
        public int Kind;        // 1 敌人  2 人质  3 队友
        public string Name;     // 敌人 / 人质 / 队友·红1 …
        public float X, Y, Z;
        public int Hp;
    }

    internal sealed class RadarForm : Form
    {
        // ---- engine.dll 静态链（RVA，32 位进程）----
        // 本体 Swat4.exe 与资料片 Swat4X.exe 的 engine.dll / core.dll 是两次不同构建，仅这两处模块全局偏移不同：
        //   engine.dll 指向 Client 的全局：本体 0x797FF8 / 资料片 0x7B2E68
        //   core.dll GNames：本体 0x28C2C0 / 资料片 0x28E358
        int rClient = 0x797FF8;             // 运行时按进程自动切换
        int rGNames = 0x28C2C0;
        bool isExpansion = false;
        const int R_CLIENT_BASE = 0x797FF8, R_GNAMES_BASE = 0x28C2C0;
        const int R_CLIENT_EXP = 0x7B2E68, R_GNAMES_EXP = 0x28E358;
        const int R_VP = 0xB4;
        const int R_CTRL = 0x30;
        const int R_PAWN = 0x398;

        // ---- Actor / Pawn 字段 ----
        const int R_LEVEL = 0xB0;          // Actor.Level
        const int R_LOC = 0x174;           // Location x,y,z (float ×3)，z 为脚底
        const int R_ROT = 0x180;           // Rotation: Pitch / Yaw / Roll (int，65536 = 360°)
        const int R_HP = 0x4FC;            // Health (int32)
        const int R_EYE = 0x4D8;           // EyeHeight (float)
        const int R_OBJ_CLASS = 0x24;      // UObject.Class
        const int R_CLASS_FNAME = 0x20;    // UClass 的 FName 索引
        const int R_LEVEL_ACTORS = 0x2C;   // ULevel.Actors TArray { data, num, max }
        const int R_PC_FOV = 0x3A4;        // PlayerController.FovAngle (float)

        const float HEAD_OFFSET = 68.0f;   // 头顶相对脚底的高度（CollisionHeight=68）

        const int KIND_ENEMY = 1, KIND_HOSTAGE = 2, KIND_OFFICER = 3;

        static readonly Color ColEnemy = Color.FromArgb(255, 70, 70);
        static readonly Color ColHostage = Color.FromArgb(110, 255, 150);
        static readonly Color ColOfficer = Color.FromArgb(90, 170, 255);

        // ---- 配置 ----
        float cfgRangeM = 60f;      // 米
        float cfgFov = 0f;          // 0 = 自动读 FovAngle
        int cfgMaxMarkers = 18;
        int cfgKeyToggle = 0x77;    // F8
        int cfgKeyMode = 0x78;      // F9
        bool cfgShowDistance = true;
        bool cfgShowOfficers = true;
        bool cfgShowHostages = true;
        float cfgUnitsPerMeter = 50f;
        string cfgLog = "";

        // ---- 运行时 ----
        IntPtr gameHwnd = IntPtr.Zero;
        IntPtr hProc = IntPtr.Zero;
        uint pid = 0;
        long engineBase = 0;
        long coreBase = 0;
        System.Windows.Forms.Timer timer = new Timer();
        bool overlayOn = true;
        bool nearestOnly = false;
        bool keyToggleWasDown = false, keyModeWasDown = false;
        bool dataOk = false;
        string statusText = "";

        uint pawnAddr = 0;
        float px, py, pz, eyeH = 40f;
        float pitchRad, yawRad;
        float fovDeg = 85f;
        int hp = -1;

        List<Ent> roster = new List<Ent>();
        Dictionary<uint, Ent> entByAddr = new Dictionary<uint, Ent>();
        Dictionary<uint, string> clsNameCache = new Dictionary<uint, string>();
        Dictionary<int, string> nameByIdx = new Dictionary<int, string>();
        DateTime lastScan = DateTime.MinValue;
        DateTime lastLog = DateTime.MinValue;

        byte[] buf4 = new byte[4];
        byte[] buf8 = new byte[8];
        byte[] buf12 = new byte[12];

        public RadarForm()
        {
            try
            {
                string dir = AppDomain.CurrentDomain.BaseDirectory;
                string ini = Path.Combine(dir, "Swat4Radar.ini");
                if (File.Exists(ini)) LoadIni(ini);
            }
            catch { }

            FormBorderStyle = FormBorderStyle.None;
            TopMost = true;
            ShowInTaskbar = false;
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.Black;
            TransparencyKey = Color.Black;
            DoubleBuffered = true;
            AutoScaleMode = AutoScaleMode.None;
            Text = "SWAT 4 Radar";

            timer.Interval = 33;
            timer.Tick += OnTick;
            timer.Start();
            Log("BOOT log=[" + cfgLog + "] range=" + cfgRangeM + " fov=" + cfgFov + " max=" + cfgMaxMarkers);
        }

        void SetStatus(string s)
        {
            if (s == statusText) return;
            statusText = s;
            Log("STATUS " + s);
        }

        void LoadIni(string ini)
        {
            foreach (string line in File.ReadAllLines(ini, Encoding.UTF8))
            {
                string s = line.Trim();
                if (s.Length == 0 || s.StartsWith(";") || s.StartsWith("[") || s.StartsWith("#")) continue;
                int eq = s.IndexOf('=');
                if (eq <= 0) continue;
                string k = s.Substring(0, eq).Trim();
                string v = s.Substring(eq + 1).Trim();
                try
                {
                    if (k == "Range") cfgRangeM = float.Parse(v, CultureInfo.InvariantCulture);
                    else if (k == "Fov") cfgFov = float.Parse(v, CultureInfo.InvariantCulture);
                    else if (k == "MaxMarkers") cfgMaxMarkers = int.Parse(v, CultureInfo.InvariantCulture);
                    else if (k == "ToggleKey") cfgKeyToggle = ParseKey(v);
                    else if (k == "ModeKey") cfgKeyMode = ParseKey(v);
                    else if (k == "ShowDistance") cfgShowDistance = (v == "1" || v.ToLowerInvariant() == "true");
                    else if (k == "ShowOfficers") cfgShowOfficers = (v == "1" || v.ToLowerInvariant() == "true");
                    else if (k == "ShowHostages") cfgShowHostages = (v == "1" || v.ToLowerInvariant() == "true");
                    else if (k == "UnitsPerMeter") cfgUnitsPerMeter = float.Parse(v, CultureInfo.InvariantCulture);
                    else if (k == "Log") cfgLog = v;
                }
                catch { }
            }
            if (cfgRangeM < 3) cfgRangeM = 3;
            if (cfgMaxMarkers < 1) cfgMaxMarkers = 1;
            if (cfgUnitsPerMeter < 1) cfgUnitsPerMeter = 50;
            if (cfgFov != 0 && (cfgFov < 30 || cfgFov > 140)) cfgFov = 0;
        }

        static int ParseKey(string v)
        {
            v = v.Trim().ToUpperInvariant();
            if (v.StartsWith("0X")) return int.Parse(v.Substring(2), NumberStyles.HexNumber, CultureInfo.InvariantCulture);
            if (v.Length > 1 && v[0] == 'F')
            {
                int n;
                if (int.TryParse(v.Substring(1), out n) && n >= 1 && n <= 12) return 0x6F + n; // F1=0x70
            }
            if (v.Length == 1) return (int)v[0];
            return 0x77;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                // WS_EX_LAYERED | WS_EX_TRANSPARENT（点击穿透）| WS_EX_NOACTIVATE（不抢游戏焦点）| WS_EX_TOOLWINDOW
                cp.ExStyle |= 0x80000 | 0x20 | 0x08000000 | 0x80;
                return cp;
            }
        }

        // 显示时不激活：SWAT 4 是置顶窗口，失去焦点会自己最小化
        protected override bool ShowWithoutActivation
        {
            get { return true; }
        }

        void Log(string s)
        {
            if (string.IsNullOrEmpty(cfgLog)) return;
            try { File.AppendAllText(cfgLog, DateTime.Now.ToString("HH:mm:ss.fff ") + s + "\r\n"); } catch { }
        }

        // ---------- 进程 / 模块 ----------
        bool EnsureGame()
        {
            if (gameHwnd != IntPtr.Zero && Native.IsWindow(gameHwnd)) { }
            else
            {
                // 本体窗口类 Swat4UnrealWWindowsViewportWindow；资料片窗口类 Swat4XUnrealWWindowsViewportWindow
                gameHwnd = Native.FindWindow("Swat4UnrealWWindowsViewportWindow", null);
                if (gameHwnd == IntPtr.Zero) gameHwnd = Native.FindWindow("Swat4XUnrealWWindowsViewportWindow", null);
            }
            if (gameHwnd == IntPtr.Zero) { dataOk = false; SetStatus("等待 SWAT 4 窗口"); return false; }

            uint p = 0;
            Native.GetWindowThreadProcessId(gameHwnd, out p);
            if (p != pid)
            {
                if (hProc != IntPtr.Zero) Native.CloseHandle(hProc);
                hProc = IntPtr.Zero; pid = 0; engineBase = 0; coreBase = 0;
                entByAddr.Clear(); clsNameCache.Clear(); nameByIdx.Clear(); roster.Clear();
                if (p != 0)
                {
                    IntPtr h = Native.OpenProcess(Native.PROCESS_VM_READ | Native.PROCESS_QUERY_INFORMATION, false, (int)p);
                    if (h != IntPtr.Zero)
                    {
                        LoadModuleBases(p);
                        if (engineBase != 0 && coreBase != 0) { hProc = h; pid = p; }
                        else { Native.CloseHandle(h); h = IntPtr.Zero; SetStatus("找不到 engine.dll / core.dll 模块（pid=" + p + "）"); }
                    }
                    else SetStatus("OpenProcess 失败（pid=" + p + "）");
                }
            }
            return hProc != IntPtr.Zero && engineBase != 0;
        }

        void LoadModuleBases(uint p)
        {
            IntPtr snap = Native.CreateToolhelp32Snapshot(0x08 | 0x10, p); // TH32CS_SNAPMODULE | TH32CS_SNAPMODULE32
            if (snap == IntPtr.Zero || snap == new IntPtr(-1)) { Log("SNAP ERR " + Marshal.GetLastWin32Error()); return; }
            isExpansion = false;
            try
            {
                Native.MODULEENTRY32W me = new Native.MODULEENTRY32W();
                me.dwSize = (uint)Marshal.SizeOf(typeof(Native.MODULEENTRY32W));
                if (Native.Module32FirstW(snap, ref me))
                {
                    do
                    {
                        string mn = (me.szModule ?? "").ToLowerInvariant();
                        if (mn == "engine.dll") engineBase = me.modBaseAddr.ToInt64();
                        else if (mn == "core.dll") coreBase = me.modBaseAddr.ToInt64();
                        else if (mn == "swat4x.exe") isExpansion = true;
                        else if (mn == "swat4.exe") isExpansion = false;
                    } while (Native.Module32NextW(snap, ref me));
                }
                else Log("MODULE32 ERR " + Marshal.GetLastWin32Error());
            }
            finally { Native.CloseHandle(snap); }
            rClient = isExpansion ? R_CLIENT_EXP : R_CLIENT_BASE;
            rGNames = isExpansion ? R_GNAMES_EXP : R_GNAMES_BASE;
            Log("TARGET " + (isExpansion ? "Swat4X(资料片)" : "Swat4(本体)") + " client=" + rClient.ToString("X") + " gnames=" + rGNames.ToString("X"));
        }

        bool ReadMem(long addr, byte[] buf)
        {
            IntPtr got;
            return Native.ReadProcessMemory(hProc, new IntPtr(addr), buf, new IntPtr(buf.Length), out got) && got.ToInt32() >= buf.Length;
        }
        uint U32(long a) { return ReadMem(a, buf4) ? BitConverter.ToUInt32(buf4, 0) : 0u; }
        int I32(long a) { return ReadMem(a, buf4) ? BitConverter.ToInt32(buf4, 0) : 0; }
        float F32(long a) { return ReadMem(a, buf4) ? BitConverter.ToSingle(buf4, 0) : float.NaN; }

        string FNameStr(uint fv)
        {
            int idx = (int)(fv & 0xFFFF);
            int num = (int)(fv >> 16);
            string s;
            if (!nameByIdx.TryGetValue(idx, out s))
            {
                s = null;
                uint namesData = U32(coreBase + rGNames);
                if (namesData != 0)
                {
                    uint ent = U32((long)namesData + (long)idx * 4);
                    if (ent != 0)
                    {
                        byte[] sb = new byte[128];
                        if (ReadMem((long)ent + 0x0C, sb))
                        {
                            int n = 0;
                            while (n + 1 < sb.Length - 1 && (sb[n] != 0 || sb[n + 1] != 0)) n += 2;
                            s = Encoding.Unicode.GetString(sb, 0, n);
                        }
                    }
                }
                if (s == null) s = "";
                nameByIdx[idx] = s;
            }
            if (num > 1) return s + "_" + (num - 1).ToString(CultureInfo.InvariantCulture);
            return s;
        }

        string ClassName(uint cls)
        {
            string cn;
            if (clsNameCache.TryGetValue(cls, out cn)) return cn;
            cn = FNameStr(U32((long)cls + R_CLASS_FNAME));
            clsNameCache[cls] = cn;
            return cn;
        }

        static int KindOf(string cn, out string label)
        {
            label = null;
            if (cn == "SwatEnemy") { label = "敌人"; return KIND_ENEMY; }
            if (cn == "SwatHostage") { label = "人质"; return KIND_HOSTAGE; }
            if (cn.StartsWith("Officer"))
            {
                string tag = cn.Substring("Officer".Length);
                if (tag == "RedOne") label = "队友·红1";
                else if (tag == "RedTwo") label = "队友·红2";
                else if (tag == "BlueOne") label = "队友·蓝1";
                else if (tag == "BlueTwo") label = "队友·蓝2";
                else label = "队友·" + tag;
                return KIND_OFFICER;
            }
            return 0;
        }

        bool ReadPlayer()
        {
            if (engineBase == 0) return false;
            uint cli = U32(engineBase + rClient); if (cli == 0) { SetStatus("主菜单 / 未进入任务"); return false; }
            uint vp = U32((long)cli + R_VP); if (vp == 0) { SetStatus("未找到 Viewport"); return false; }
            uint pc = U32((long)vp + R_CTRL); if (pc == 0) { SetStatus("未找到 PlayerController"); return false; }
            uint pawn = U32((long)pc + R_PAWN); if (pawn == 0) { SetStatus("未找到玩家 Pawn"); return false; }

            int h = I32((long)pawn + R_HP);
            if (h < 1 || h > 200) { SetStatus("等待进入任务（主菜单 → CAREER）"); return false; }

            byte[] loc = new byte[20];
            if (!ReadMem((long)pawn + R_LOC, loc)) return false;
            float x = BitConverter.ToSingle(loc, 0), y = BitConverter.ToSingle(loc, 4), z = BitConverter.ToSingle(loc, 8);
            if (float.IsNaN(x) || float.IsNaN(y) || float.IsNaN(z)) return false;
            if (Math.Abs(x) > 30000 || Math.Abs(y) > 30000 || Math.Abs(z) > 5000) return false;

            // 视角朝向取 PlayerController 的 Rotation（Pawn.Rotation 的 Pitch 不随俯仰更新，恒为 0）
            byte[] rotb = new byte[12];
            int pit = 0, yaw = 0;
            if (ReadMem((long)pc + R_ROT, rotb)) { pit = BitConverter.ToInt32(rotb, 0); yaw = BitConverter.ToInt32(rotb, 4); }
            float eh = F32((long)pawn + R_EYE);
            if (float.IsNaN(eh) || eh < 0 || eh > 300) eh = 40f;
            float fv = F32((long)pc + R_PC_FOV);
            if (float.IsNaN(fv) || fv < 40 || fv > 140) fv = (cfgFov > 0 ? cfgFov : 85f);

            pawnAddr = pawn; hp = h; px = x; py = y; pz = z;
            pitchRad = pit * (float)(Math.PI / 32768.0);
            yawRad = yaw * (float)(Math.PI / 32768.0);
            eyeH = eh; fovDeg = (cfgFov > 0 ? cfgFov : fv);
            SetStatus("ok");
            return true;
        }

        void ScanActors()
        {
            if (pawnAddr == 0) return;
            uint level = U32((long)pawnAddr + R_LEVEL);
            if (level == 0) return;
            uint data = U32((long)level + R_LEVEL_ACTORS);
            int num = I32((long)level + R_LEVEL_ACTORS + 4);
            if (data == 0 || num <= 0 || num > 20000) return;
            byte[] arr = new byte[num * 4];
            if (!ReadMem(data, arr)) return;

            List<Ent> list = new List<Ent>();
            for (int i = 0; i < num; i++)
            {
                uint o = BitConverter.ToUInt32(arr, i * 4);
                if (o == 0) continue;
                Ent e;
                if (!entByAddr.TryGetValue(o, out e))
                {
                    uint cls = U32((long)o + R_OBJ_CLASS);
                    if (cls == 0) continue;
                    string cn = ClassName(cls);
                    string label;
                    int kind = KindOf(cn, out label);
                    if (kind == 0) continue;
                    e = new Ent();
                    e.Addr = o; e.Kind = kind; e.Name = label;
                    entByAddr[o] = e;
                }
                if (e.Kind == KIND_OFFICER && !cfgShowOfficers) continue;
                if (e.Kind == KIND_HOSTAGE && !cfgShowHostages) continue;
                ReadEnt(e);
                list.Add(e);
            }
            roster = list;
            lastScan = DateTime.Now;
        }

        void ReadEnt(Ent e)
        {
            if (!ReadMem((long)e.Addr + R_LOC, buf12)) return;
            e.X = BitConverter.ToSingle(buf12, 0);
            e.Y = BitConverter.ToSingle(buf12, 4);
            e.Z = BitConverter.ToSingle(buf12, 8);
            e.Hp = I32((long)e.Addr + R_HP);
        }

        // ---------- 主循环 ----------
        void OnTick(object sender, EventArgs e)
        {
            try { TickCore(); }
            catch (Exception ex) { Log("TICK ERR " + ex.GetType().Name + ": " + ex.Message + " @ " + ex.StackTrace); }
        }

        void TickCore()
        {
            PollKeys();

            if (!EnsureGame())
            {
                dataOk = false;
                if (Visible && overlayOn) { } // 继续显示“等待”提示
                if (!overlayOn && Visible) Visible = true;
                Invalidate();
                return;
            }

            Native.RECT rc;
            Native.GetClientRect(gameHwnd, out rc);
            Native.POINT origin = new Native.POINT();
            Native.ClientToScreen(gameHwnd, ref origin);
            int w = rc.R - rc.L, h = rc.B - rc.T;
            if (w > 0 && h > 0 && (Bounds.Width != w || Bounds.Height != h || Left != origin.X || Top != origin.Y))
                Bounds = new Rectangle(origin.X, origin.Y, w, h);

            // SWAT 4 主窗口自己带 WS_EX_TOPMOST；每次 tick 把覆盖层重新压回置顶带最上层（不激活、不抢焦点）
            if (w > 0 && h > 0)
                Native.SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0010);

            bool vis = Native.IsWindowVisible(gameHwnd) && !Native.IsIconic(gameHwnd);
            if (vis != Visible) Visible = vis;

            dataOk = ReadPlayer();
            if (dataOk && (DateTime.Now - lastScan).TotalMilliseconds > 1000) ScanActors();
            if (!dataOk) { roster.Clear(); }

            if (Visible) Invalidate();
        }

        void PollKeys()
        {
            bool down = (Native.GetAsyncKeyState(cfgKeyToggle) & 0x8000) != 0;
            if (down && !keyToggleWasDown) overlayOn = !overlayOn;
            keyToggleWasDown = down;
            bool down2 = (Native.GetAsyncKeyState(cfgKeyMode) & 0x8000) != 0;
            if (down2 && !keyModeWasDown) nearestOnly = !nearestOnly;
            keyModeWasDown = down2;
        }

        // ---------- 绘制 ----------
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(Color.Black);
            if (!overlayOn) return;
            int W = ClientSize.Width, H = ClientSize.Height;
            if (W <= 0 || H <= 0) return;

            using (Font fUi = new Font("Microsoft YaHei", 11f, FontStyle.Bold))
            using (Font fSm = new Font("Microsoft YaHei", 9.5f, FontStyle.Bold))
            using (SolidBrush bText = new SolidBrush(Color.FromArgb(235, 235, 235)))
            {
                g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                if (!dataOk)
                {
                    g.DrawString("SWAT 4 雷达：等待进入任务…（" + statusText + "）", fUi, bText, 24, 24);
                    return;
                }

                DrawMarkers(g, W, H, fSm);

                int nE = 0, nH = 0, nO = 0;
                float near = float.MaxValue;
                foreach (Ent en in roster)
                {
                    if (en.Hp <= 0) continue;
                    if (en.Kind == KIND_ENEMY) { nE++; float d = Dist(en); if (d < near) near = d; }
                    else if (en.Kind == KIND_HOSTAGE) nH++;
                    else if (en.Kind == KIND_OFFICER) nO++;
                }
                string head = string.Format(CultureInfo.InvariantCulture, "SWAT 4 雷达  HP {0}  敌人 {1}  人质 {2}  队友 {3}", hp, nE, nH, nO);
                if (nE > 0) head += string.Format(CultureInfo.InvariantCulture, "  最近敌人 {0:0.0}m", near / cfgUnitsPerMeter);
                if (nearestOnly) head += "  [仅最近敌人]";
                g.DrawString(head, fUi, bText, 22, 18);
                g.DrawString("F8 开关覆盖层   F9 仅最近敌人   红=敌人 绿=人质 蓝=队友", fSm, bText, 22, 46);
            }

            if (Visible && (DateTime.Now - lastLog).TotalMilliseconds > 400) { lastLog = DateTime.Now; LogState(W, H); }
        }

        float Dist(Ent en)
        {
            float dx = en.X - px, dy = en.Y - py, dz = en.Z - pz;
            return (float)Math.Sqrt(dx * dx + dy * dy + dz * dz);
        }

        struct DrawItem { public Ent E; public float Dist, Ang, Fwd; public float Sx, Sy; public bool OnScreen; }

        void DrawMarkers(Graphics g, int W, int H, Font fSm)
        {
            float cx = W * 0.5f, cy = H * 0.5f;
            float halfFov = fovDeg * 0.5f * (float)Math.PI / 180f;
            float focal = cx / (float)Math.Tan(halfFov);

            float cp = (float)Math.Cos(pitchRad), sp = (float)Math.Sin(pitchRad);
            float cw = (float)Math.Cos(yawRad), sw = (float)Math.Sin(yawRad);
            float fx = cp * cw, fy = cp * sw, fz = sp;         // 前
            float rx = -sw, ry = cw;                            // 右
            float ux = -sp * cw, uy = -sp * sw, uz = cp;        // 上
            float camx = px, camy = py, camz = pz + eyeH;

            List<DrawItem> on = new List<DrawItem>();
            List<DrawItem> off = new List<DrawItem>();
            float nearestEnemyDist = float.MaxValue;
            foreach (Ent en in roster)
            {
                if (en.Hp <= 0) continue;
                float d = Dist(en);
                if (d > cfgRangeM * cfgUnitsPerMeter) continue;
                if (d < 0.5f) continue;
                float dx = en.X - camx, dy = en.Y - camy, dz = (en.Z + HEAD_OFFSET) - camz;
                float fwd = dx * fx + dy * fy + dz * fz;
                float rgt = dx * rx + dy * ry;
                float upv = dx * ux + dy * uy + dz * uz;
                float ang = (float)Math.Atan2(rgt, fwd);
                DrawItem di = new DrawItem();
                di.E = en; di.Dist = d; di.Ang = ang; di.Fwd = fwd;
                di.OnScreen = (fwd > 5f && Math.Abs(ang) <= halfFov * 0.92f);
                if (di.OnScreen)
                {
                    di.Sx = cx + focal * (rgt / fwd);
                    di.Sy = cy - focal * (upv / fwd);
                }
                if (en.Kind == KIND_ENEMY && d < nearestEnemyDist) nearestEnemyDist = d;
                if (nearestOnly && en.Kind != KIND_ENEMY) continue;
                if (di.OnScreen) on.Add(di); else off.Add(di);
            }
            on.Sort(delegate(DrawItem a, DrawItem b) { return a.Dist.CompareTo(b.Dist); });
            off.Sort(delegate(DrawItem a, DrawItem b) { return Math.Abs(a.Ang).CompareTo(Math.Abs(b.Ang)); });

            int limit = nearestOnly ? 1 : cfgMaxMarkers;
            int count = 0;

            using (Font fL = new Font("Microsoft YaHei", 9.5f, FontStyle.Bold))
            using (StringFormat sf = new StringFormat())
            {
                sf.Alignment = StringAlignment.Near;

                // ---------- 屏内：目标头顶菱形 + 标签 ----------
                foreach (DrawItem d in on)
                {
                    if (count >= limit) break;
                    if (nearestOnly && d.E.Kind == KIND_ENEMY && d.Dist > nearestEnemyDist + 0.01f) continue;
                    count++;
                    Color c = ColOf(d.E.Kind);
                    string label = d.E.Name;
                    if (nearestOnly) label = "最近敌人";
                    if (cfgShowDistance) label += string.Format(CultureInfo.InvariantCulture, " {0:0.0}m", d.Dist / cfgUnitsPerMeter);

                    float sx = d.Sx, sy = d.Sy;
                    if (sy < 100) sy = 100;
                    if (sy > H - 46) sy = H - 46;
                    if (sx < 60) sx = 60;
                    if (sx > W - 60) sx = W - 60;
                    DrawTag(g, sx, sy, label, c, fL);
                }

                // ---------- 屏外：左右边缘箭头 ----------
                if (!nearestOnly)
                {
                    int slotsL = 0, slotsR = 0, maxOff = 8;
                    foreach (DrawItem d in off)
                    {
                        if (count >= limit || (slotsL + slotsR) >= maxOff) break;
                        count++;
                        bool rightSide = d.Ang > 0;
                        int slot = rightSide ? slotsR++ : slotsL++;
                        float ax = rightSide ? (W - 44) : 44;
                        float ay = 130 + slot * 30;
                        Color c = ColOf(d.E.Kind);
                        DrawArrow(g, ax, ay, rightSide, c);
                        string label = d.E.Name;
                        if (cfgShowDistance) label += string.Format(CultureInfo.InvariantCulture, " {0:0.0}m", d.Dist / cfgUnitsPerMeter);
                        SizeF sz = g.MeasureString(label, fL);
                        float tx = rightSide ? ax - 24 - sz.Width : ax + 24;
                        using (SolidBrush bg = new SolidBrush(Color.FromArgb(60, 0, 0, 0)))
                            g.FillRectangle(bg, tx - 3, ay - sz.Height * 0.5f - 1, sz.Width + 6, sz.Height + 2);
                        using (SolidBrush tb = new SolidBrush(c)) g.DrawString(label, fL, tb, tx, ay - sz.Height * 0.5f);
                    }
                }
            }
        }

        static Color ColOf(int kind)
        {
            if (kind == KIND_ENEMY) return ColEnemy;
            if (kind == KIND_HOSTAGE) return ColHostage;
            return ColOfficer;
        }

        void DrawTag(Graphics g, float sx, float sy, string label, Color c, Font f)
        {
            SizeF sz = g.MeasureString(label, f);
            float tx = sx + 12, ty = sy - sz.Height * 0.5f;
            using (SolidBrush bg = new SolidBrush(Color.FromArgb(70, 0, 0, 0)))
                g.FillRectangle(bg, tx - 3, ty - 1, sz.Width + 6, sz.Height + 2);
            using (SolidBrush tb = new SolidBrush(c)) g.DrawString(label, f, tb, tx, ty);

            PointF[] diamond = new PointF[]
            {
                new PointF(sx, sy - 7), new PointF(sx + 7, sy), new PointF(sx, sy + 7), new PointF(sx - 7, sy)
            };
            using (SolidBrush db = new SolidBrush(c)) g.FillPolygon(db, diamond);
            using (Pen p = new Pen(Color.Black, 1.5f)) g.DrawPolygon(p, diamond);
        }

        void DrawArrow(Graphics g, float x, float y, bool rightSide, Color c)
        {
            PointF[] tri;
            if (rightSide)
                tri = new PointF[] { new PointF(x + 18, y), new PointF(x - 6, y - 16), new PointF(x - 6, y + 16) };
            else
                tri = new PointF[] { new PointF(x - 18, y), new PointF(x + 6, y - 16), new PointF(x + 6, y + 16) };
            using (SolidBrush b = new SolidBrush(c)) g.FillPolygon(b, tri);
            using (Pen p = new Pen(Color.Black, 1.5f)) g.DrawPolygon(p, tri);
        }

        // 调试日志：每 400ms 记录玩家状态 + 每个实体的世界坐标 / 距离 / 屏幕坐标
        void LogState(int W, int H)
        {
            if (string.IsNullOrEmpty(cfgLog)) return;
            float halfFov = fovDeg * 0.5f * (float)Math.PI / 180f;
            float focal = (W * 0.5f) / (float)Math.Tan(halfFov);
            float cp = (float)Math.Cos(pitchRad), sp = (float)Math.Sin(pitchRad);
            float cw = (float)Math.Cos(yawRad), sw = (float)Math.Sin(yawRad);
            float fx = cp * cw, fy = cp * sw, fz = sp;
            float rx = -sw, ry = cw;
            float ux = -sp * cw, uy = -sp * sw, uz = cp;
            float camz = pz + eyeH;
            StringBuilder sb = new StringBuilder();
            sb.AppendFormat(CultureInfo.InvariantCulture, "PLR pos=({0:0.0},{1:0.0},{2:0.0}) yaw={3:0.0} pitch={4:0.0} eye={5:0.0} fov={6:0.0} hp={7} |", px, py, pz, yawRad * 180 / Math.PI, pitchRad * 180 / Math.PI, eyeH, fovDeg, hp);
            foreach (Ent en in roster)
            {
                if (en.Hp <= 0) continue;
                float dx = en.X - px, dy = en.Y - py, dz = (en.Z + HEAD_OFFSET) - camz;
                float fwd = dx * fx + dy * fy + dz * fz;
                float rgt = dx * rx + dy * ry;
                float upv = dx * ux + dy * uy + dz * uz;
                float sx = float.NaN, sy = float.NaN;
                if (fwd > 5f) { sx = W * 0.5f + focal * (rgt / fwd); sy = H * 0.5f - focal * (upv / fwd); }
                sb.AppendFormat(CultureInfo.InvariantCulture, " {0}@({1:0.0},{2:0.0},{3:0.0}) hp={4} d={5:0.0}m sx={6:0.0} sy={7:0.0} fwd={8:0.0};", en.Name, en.X, en.Y, en.Z, en.Hp, Dist(en) / cfgUnitsPerMeter, sx, sy, fwd);
            }
            Log(sb.ToString());
        }
    }

    internal static class Program
    {
        [STAThread]
        static void Main()
        {
            try { Native.SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new RadarForm());
        }
    }
}