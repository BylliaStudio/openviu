﻿// Copyright (c) 2026 BylliaStudio. Openviu.
// Condiciones de uso en LICENSE. Créditos en NOTICE.
//
// Instalador de Openviu para Windows: instala el lanzador en una tele Android TV / Google TV
// por la red (ADB) y, si se quiere, lo deja como pantalla de inicio en lugar del de Google.
// Se compila con tools/instalador/build.ps1 (usa el csc.exe que trae Windows; C# 5).
//
// Interfaz: asistente por pasos (Preparar → Elegir la tele → Instalar → Listo) con ventana
// propia sin marco, todo dibujado a mano (GDI+) para que se vea igual en cualquier Windows.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

// Datos de versión completos (Propiedades → Detalles en Windows): ayudan a que los
// antivirus y SmartScreen identifiquen el programa en vez de tratarlo como anónimo.
[assembly: AssemblyTitle("Instalador de Openviu")]
[assembly: AssemblyDescription("Instala Openviu en una tele Android TV o Google TV por la red de casa")]
[assembly: AssemblyCompany("BylliaStudio")]
[assembly: AssemblyProduct("Openviu")]
[assembly: AssemblyCopyright("Copyright (c) 2026 BylliaStudio")]
[assembly: AssemblyTrademark("Openviu")]
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: AssemblyFileVersion("1.1.0.0")]
[assembly: AssemblyInformationalVersion("1.1.0")]

namespace Openviu.Instalador
{
    static class Program
    {
        [DllImport("user32.dll")]
        static extern bool SetProcessDPIAware();

        [STAThread]
        static void Main()
        {
            try { SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            string[] args = Environment.GetCommandLineArgs();
            if (args.Length >= 3 && args[1] == "--captura")
            {
                // Para revisar el diseño sin abrir la ventana: guarda una imagen y sale.
                // --captura archivo.png [pantalla 0..5]
                int demo = args.Length >= 4 ? int.Parse(args[3]) : 0;
                using (var f = new MainForm())
                {
                    f.CreateControl();
                    f.Show();
                    f.ShowDemo(demo);
                    Application.DoEvents();
                    using (var bmp = new Bitmap(f.ClientSize.Width, f.ClientSize.Height))
                    {
                        f.DrawToBitmap(bmp, new Rectangle(Point.Empty, f.ClientSize));
                        bmp.Save(args[2]);
                    }
                }
                return;
            }
            Application.Run(new MainForm());
        }
    }

    // ═══════════════════════════════ Lógica (adb) ═══════════════════════════════

    enum StepState { Pending, Running, Waiting, Done, Failed }

    /// <summary>Resultado de una orden de adb.</summary>
    class AdbResult
    {
        public int Code;
        public string Output;
    }

    /// <summary>Todo lo que se hace en la tele. No toca la ventana: informa por Log y Step.</summary>
    class TvInstaller
    {
        public const string Pkg = "com.openviu.tv";

        // Lanzadores de fábrica conocidos. En Google TV hay que quitar también el asistente
        // (setupwraith): si no, su RecoveryActivity se abre en bucle como "inicio".
        static readonly string[] Launchers =
        {
            "com.google.android.apps.tv.launcherx",    // Google TV
            "com.google.android.tungsten.setupwraith", // asistente de Google TV
            "com.google.android.tvlauncher",           // Android TV clásico
            "com.google.android.leanbacklauncher",     // Android TV antiguo
        };

        readonly string adb;
        readonly string apk;
        public Action<string> Log = delegate { };

        /// <summary>Avance de un paso: clave ("connect", "install", "perms", "home", "revert"), estado y texto.</summary>
        public Action<string, StepState, string> Step = delegate { };

        /// <summary>Pregunta Sí/No al usuario (la ventana la muestra en su hilo).</summary>
        public Func<string, bool> Confirm = delegate { return false; };

        /// <summary>Explicación del último fallo, para la pantalla final.</summary>
        public string LastError;

        /// <summary>true si al poner el inicio la tele tenía un lanzador desconocido.</summary>
        public bool UnknownLauncher;

        string target;

        public TvInstaller(string adbPath, string apkPath)
        {
            adb = adbPath;
            apk = apkPath;
        }

        public static string FindNextToExe(params string[] names)
        {
            string dir = AppDomain.CurrentDomain.BaseDirectory;
            foreach (string n in names)
            {
                string p = Path.Combine(dir, n);
                if (File.Exists(p)) return p;
            }
            return null;
        }

        AdbResult Run(string args, int timeoutMs)
        {
            var psi = new ProcessStartInfo(adb, args)
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8,
            };
            using (var p = Process.Start(psi))
            {
                Task<string> o = p.StandardOutput.ReadToEndAsync();
                Task<string> e = p.StandardError.ReadToEndAsync();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    return new AdbResult { Code = -1, Output = "(sin respuesta)" };
                }
                Task.WaitAll(new Task[] { o, e }, 3000);
                string text = ((o.IsCompleted ? o.Result : "") + (e.IsCompleted ? e.Result : "")).Trim();
                return new AdbResult { Code = p.ExitCode, Output = text };
            }
        }

        AdbResult Shell(string cmd)
        {
            return Run("-s " + target + " shell " + cmd, 30000);
        }

        void Fail(string step, string message)
        {
            LastError = message;
            Step(step, StepState.Failed, message);
            Log("✖ " + message);
        }

        /// <summary>Arranca el servicio de adb sin capturar su salida (si no, se queda colgado).</summary>
        public void StartServer()
        {
            var psi = new ProcessStartInfo(adb, "start-server") { UseShellExecute = false, CreateNoWindow = true };
            using (var p = Process.Start(psi)) p.WaitForExit(20000);
        }

        public void StopServer()
        {
            try
            {
                var psi = new ProcessStartInfo(adb, "kill-server") { UseShellExecute = false, CreateNoWindow = true };
                using (var p = Process.Start(psi)) p.WaitForExit(5000);
            }
            catch { }
        }

        /// <summary>Conecta y espera a que la tele acepte la depuración. Devuelve false si no hay forma.</summary>
        public bool Connect(string ip)
        {
            LastError = null;
            UnknownLauncher = false;
            target = ip.Contains(":") ? ip : ip + ":5555";
            Step("connect", StepState.Running, "Buscando la tele en " + target);
            Log("Conectando con " + target + "…");
            StartServer();
            bool askedToAccept = false;
            int refused = 0;
            for (int i = 0; i < 45; i++)
            {
                AdbResult c = Run("connect " + target, 15000);
                string state = Run("-s " + target + " get-state", 8000).Output;
                if (state.Trim() == "device")
                {
                    Step("connect", StepState.Done, "Conectado a " + target);
                    Log("Conectado.");
                    return true;
                }
                string low = (c.Output + " " + state).ToLowerInvariant();
                if (low.Contains("unauthorized") || low.Contains("authenticate"))
                {
                    if (!askedToAccept)
                    {
                        Step("connect", StepState.Waiting, "Esperando a que aceptes el aviso en la tele");
                        Log("➜ MIRA LA TELE: sale «¿Permitir depuración?». Marca «Permitir siempre» y pulsa Aceptar.");
                        askedToAccept = true;
                    }
                }
                else if (low.Contains("refused") || low.Contains("cannot connect") || low.Contains("failed") ||
                         low.Contains("timed out") || low.Contains("no route"))
                {
                    if (++refused >= 3)
                    {
                        Log("   · ¿Es la IP correcta? (Ajustes → Red e Internet → tu red)");
                        Log("   · ¿Está activada la Depuración USB en Opciones de desarrollador?");
                        Log("   · ¿PC y tele están en la misma red?");
                        Fail("connect", "La tele no responde en " + target + ". Revisa la IP, que la " +
                             "Depuración USB siga activada y que la tele y el PC estén en la misma red.");
                        return false;
                    }
                }
                Thread.Sleep(2000);
            }
            Fail("connect", "No se aceptó la conexión a tiempo. Vuelve a intentarlo y acepta el aviso en la tele.");
            return false;
        }

        public bool Install(bool asHome)
        {
            Step("install", StepState.Running, "Copiando Openviu a la tele (puede tardar un minuto)");
            Log("Instalando " + apk + "…");
            AdbResult r = Run("-s " + target + " install -r \"" + apk + "\"", 300000);
            if (!r.Output.Contains("Success"))
            {
                if (r.Output.Contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") &&
                    Confirm("La tele tiene otra versión de Openviu instalada desde otro PC.\n\n" +
                            "Para seguir hay que desinstalarla (se pierden sus ajustes). ¿Desinstalar y continuar?"))
                {
                    Step("install", StepState.Running, "Quitando la versión anterior");
                    Log("Desinstalando la versión anterior…");
                    Run("-s " + target + " uninstall " + Pkg, 60000);
                    Step("install", StepState.Running, "Copiando Openviu a la tele");
                    r = Run("-s " + target + " install \"" + apk + "\"", 300000);
                }
                if (!r.Output.Contains("Success"))
                {
                    Log(r.Output);
                    string first = r.Output.Split('\n').LastOrDefault(l => l.Trim().Length > 0) ?? r.Output;
                    Fail("install", "No se pudo instalar Openviu: " + first.Trim());
                    return false;
                }
            }
            Step("install", StepState.Done, "Openviu instalado");
            Log("✔ Instalado.");

            Step("perms", StepState.Running, "Recientes y Reproduciendo ahora");
            Shell("appops set " + Pkg + " GET_USAGE_STATS allow");
            Shell("cmd notification allow_listener " + Pkg + "/" + Pkg + ".MediaListener");
            Step("perms", StepState.Done, "Recientes y Reproduciendo ahora activados");
            Log("✔ Permisos listos.");

            if (!asHome)
            {
                Shell("am start -n " + Pkg + "/.MainActivity");
                Log("✔ Listo: Openviu está instalado como app.");
                return true;
            }
            return SetAsHome();
        }

        bool SetAsHome()
        {
            Step("home", StepState.Running, "Sustituyendo el launcher de fábrica");
            Log("Poniendo Openviu como pantalla de inicio…");
            foreach (string p in Launchers)
            {
                if (IsListed("-e", p))
                {
                    Log("   Desactivando " + p);
                    Shell("pm disable-user --user 0 " + p);
                }
            }
            Shell("cmd package set-home-activity " + Pkg + "/.MainActivity");
            Shell("input keyevent KEYCODE_HOME");
            string home = Shell("cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME").Output;
            if (home.Contains(Pkg))
            {
                Step("home", StepState.Done, "Openviu es la pantalla de inicio");
                Log("✔ Openviu es ahora la pantalla de inicio.");
                return true;
            }
            Log("La tele sigue usando otro inicio:\r\n" + home);
            UnknownLauncher = true;
            Fail("home", "Esta tele usa un launcher propio que el instalador aún no conoce. " +
                 "Openviu queda instalado como app: búscalo en Apps.");
            return false;
        }

        public bool Revert()
        {
            Step("revert", StepState.Running, "Reactivando el launcher de fábrica");
            Log("Volviendo al lanzador original…");
            int n = 0;
            foreach (string p in Launchers)
            {
                if (IsListed("-d", p))
                {
                    Log("   Reactivando " + p);
                    Shell("pm enable " + p);
                    n++;
                }
            }
            Shell("input keyevent KEYCODE_HOME");
            Step("revert", StepState.Done, n > 0 ? "Launcher original reactivado" : "La tele ya usaba su launcher original");
            Log(n > 0 ? "✔ Vuelve el lanzador original." : "No había nada desactivado.");
            return true;
        }

        bool IsListed(string flag, string pkg)
        {
            string o = Shell("pm list packages " + flag + " " + pkg).Output;
            foreach (string line in o.Split('\n'))
                if (line.Trim() == "package:" + pkg) return true;
            return false;
        }

        /// <summary>Busca en la red local aparatos con el puerto de depuración (5555) abierto.</summary>
        public static List<string> Scan()
        {
            var prefixes = new HashSet<string>();
            foreach (NetworkInterface ni in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (ni.OperationalStatus != OperationalStatus.Up) continue;
                if (ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                foreach (UnicastIPAddressInformation a in ni.GetIPProperties().UnicastAddresses)
                {
                    if (a.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                    byte[] b = a.Address.GetAddressBytes();
                    if (b[0] == 169 && b[1] == 254) continue; // sin red
                    prefixes.Add(b[0] + "." + b[1] + "." + b[2] + ".");
                }
            }
            // Todas las conexiones a la vez (asíncronas): tarda menos de dos segundos.
            var found = new List<string>();
            var clients = new List<TcpClient>();
            var tasks = new List<Task>();
            foreach (string pre in prefixes)
            {
                for (int i = 1; i < 255; i++)
                {
                    string ip = pre + i;
                    var c = new TcpClient();
                    clients.Add(c);
                    Task t;
                    try { t = c.ConnectAsync(ip, 5555); } catch { continue; }
                    tasks.Add(t.ContinueWith(x =>
                    {
                        if (x.Status == TaskStatus.RanToCompletion) lock (found) found.Add(ip);
                    }));
                }
            }
            try { Task.WhenAll(tasks).Wait(1500); } catch { }
            foreach (TcpClient c in clients) { try { c.Close(); } catch { } }
            List<string> snap;
            lock (found) snap = found.ToList();
            return snap.OrderBy(ip => Version.Parse(ip)).ToList();
        }
    }

    // ═══════════════════════════════ Estilo ═══════════════════════════════

    /// <summary>Colores, tipografías y escala (pantallas con zoom 125 %, 150 %…).</summary>
    static class Th
    {
        public static float Scale = 1f;
        public static int S(float v) { return (int)Math.Round(v * Scale); }

        static Color C(int rgb) { return Color.FromArgb(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255); }

        public static readonly Color Bg = C(0x0E1014);
        public static readonly Color Side = C(0x14171D);
        public static readonly Color Card = C(0x1A1E26);
        public static readonly Color CardHi = C(0x232835);
        public static readonly Color Field = C(0x111419);
        public static readonly Color Line = C(0x2B303B);
        public static readonly Color Text = C(0xF2F3F5);
        public static readonly Color Muted = C(0x9AA1AD);
        public static readonly Color Faint = C(0x666D7A);
        public static readonly Color Accent = C(0x5B7CFF);
        public static readonly Color Accent2 = C(0x9B5CFF);
        public static readonly Color Green = C(0x34D17A);
        public static readonly Color Red = C(0xFF5C5C);
        public static readonly Color Amber = C(0xFFC447);
        public static readonly Color AmberBg = C(0x2A2414);

        public static readonly string IconFont =
            FontFamily.Families.Any(f => f.Name == "Segoe Fluent Icons") ? "Segoe Fluent Icons" : "Segoe MDL2 Assets";

        static readonly Dictionary<string, Font> fonts = new Dictionary<string, Font>();

        public static Font F(float pt, bool bold)
        {
            string key = pt + (bold ? "b" : "r");
            Font f;
            if (!fonts.TryGetValue(key, out f))
            {
                f = new Font(bold ? "Segoe UI Semibold" : "Segoe UI", pt);
                fonts[key] = f;
            }
            return f;
        }

        public static Font Icon(float pt)
        {
            string key = pt + "i";
            Font f;
            if (!fonts.TryGetValue(key, out f))
            {
                f = new Font(IconFont, pt);
                fonts[key] = f;
            }
            return f;
        }

        // Iconos (Segoe Fluent Icons / MDL2 Assets).
        public const string ISettings = "", ICode = "", IWifi = "", ITv = "",
            ISearch = "", ICheck = "", IClose = "", IDownload = "", IBack = "",
            INext = "", IHome = "", IUndo = "", IRefresh = "", IList = "",
            IMin = "", IWinClose = "", IWarn = "", IRemote = "", IApps = "";
    }

    static class Gfx
    {
        public static GraphicsPath Round(RectangleF r, float rad)
        {
            var p = new GraphicsPath();
            float d = Math.Min(rad * 2, Math.Min(r.Width, r.Height));
            if (d < 1)
            {
                p.AddRectangle(r);
                return p;
            }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public static void Fill(Graphics g, RectangleF r, float rad, Color c)
        {
            using (var p = Round(r, rad))
            using (var b = new SolidBrush(c)) g.FillPath(b, p);
        }

        public static void Fill(Graphics g, RectangleF r, float rad, Brush b)
        {
            using (var p = Round(r, rad)) g.FillPath(b, p);
        }

        public static void Stroke(Graphics g, RectangleF r, float rad, Color c, float w)
        {
            using (var p = Round(r, rad))
            using (var pen = new Pen(c, w)) g.DrawPath(pen, p);
        }

        public static void Hq(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        }

        public static LinearGradientBrush AccentBrush(RectangleF r)
        {
            return new LinearGradientBrush(new RectangleF(r.X - 1, r.Y, r.Width + 2, Math.Max(1, r.Height)),
                Th.Accent, Th.Accent2, LinearGradientMode.Horizontal);
        }

        public static void Glyph(Graphics g, string glyph, float pt, Color c, Rectangle r)
        {
            TextRenderer.DrawText(g, glyph, Th.Icon(pt), r, c,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
        }

        public static bool Same(Color a, Color b) { return a.ToArgb() == b.ToArgb(); }
    }

    /// <summary>Tiempo para las animaciones (giro de los pasos en curso, brillo de la barra).</summary>
    static class Anim
    {
        public static float T;
    }

    // ═══════════════════════════════ Controles dibujados ═══════════════════════════════

    class Flat : Control
    {
        public Color Surface = Th.Bg;

        public Flat()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        }
    }

    /// <summary>Tarjeta: rectángulo redondeado con borde fino. Sus hijos usan su color de fondo.</summary>
    class Card : Panel
    {
        public Color Fill = Th.Card;
        public Color Border = Th.Line;
        public Color Outer = Th.Bg;
        public float Radius = 16;

        public Card()
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            BackColor = Fill;
        }

        public void SetColors(Color fill, Color border)
        {
            Fill = fill;
            Border = border;
            BackColor = fill;
            foreach (Control c in Controls)
            {
                if (c is Label) c.BackColor = fill;
                var f = c as Flat;
                if (f != null) f.Surface = fill;
            }
            Invalidate(true);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Outer);
            Gfx.Hq(g);
            var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            Gfx.Fill(g, r, Th.S(Radius), Fill);
            if (Border.A > 0) Gfx.Stroke(g, r, Th.S(Radius), Border, 1);
        }
    }

    enum BtnKind { Primary, Secondary, Ghost, Chip, ChipOn, Chrome, ChromeClose }

    class Btn : Flat
    {
        public BtnKind Kind;
        public string Glyph;
        bool hover, down;

        public Btn(string text, string glyph, BtnKind kind)
        {
            Text = text;
            Glyph = glyph;
            Kind = kind;
            Cursor = Cursors.Hand;
            TabStop = kind != BtnKind.Chrome && kind != BtnKind.ChromeClose;
            SetStyle(ControlStyles.Selectable, true);
            Font = Th.F(kind == BtnKind.Primary ? 10.5f : 10f, true);
        }

        /// <summary>Ancho justo para el texto y el icono, con [pad] a cada lado.</summary>
        public Btn Fit(int pad)
        {
            using (var g = CreateGraphics())
            {
                int w = TextRenderer.MeasureText(g, Text, Font, Size.Empty, TextFormatFlags.NoPadding).Width;
                if (Glyph != null) w += TextRenderer.MeasureText(g, Glyph, Th.Icon(Font.SizeInPoints), Size.Empty, TextFormatFlags.NoPadding).Width + (Text.Length > 0 ? Th.S(9) : 0);
                Width = w + pad * 2;
            }
            return this;
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; down = false; Invalidate(); base.OnMouseLeave(e); }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            if (e.Button == MouseButtons.Left)
            {
                down = true;
                if (TabStop) Focus();
                Invalidate();
            }
            base.OnMouseDown(e);
        }

        protected override void OnMouseUp(MouseEventArgs e) { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { down = false; Invalidate(); base.OnLostFocus(e); }
        protected override void OnEnabledChanged(EventArgs e) { Invalidate(); base.OnEnabledChanged(e); }
        protected override void OnTextChanged(EventArgs e) { Invalidate(); base.OnTextChanged(e); }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter)
            {
                down = true;
                Invalidate();
                e.Handled = true;
            }
            base.OnKeyDown(e);
        }

        protected override void OnKeyUp(KeyEventArgs e)
        {
            if ((e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) && down)
            {
                down = false;
                Invalidate();
                OnClick(EventArgs.Empty);
            }
            base.OnKeyUp(e);
        }

        protected override bool IsInputKey(Keys k) { return k == Keys.Enter || base.IsInputKey(k); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Surface);
            Gfx.Hq(g);
            Color bg = Surface, fg = Th.Text, border = Color.Empty;
            bool chrome = Kind == BtnKind.Chrome || Kind == BtnKind.ChromeClose;
            switch (Kind)
            {
                case BtnKind.Primary:
                    bg = !Enabled ? Color.FromArgb(58, 62, 72) : down ? Color.FromArgb(214, 218, 226) : hover ? Color.White : Color.FromArgb(240, 241, 244);
                    fg = Enabled ? Th.Bg : Th.Muted;
                    break;
                case BtnKind.Secondary:
                case BtnKind.Chip:
                    bg = down ? Color.FromArgb(46, 52, 66) : hover ? Color.FromArgb(40, 45, 58) : Th.CardHi;
                    border = Th.Line;
                    fg = Enabled ? Th.Text : Th.Faint;
                    break;
                case BtnKind.ChipOn:
                    bg = Color.FromArgb(36, 44, 78);
                    border = Th.Accent;
                    fg = Th.Text;
                    break;
                case BtnKind.Ghost:
                    bg = down ? Color.FromArgb(38, 43, 54) : hover ? Color.FromArgb(30, 34, 43) : Surface;
                    fg = !Enabled ? Th.Faint : hover ? Th.Text : Th.Muted;
                    break;
                case BtnKind.Chrome:
                    bg = hover ? Color.FromArgb(38, 43, 54) : Surface;
                    fg = hover ? Th.Text : Th.Muted;
                    break;
                case BtnKind.ChromeClose:
                    bg = hover ? Color.FromArgb(232, 17, 35) : Surface;
                    fg = hover ? Color.White : Th.Muted;
                    break;
            }
            float rad = chrome ? Th.S(8) : Th.S(Kind == BtnKind.Chip || Kind == BtnKind.ChipOn ? 10 : 12);
            var r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            if (!Gfx.Same(bg, Surface)) Gfx.Fill(g, r, rad, bg);
            if (!border.IsEmpty) Gfx.Stroke(g, r, rad, border, Kind == BtnKind.ChipOn ? 1.5f : 1f);
            if (Focused && ShowFocusCues && !chrome)
                Gfx.Stroke(g, new RectangleF(1.5f, 1.5f, Width - 3.5f, Height - 3.5f), rad, Th.Accent, 2);

            var tf = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine;
            Font gf = Th.Icon(chrome ? 8f : Font.SizeInPoints);
            Size ts = Text.Length == 0 ? Size.Empty : TextRenderer.MeasureText(g, Text, Font, Size.Empty, tf);
            Size gs = Glyph == null ? Size.Empty : TextRenderer.MeasureText(g, Glyph, gf, Size.Empty, tf);
            int gap = Glyph != null && Text.Length > 0 ? Th.S(9) : 0;
            int x = (Width - ts.Width - gs.Width - gap) / 2;
            if (Glyph != null)
            {
                TextRenderer.DrawText(g, Glyph, gf, new Rectangle(x, 0, gs.Width + 1, Height), fg, tf | TextFormatFlags.VerticalCenter);
                x += gs.Width + gap;
            }
            if (Text.Length > 0)
                TextRenderer.DrawText(g, Text, Font, new Rectangle(x, 0, ts.Width + 2, Height), fg, tf | TextFormatFlags.VerticalCenter);
        }
    }

    /// <summary>Interruptor encendido/apagado.</summary>
    class Toggle : Flat
    {
        bool on = true;
        public event EventHandler Changed;

        public Toggle()
        {
            TabStop = true;
            SetStyle(ControlStyles.Selectable, true);
            Cursor = Cursors.Hand;
            Size = new Size(Th.S(50), Th.S(28));
        }

        public bool Checked
        {
            get { return on; }
            set
            {
                if (on == value) return;
                on = value;
                Invalidate();
                if (Changed != null) Changed(this, EventArgs.Empty);
            }
        }

        protected override void OnClick(EventArgs e) { Focus(); Checked = !Checked; base.OnClick(e); }

        protected override void OnKeyUp(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space) Checked = !Checked;
            base.OnKeyUp(e);
        }

        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Surface);
            Gfx.Hq(g);
            var r = new RectangleF(1, 1, Width - 2.5f, Height - 2.5f);
            float rad = r.Height / 2;
            if (on)
                using (var b = Gfx.AccentBrush(r)) Gfx.Fill(g, r, rad, b);
            else
                Gfx.Fill(g, r, rad, Color.FromArgb(58, 63, 76));
            if (Focused && ShowFocusCues) Gfx.Stroke(g, RectangleF.Inflate(r, 1, 1), rad + 1, Color.White, 1.5f);
            float d = r.Height - Th.S(6);
            float x = on ? r.Right - d - Th.S(3) : r.X + Th.S(3);
            using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, x, r.Y + Th.S(3), d, d);
        }
    }

    /// <summary>Campo de texto con bordes redondeados (el TextBox va dentro, sin borde).</summary>
    class Field : Panel
    {
        public readonly TextBox Box = new TextBox();
        bool error;

        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, string l);

        public Field(string cue)
        {
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint |
                     ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            Box.BorderStyle = BorderStyle.None;
            Box.BackColor = Th.Field;
            Box.ForeColor = Th.Text;
            Box.Font = Th.F(15f, false);
            Controls.Add(Box);
            Box.GotFocus += delegate { Invalidate(); };
            Box.LostFocus += delegate { Invalidate(); };
            Box.TextChanged += delegate { Error = false; };
            Box.HandleCreated += delegate { SendMessage(Box.Handle, 0x1501, (IntPtr)1, cue); };
            Cursor = Cursors.IBeam;
            Click += delegate { Box.Focus(); };
        }

        public bool Error
        {
            get { return error; }
            set
            {
                if (error == value) return;
                error = value;
                Invalidate();
            }
        }

        protected override void OnLayout(LayoutEventArgs e)
        {
            base.OnLayout(e);
            Box.SetBounds(Th.S(18), (Height - Box.Height) / 2, Width - Th.S(36), Box.Height);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(BackColor);
            Gfx.Hq(g);
            var r = new RectangleF(0.75f, 0.75f, Width - 2f, Height - 2f);
            Gfx.Fill(g, r, Th.S(12), Th.Field);
            Color c = error ? Th.Red : Box.Focused ? Th.Accent : Th.Line;
            Gfx.Stroke(g, r, Th.S(12), c, Box.Focused || error ? 1.6f : 1f);
        }
    }

    /// <summary>Una fila de la lista de pasos de la instalación.</summary>
    class StepRow : Flat
    {
        public string Key, Title, Detail;
        public StepState State;
        public bool Last;

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Surface);
            Gfx.Hq(g);
            int d = Th.S(28);
            var c = new Rectangle(Th.S(20), (Height - d) / 2, d, d);
            switch (State)
            {
                case StepState.Pending:
                    using (var p = new Pen(Th.Line, Th.S(2))) g.DrawEllipse(p, RectangleF.Inflate(c, -1, -1));
                    break;
                case StepState.Running:
                    using (var p = new Pen(Th.Line, Th.S(2.5f))) g.DrawEllipse(p, RectangleF.Inflate(c, -1.5f, -1.5f));
                    using (var p = new Pen(Th.Accent, Th.S(2.5f)))
                    {
                        p.StartCap = p.EndCap = LineCap.Round;
                        g.DrawArc(p, RectangleF.Inflate(c, -1.5f, -1.5f), Anim.T * 360f, 100);
                    }
                    break;
                case StepState.Waiting:
                    using (var b = new SolidBrush(Th.Amber)) g.FillEllipse(b, c);
                    Gfx.Glyph(g, Th.IRemote, 9.5f, Th.Bg, c);
                    break;
                case StepState.Done:
                    using (var b = new SolidBrush(Th.Green)) g.FillEllipse(b, c);
                    Gfx.Glyph(g, Th.ICheck, 9.5f, Th.Bg, c);
                    break;
                case StepState.Failed:
                    using (var b = new SolidBrush(Th.Red)) g.FillEllipse(b, c);
                    Gfx.Glyph(g, Th.IClose, 8.5f, Th.Bg, c);
                    break;
            }
            int x = Th.S(64);
            Color tc = State == StepState.Pending ? Th.Muted : Th.Text;
            Color dc = State == StepState.Failed ? Th.Red : State == StepState.Waiting ? Th.Amber : Th.Muted;
            var tf = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.EndEllipsis;
            if (string.IsNullOrEmpty(Detail))
            {
                TextRenderer.DrawText(g, Title, Th.F(11f, true), new Rectangle(x, 0, Width - x - Th.S(16), Height), tc, tf | TextFormatFlags.VerticalCenter);
            }
            else
            {
                int h1 = TextRenderer.MeasureText(g, "Ag", Th.F(11f, true), Size.Empty, tf).Height;
                int h2 = TextRenderer.MeasureText(g, "Ag", Th.F(9.5f, false), Size.Empty, tf).Height;
                int y = (Height - h1 - h2 - Th.S(2)) / 2;
                TextRenderer.DrawText(g, Title, Th.F(11f, true), new Rectangle(x, y, Width - x - Th.S(16), h1), tc, tf);
                TextRenderer.DrawText(g, Detail, Th.F(9.5f, false), new Rectangle(x, y + h1 + Th.S(2), Width - x - Th.S(16), h2), dc, tf);
            }
            if (!Last)
                using (var p = new Pen(Th.Line)) g.DrawLine(p, x, Height - 1, Width - Th.S(20), Height - 1);
        }
    }

    /// <summary>Barra de progreso con degradado y un brillo que recorre la parte llena.</summary>
    class Progress : Flat
    {
        public float Value;
        public bool Busy;

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Surface);
            Gfx.Hq(g);
            var r = new RectangleF(0, 0, Width - 1, Height - 1);
            Gfx.Fill(g, r, r.Height / 2, Th.Line);
            float w = Math.Max(r.Height, r.Width * Math.Max(0.04f, Math.Min(1f, Value)));
            var fr = new RectangleF(0, 0, w, r.Height);
            using (var b = new LinearGradientBrush(new RectangleF(0, 0, r.Width, r.Height), Th.Accent, Th.Accent2, LinearGradientMode.Horizontal))
                Gfx.Fill(g, fr, r.Height / 2, b);
            if (Busy)
            {
                float sw = Th.S(120);
                float sx = ((Anim.T * 0.6f) % 1f) * (w + sw) - sw;
                var shine = new RectangleF(sx, 0, sw, r.Height);
                using (var b = new LinearGradientBrush(shine, Color.FromArgb(0, 255, 255, 255), Color.FromArgb(0, 255, 255, 255), LinearGradientMode.Horizontal))
                {
                    var blend = new ColorBlend
                    {
                        Colors = new[] { Color.FromArgb(0, 255, 255, 255), Color.FromArgb(150, 255, 255, 255), Color.FromArgb(0, 255, 255, 255) },
                        Positions = new[] { 0f, 0.5f, 1f },
                    };
                    b.InterpolationColors = blend;
                    var old = g.Clip;
                    using (var clip = Gfx.Round(fr, r.Height / 2)) g.SetClip(clip);
                    g.FillRectangle(b, shine);
                    g.Clip = old;
                }
            }
        }
    }

    /// <summary>Círculo grande de la pantalla final (verde con ✓ o rojo con ✕).</summary>
    class Badge : Flat
    {
        public bool Ok = true;

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Surface);
            Gfx.Hq(g);
            Color c = Ok ? Th.Green : Th.Red;
            var r = new RectangleF(0, 0, Width - 1, Height - 1);
            using (var b = new SolidBrush(Color.FromArgb(28, c))) g.FillEllipse(b, r);
            var mid = RectangleF.Inflate(r, -Width * 0.11f, -Height * 0.11f);
            using (var b = new SolidBrush(Color.FromArgb(48, c))) g.FillEllipse(b, mid);
            var inner = RectangleF.Inflate(r, -Width * 0.22f, -Height * 0.22f);
            using (var b = new SolidBrush(c)) g.FillEllipse(b, inner);
            Gfx.Glyph(g, Ok ? Th.ICheck : Th.IClose, Ok ? 22f : 18f, Th.Bg, Rectangle.Round(inner));
        }
    }

    /// <summary>Barra lateral: marca, pasos del asistente y pie.</summary>
    class Sidebar : Flat
    {
        public int Current;
        public bool Failed;
        readonly Image logo;

        static readonly string[,] Steps =
        {
            { "Preparar la tele", "Activa la depuración" },
            { "Elegir la tele", "IP o búsqueda automática" },
            { "Instalar", "Openviu y sus permisos" },
            { "Listo", "Pulsa Home en el mando" },
        };

        public Sidebar()
        {
            Surface = Th.Side;
            Stream s = Assembly.GetExecutingAssembly().GetManifestResourceStream("logo.png");
            if (s != null) logo = Image.FromStream(s);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Th.Side);
            Gfx.Hq(g);
            int x = Th.S(32);
            if (logo != null) g.DrawImage(logo, new Rectangle(x, Th.S(36), Th.S(42), Th.S(42)));
            var tf = TextFormatFlags.NoPadding | TextFormatFlags.SingleLine;
            TextRenderer.DrawText(g, "Openviu", Th.F(17f, true), new Point(x + Th.S(56), Th.S(32)), Th.Text, tf);
            TextRenderer.DrawText(g, "Instalador para tu tele", Th.F(9.5f, false), new Point(x + Th.S(58), Th.S(64)), Th.Muted, tf);

            int top = Th.S(140), gap = Th.S(76), d = Th.S(30);
            for (int i = 0; i < 4; i++)
            {
                int y = top + i * gap;
                var c = new Rectangle(x, y, d, d);
                bool done = i < Current, cur = i == Current;
                if (i < 3)
                {
                    var lr = new RectangleF(x + d / 2f - Th.S(1), y + d + Th.S(6), Th.S(2), gap - d - Th.S(12));
                    if (done)
                        using (var b = new LinearGradientBrush(new RectangleF(lr.X, lr.Y - 1, lr.Width, lr.Height + 2), Th.Accent, Th.Accent2, LinearGradientMode.Vertical))
                            g.FillRectangle(b, lr);
                    else
                        using (var b = new SolidBrush(Th.Line)) g.FillRectangle(b, lr);
                }
                if (done)
                {
                    using (var b = Gfx.AccentBrush(c)) g.FillEllipse(b, c);
                    Gfx.Glyph(g, Th.ICheck, 9f, Color.White, c);
                }
                else if (cur)
                {
                    Color ring = Failed && i >= 2 ? Th.Red : Th.Accent;
                    using (var b = new SolidBrush(Color.FromArgb(40, ring))) g.FillEllipse(b, RectangleF.Inflate(c, Th.S(5), Th.S(5)));
                    using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, c);
                    TextRenderer.DrawText(g, (i + 1).ToString(), Th.F(10f, true), c, Th.Bg,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
                }
                else
                {
                    using (var p = new Pen(Th.Line, Th.S(2))) g.DrawEllipse(p, RectangleF.Inflate(c, -1, -1));
                    TextRenderer.DrawText(g, (i + 1).ToString(), Th.F(10f, true), c, Th.Faint,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
                }
                int tx = x + d + Th.S(16);
                TextRenderer.DrawText(g, Steps[i, 0], Th.F(11f, true), new Point(tx, y - Th.S(1)), cur || done ? Th.Text : Th.Muted, tf);
                TextRenderer.DrawText(g, Steps[i, 1], Th.F(9f, false), new Point(tx, y + Th.S(21)), cur ? Th.Muted : Th.Faint, tf);
            }

            int fy = Height - Th.S(70);
            using (var p = new Pen(Th.Line)) g.DrawLine(p, x, fy, Width - x, fy);
            TextRenderer.DrawText(g, "Sin anuncios · Libre y rápida", Th.F(9f, true), new Point(x, fy + Th.S(16)), Th.Muted, tf);
            TextRenderer.DrawText(g, "v1.1 · Un proyecto de BylliaStudio", Th.F(8.5f, false), new Point(x, fy + Th.S(38)), Th.Faint, tf);
        }
    }

    // ═══════════════════════════════ Ventana ═══════════════════════════════

    class MainForm : Form
    {
        const int W = 980, H = 660, SideW = 290, TopH = 52, Pad = 48;

        [DllImport("user32.dll")] static extern bool ReleaseCapture();
        [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, int msg, IntPtr w, IntPtr l);
        [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int value, int size);

        readonly Sidebar side = new Sidebar();
        readonly Panel[] pages = new Panel[4];
        int pageW, pageH, inner, barY;

        // Paso 2: elegir la tele.
        Field ip;
        Btn scanBtn;
        FlowLayoutPanel chips;
        Label ipMsg;
        Toggle homeToggle;
        Btn installBtn, revertBtn;

        // Paso 3: instalando.
        Label runOver, runTitle, runSub;
        Progress progress;
        Card acceptCard, stepsCard, logCard;
        Flat acceptTile;
        readonly List<StepRow> rows = new List<StepRow>();
        TextBox logBox;
        Btn detailsBtn, backToResultBtn;
        bool showLog;

        // Paso 4: resultado.
        Badge badge;
        Label resTitle, resMsg, tipTitle, tipText;
        Card tipCard;
        IconTile tipTile;
        Btn resPrimary, resSecondary, resDetails;

        Label prepError;
        Btn prepNext;

        readonly System.Windows.Forms.Timer anim = new System.Windows.Forms.Timer { Interval = 33 };
        readonly Stopwatch clock = Stopwatch.StartNew();
        readonly string adbPath, apkPath;
        TvInstaller installer;
        bool busy, lastOk, lastRevert, lastHome;

        static string SettingsFile
        {
            get
            {
                return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                    "OpenviuInstalador", "ultima-ip.txt");
            }
        }

        static int S(float v) { return Th.S(v); }

        public MainForm()
        {
            using (var g = CreateGraphics()) Th.Scale = g.DpiX / 96f;
            adbPath = TvInstaller.FindNextToExe(@"adb\adb.exe", "adb.exe");
            apkPath = TvInstaller.FindNextToExe("Openviu.apk");

            SuspendLayout();
            AutoScaleMode = AutoScaleMode.None;
            Text = "Instalador de Openviu";
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Th.Bg;
            ForeColor = Th.Text;
            Font = Th.F(10f, false);
            ClientSize = new Size(S(W), S(H));
            DoubleBuffered = true;
            KeyPreview = true;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            side.Bounds = new Rectangle(0, 0, S(SideW), S(H));
            side.MouseDown += DragWindow;
            Controls.Add(side);

            var close = new Btn("", Th.IWinClose, BtnKind.ChromeClose) { Bounds = new Rectangle(S(W - 54), S(10), S(44), S(32)) };
            close.Click += delegate { Close(); };
            var min = new Btn("", Th.IMin, BtnKind.Chrome) { Bounds = new Rectangle(S(W - 102), S(10), S(44), S(32)) };
            min.Click += delegate { WindowState = FormWindowState.Minimized; };
            Controls.Add(close);
            Controls.Add(min);
            MouseDown += DragWindow;

            pageW = S(W - SideW);
            pageH = S(H - TopH);
            inner = pageW - S(Pad) * 2;
            barY = pageH - S(Pad) - S(48);
            for (int i = 0; i < 4; i++)
            {
                pages[i] = new Panel { Bounds = new Rectangle(S(SideW), S(TopH), pageW, pageH), BackColor = Th.Bg, Visible = false };
                pages[i].MouseDown += DragWindow;
                Controls.Add(pages[i]);
            }
            BuildPrepare(pages[0]);
            BuildChoose(pages[1]);
            BuildRun(pages[2]);
            BuildResult(pages[3]);
            ShowPage(0);

            if (adbPath == null || apkPath == null)
            {
                prepNext.Enabled = false;
                prepError.Text = "Faltan archivos junto al programa (" +
                    (adbPath == null ? "la carpeta «adb»" : "") + (adbPath == null && apkPath == null ? " y " : "") +
                    (apkPath == null ? "«Openviu.apk»" : "") + "). Descomprime el ZIP completo y abre el programa desde esa carpeta.";
                prepError.Visible = true;
            }
            else
            {
                installer = new TvInstaller(adbPath, apkPath);
                installer.Log = s => BeginInvoke(new Action(() => Log(s)));
                installer.Step = (k, st, t) => BeginInvoke(new Action(() => OnStep(k, st, t)));
                installer.Confirm = q => (bool)Invoke(new Func<bool>(() =>
                    MessageBox.Show(this, q, "Openviu", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes));
            }

            anim.Tick += delegate
            {
                Anim.T = (float)clock.Elapsed.TotalSeconds;
                progress.Invalidate();
                if (acceptCard.Visible) acceptTile.Invalidate();
                foreach (StepRow r in rows)
                    if (r.State == StepState.Running) r.Invalidate();
            };
            LoadLastIp();
            ResumeLayout(false);
        }

        protected override CreateParams CreateParams
        {
            get
            {
                var cp = base.CreateParams;
                cp.Style |= 0x00020000 | 0x00080000; // minimizar desde la barra de tareas
                cp.ClassStyle |= 0x00020000;         // sombra
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try
            {
                int round = 2; // Windows 11: esquinas redondeadas
                DwmSetWindowAttribute(Handle, 33, ref round, 4);
                int border = 0x003B302B; // borde fino (COLORREF: 0x00BBGGRR)
                DwmSetWindowAttribute(Handle, 34, ref border, 4);
            }
            catch { }
        }

        void DragWindow(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            ReleaseCapture();
            SendMessage(Handle, 0xA1, (IntPtr)2, IntPtr.Zero);
        }

        // ─────────────── piezas comunes ───────────────

        static Label Lbl(Control parent, string text, Font f, Color c, int x, int y, int w)
        {
            var l = new Label
            {
                Text = text,
                Font = f,
                ForeColor = c,
                BackColor = parent.BackColor,
                AutoSize = true,
                MaximumSize = new Size(w, 0),
                Location = new Point(x, y),
                UseMnemonic = false,
                Padding = Padding.Empty,
                Margin = Padding.Empty,
            };
            parent.Controls.Add(l);
            return l;
        }

        /// <summary>Antetítulo, título y subtítulo de una pantalla. Devuelve los tres textos.</summary>
        Label[] Header(Panel p, string over, string title, string sub)
        {
            int x = S(Pad);
            var a = Lbl(p, over, Th.F(8.5f, true), Th.Accent, x, S(6), inner);
            var b = Lbl(p, title, Th.F(21f, true), Th.Text, x - S(2), S(26), inner);
            var c = Lbl(p, sub, Th.F(10.5f, false), Th.Muted, x, S(74), inner);
            return new[] { a, b, c };
        }

        Card NewCard(Control parent, int x, int y, int w, int h)
        {
            var c = new Card { Bounds = new Rectangle(x, y, w, h), Outer = parent.BackColor };
            parent.Controls.Add(c);
            return c;
        }

        /// <summary>Icono en un cuadrado redondeado con degradado (las tarjetas de instrucciones).</summary>
        class IconTile : Flat
        {
            public string Glyph;
            public int Number;

            protected override void OnPaint(PaintEventArgs e)
            {
                var g = e.Graphics;
                g.Clear(Surface);
                Gfx.Hq(g);
                var r = new RectangleF(0, 0, Width - 1, Height - 1);
                using (var b = new LinearGradientBrush(r, Color.FromArgb(52, 72, 150), Color.FromArgb(88, 54, 150), LinearGradientMode.ForwardDiagonal))
                    Gfx.Fill(g, r, Th.S(13), b);
                Gfx.Stroke(g, r, Th.S(13), Color.FromArgb(60, 255, 255, 255), 1);
                Gfx.Glyph(g, Glyph, 15f, Color.White, Rectangle.Round(r));
                if (Number > 0)
                {
                    int d = Th.S(20);
                    var c = new Rectangle(Width - d, 0, d, d);
                    using (var b = new SolidBrush(Color.White)) g.FillEllipse(b, c);
                    TextRenderer.DrawText(g, Number.ToString(), Th.F(8f, true), c, Th.Bg,
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
                }
            }
        }

        // ─────────────── 1. Preparar la tele ───────────────

        void BuildPrepare(Panel p)
        {
            Header(p, "PASO 1 DE 3", "Prepara tu tele", "Solo hace falta la primera vez. Coge el mando y sigue estos pasos.");
            string[,] items =
            {
                { Th.ISettings, "Activa las Opciones de desarrollador",
                  "Ajustes → Sistema → Información. Pulsa 7 veces «Compilación del SO» hasta que la tele diga que ya eres desarrollador." },
                { Th.ICode, "Activa la Depuración USB",
                  "Ajustes → Sistema → Opciones de desarrollador → «Depuración USB». Así este PC puede instalar Openviu por la red." },
                { Th.IWifi, "Conecta la tele y el PC al mismo router",
                  "Por wifi o por cable, pero en la misma red de casa. La IP de la tele está en Ajustes → Red e Internet." },
            };
            int y = S(124), h = S(104);
            for (int i = 0; i < 3; i++)
            {
                var c = NewCard(p, S(Pad), y, inner, h);
                var tile = new IconTile { Glyph = items[i, 0], Number = i + 1, Surface = c.Fill, Bounds = new Rectangle(S(22), (h - S(54)) / 2, S(54), S(54)) };
                c.Controls.Add(tile);
                int tx = S(98);
                var t = Lbl(c, items[i, 1], Th.F(11.5f, true), Th.Text, tx, S(20), inner - tx - S(24));
                Lbl(c, items[i, 2], Th.F(9.5f, false), Th.Muted, tx, t.Bottom + S(5), inner - tx - S(24));
                y += h + S(14);
            }

            prepError = Lbl(p, "", Th.F(9.5f, false), Th.Red, S(Pad), barY - S(46), inner);
            prepError.Visible = false;

            prepNext = new Btn("Continuar", Th.INext, BtnKind.Primary) { Height = S(48) };
            prepNext.Fit(S(28));
            prepNext.Location = new Point(pageW - S(Pad) - prepNext.Width, barY);
            prepNext.Click += delegate { ShowPage(1); };
            p.Controls.Add(prepNext);
            var skip = Lbl(p, "¿Ya lo hiciste antes? Pulsa Continuar directamente.", Th.F(9.5f, false), Th.Faint, S(Pad), barY + S(14), inner - prepNext.Width - S(20));
            skip.Name = "skip";
        }

        // ─────────────── 2. Elegir la tele ───────────────

        void BuildChoose(Panel p)
        {
            Header(p, "PASO 2 DE 3", "¿En qué tele lo instalo?", "Escribe la IP de la tele o deja que la busque en tu red.");

            var c = NewCard(p, S(Pad), S(124), inner, S(184));
            Lbl(c, "Dirección IP de la tele", Th.F(9.5f, true), Th.Muted, S(24), S(20), inner);
            int bw = S(156);
            ip = new Field("Por ejemplo 192.168.1.50") { BackColor = c.Fill, Bounds = new Rectangle(S(24), S(48), inner - S(48) - bw - S(12), S(54)) };
            ip.Box.KeyDown += (s, e) =>
            {
                if (e.KeyCode == Keys.Enter)
                {
                    e.SuppressKeyPress = true;
                    StartJob(false);
                }
            };
            c.Controls.Add(ip);
            scanBtn = new Btn("Buscar tele", Th.ISearch, BtnKind.Secondary) { Surface = c.Fill, Bounds = new Rectangle(inner - S(24) - bw, S(48), bw, S(54)) };
            scanBtn.Click += async delegate { await DoScan(); };
            c.Controls.Add(scanBtn);
            chips = new FlowLayoutPanel { BackColor = c.Fill, Bounds = new Rectangle(S(22), S(116), inner - S(44), S(46)), WrapContents = false };
            c.Controls.Add(chips);
            ipMsg = Lbl(c, "Pulsa «Buscar tele» para encontrarla sola: tarda un par de segundos.", Th.F(9.5f, false), Th.Faint, S(24), S(126), inner - S(48));

            var t = NewCard(p, S(Pad), S(322), inner, S(96));
            var tile = new IconTile { Glyph = Th.IHome, Surface = t.Fill, Bounds = new Rectangle(S(22), S(21), S(54), S(54)) };
            t.Controls.Add(tile);
            var tt = Lbl(t, "Usar como pantalla de inicio", Th.F(11.5f, true), Th.Text, S(98), S(20), inner - S(200));
            Lbl(t, "Sustituye al launcher de Google: al pulsar Home verás Openviu. Se puede deshacer cuando quieras.",
                Th.F(9.5f, false), Th.Muted, S(98), tt.Bottom + S(4), inner - S(200));
            homeToggle = new Toggle { Surface = t.Fill };
            homeToggle.Location = new Point(inner - S(24) - homeToggle.Width, (S(96) - homeToggle.Height) / 2);
            t.Controls.Add(homeToggle);

            var back = new Btn("Atrás", Th.IBack, BtnKind.Ghost) { Height = S(48) };
            back.Fit(S(18));
            back.Location = new Point(S(Pad) - S(14), barY);
            back.Click += delegate { ShowPage(0); };
            p.Controls.Add(back);

            revertBtn = new Btn("Volver al launcher original", Th.IUndo, BtnKind.Ghost) { Height = S(48) };
            revertBtn.Fit(S(18));
            revertBtn.Location = new Point(back.Right + S(8), barY);
            revertBtn.Click += delegate
            {
                if (MessageBox.Show(this, "Se reactivará el launcher original de la tele.\nOpenviu seguirá instalado como app.\n\n¿Continuar?",
                        "Openviu", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                    StartJob(true);
            };
            p.Controls.Add(revertBtn);

            installBtn = new Btn("Instalar Openviu", Th.IDownload, BtnKind.Primary) { Height = S(48) };
            installBtn.Fit(S(28));
            installBtn.Location = new Point(pageW - S(Pad) - installBtn.Width, barY);
            installBtn.Click += delegate { StartJob(false); };
            p.Controls.Add(installBtn);
        }

        void SetChips(List<string> found)
        {
            chips.SuspendLayout();
            foreach (Control old in chips.Controls.Cast<Control>().ToList()) old.Dispose();
            chips.Controls.Clear();
            foreach (string addr in found.Take(4))
            {
                string a = addr;
                var b = new Btn(a, Th.ITv, a == ip.Box.Text.Trim() ? BtnKind.ChipOn : BtnKind.Chip)
                {
                    Surface = chips.BackColor,
                    Height = S(42),
                    Margin = new Padding(0, 0, S(10), 0),
                    Font = Th.F(10f, true),
                };
                b.Fit(S(16));
                b.Click += delegate
                {
                    ip.Box.Text = a;
                    foreach (Btn other in chips.Controls.OfType<Btn>())
                    {
                        other.Kind = other == b ? BtnKind.ChipOn : BtnKind.Chip;
                        other.Invalidate();
                    }
                };
                chips.Controls.Add(b);
            }
            chips.ResumeLayout();
            chips.Visible = found.Count > 0;
            ipMsg.Visible = found.Count == 0;
        }

        void SetIpMessage(string text, Color c)
        {
            ipMsg.Text = text;
            ipMsg.ForeColor = c;
            ipMsg.Visible = true;
            chips.Visible = false;
        }

        async Task DoScan()
        {
            scanBtn.Enabled = false;
            scanBtn.Text = "Buscando…";
            SetIpMessage("Buscando teles con la depuración activada en tu red…", Th.Muted);
            List<string> found = await Task.Run(() => TvInstaller.Scan());
            scanBtn.Text = "Buscar tele";
            scanBtn.Enabled = true;
            if (found.Count == 0)
            {
                SetIpMessage("No encontré ninguna. Revisa el paso 1 (Depuración USB) o escribe la IP a mano.", Th.Amber);
                return;
            }
            if (ip.Box.Text.Trim().Length == 0 || found.Count == 1) ip.Box.Text = found[0];
            SetChips(found);
        }

        string ReadIp()
        {
            string text = ip.Box.Text.Trim();
            // Solo "IP" o "IP:puerto" (números): el texto acaba en la línea de órdenes de adb.
            string[] parts = text.Split(':');
            string host = parts[0];
            int port = 5555;
            bool portOk = parts.Length == 1 || (parts.Length == 2 && int.TryParse(parts[1], out port) && port > 0 && port < 65536);
            IPAddress a;
            if (!portOk || !IPAddress.TryParse(host, out a) || a.AddressFamily != AddressFamily.InterNetwork || host.Count(ch => ch == '.') != 3)
            {
                ip.Error = true;
                SetIpMessage(text.Length == 0
                    ? "Escribe la IP de la tele (por ejemplo 192.168.1.50) o pulsa «Buscar tele»."
                    : "Esa IP no es válida. Debe tener cuatro números separados por puntos, como 192.168.1.50.", Th.Red);
                ip.Box.Focus();
                return null;
            }
            SaveIp(text);
            return text;
        }

        // ─────────────── 3. Instalando ───────────────

        void BuildRun(Panel p)
        {
            var h = Header(p, "PASO 3 DE 3", "Instalando Openviu", "No apagues la tele ni cierres esta ventana. Tarda uno o dos minutos.");
            runOver = h[0];
            runTitle = h[1];
            runSub = h[2];
            progress = new Progress { Bounds = new Rectangle(S(Pad), S(124), inner, S(6)) };
            p.Controls.Add(progress);

            acceptCard = NewCard(p, S(Pad), S(148), inner, S(84));
            acceptCard.SetColors(Th.AmberBg, Color.FromArgb(110, Th.Amber));
            acceptTile = new IconTileAmber { Surface = acceptCard.Fill, Bounds = new Rectangle(S(20), S(17), S(50), S(50)) };
            acceptCard.Controls.Add(acceptTile);
            var a1 = Lbl(acceptCard, "Mira la tele y acepta el aviso", Th.F(11.5f, true), Th.Amber, S(88), S(17), inner - S(110));
            Lbl(acceptCard, "Sale «¿Permitir depuración USB?». Marca «Permitir siempre desde este ordenador» y pulsa Aceptar.",
                Th.F(9.5f, false), Th.Text, S(88), a1.Bottom + S(4), inner - S(110));
            acceptCard.Visible = false;

            stepsCard = NewCard(p, S(Pad), S(148), inner, S(100));
            logCard = NewCard(p, S(Pad), S(148), inner, S(100));
            logBox = new TextBox
            {
                Multiline = true,
                ReadOnly = true,
                ScrollBars = ScrollBars.Vertical,
                BorderStyle = BorderStyle.None,
                BackColor = logCard.Fill,
                ForeColor = Th.Muted,
                Font = new Font(FontFamily.Families.Any(f => f.Name == "Cascadia Mono") ? "Cascadia Mono" : "Consolas", 9f),
            };
            logCard.Controls.Add(logBox);
            logCard.Visible = false;

            detailsBtn = new Btn("Ver detalles", Th.IList, BtnKind.Ghost) { Height = S(48) };
            detailsBtn.Fit(S(18));
            detailsBtn.Location = new Point(S(Pad) - S(14), barY);
            detailsBtn.Click += delegate
            {
                showLog = !showLog;
                detailsBtn.Text = showLog ? "Ver pasos" : "Ver detalles";
                detailsBtn.Glyph = showLog ? Th.ICheck : Th.IList;
                LayoutRun();
            };
            p.Controls.Add(detailsBtn);

            backToResultBtn = new Btn("Volver al resultado", Th.INext, BtnKind.Secondary) { Height = S(48) };
            backToResultBtn.Fit(S(22));
            backToResultBtn.Location = new Point(pageW - S(Pad) - backToResultBtn.Width, barY);
            backToResultBtn.Click += delegate { ShowPage(3); };
            backToResultBtn.Visible = false;
            p.Controls.Add(backToResultBtn);
        }

        class IconTileAmber : Flat
        {
            protected override void OnPaint(PaintEventArgs e)
            {
                var g = e.Graphics;
                g.Clear(Surface);
                Gfx.Hq(g);
                var r = new RectangleF(0, 0, Width - 1, Height - 1);
                float pulse = 0.5f + 0.5f * (float)Math.Sin(Anim.T * 4);
                using (var b = new SolidBrush(Color.FromArgb((int)(40 + 50 * pulse), Th.Amber))) g.FillEllipse(b, r);
                var inn = RectangleF.Inflate(r, -Width * 0.16f, -Height * 0.16f);
                using (var b = new SolidBrush(Th.Amber)) g.FillEllipse(b, inn);
                Gfx.Glyph(g, Th.IRemote, 13f, Th.Bg, Rectangle.Round(inn));
            }
        }

        void SetupSteps(bool revert, bool asHome)
        {
            foreach (StepRow r in rows) r.Dispose();
            rows.Clear();
            var list = new List<string[]> { new[] { "connect", "Conectar con la tele" } };
            if (revert)
            {
                list.Add(new[] { "revert", "Reactivar el launcher original" });
            }
            else
            {
                list.Add(new[] { "install", "Instalar Openviu" });
                list.Add(new[] { "perms", "Activar Recientes y Reproduciendo ahora" });
                if (asHome) list.Add(new[] { "home", "Poner Openviu como pantalla de inicio" });
            }
            for (int i = 0; i < list.Count; i++)
            {
                var r = new StepRow { Key = list[i][0], Title = list[i][1], Detail = "Pendiente", Surface = stepsCard.Fill, Last = i == list.Count - 1 };
                rows.Add(r);
                stepsCard.Controls.Add(r);
            }
            runOver.Text = revert ? "RESTAURAR" : "PASO 3 DE 3";
            runTitle.Text = revert ? "Restaurando el launcher original" : "Instalando Openviu";
            runSub.Text = "No apagues la tele ni cierres esta ventana.";
            acceptCard.Visible = false;
            showLog = false;
            detailsBtn.Text = "Ver detalles";
            detailsBtn.Glyph = Th.IList;
            backToResultBtn.Visible = false;
            progress.Value = 0;
            progress.Busy = true;
            LayoutRun();
        }

        void LayoutRun()
        {
            int y = S(148);
            if (acceptCard.Visible)
            {
                acceptCard.Top = y;
                y += acceptCard.Height + S(14);
            }
            int rh = S(62);
            for (int i = 0; i < rows.Count; i++) rows[i].Bounds = new Rectangle(S(1), S(8) + i * rh, inner - S(2), rh);
            stepsCard.Bounds = new Rectangle(S(Pad), y, inner, rows.Count * rh + S(16));
            logCard.Bounds = new Rectangle(S(Pad), y, inner, Math.Max(S(120), barY - S(18) - y));
            logBox.Bounds = new Rectangle(S(18), S(14), logCard.Width - S(30), logCard.Height - S(28));
            stepsCard.Visible = !showLog;
            logCard.Visible = showLog;
            if (showLog)
            {
                logBox.SelectionStart = logBox.TextLength;
                logBox.ScrollToCaret();
            }
        }

        void OnStep(string key, StepState state, string text)
        {
            StepRow row = rows.FirstOrDefault(r => r.Key == key);
            if (row == null) return;
            row.State = state;
            row.Detail = text;
            row.Invalidate();
            if (key == "connect")
            {
                bool waiting = state == StepState.Waiting;
                if (acceptCard.Visible != waiting)
                {
                    acceptCard.Visible = waiting;
                    LayoutRun();
                }
            }
            int done = rows.Count(r => r.State == StepState.Done);
            float partial = rows.Any(r => r.State == StepState.Running || r.State == StepState.Waiting) ? 0.5f : 0f;
            progress.Value = (done + partial) / rows.Count;
            progress.Invalidate();
        }

        void Log(string s)
        {
            logBox.AppendText((logBox.TextLength > 0 ? "\r\n" : "") + s);
        }

        async void StartJob(bool revert)
        {
            await RunJob(revert);
        }

        async Task RunJob(bool revert)
        {
            if (busy || installer == null) return;
            string addr = ReadIp();
            if (addr == null) return;
            bool asHome = homeToggle.Checked;
            logBox.Clear();
            SetupSteps(revert, asHome);
            ShowPage(2);
            busy = true;
            anim.Start();
            bool ok = await Task.Run(() => installer.Connect(addr) && (revert ? installer.Revert() : installer.Install(asHome)));
            busy = false;
            await Task.Delay(500); // que se vea el último paso marcado antes de cambiar de pantalla
            anim.Stop();
            progress.Busy = false;
            if (ok) progress.Value = 1;
            progress.Invalidate();
            ShowResult(ok, revert, asHome);
        }

        // ─────────────── 4. Resultado ───────────────

        void BuildResult(Panel p)
        {
            int cx = pageW / 2, w = S(540);
            badge = new Badge { Surface = p.BackColor, Bounds = new Rectangle(cx - S(60), S(40), S(120), S(120)) };
            p.Controls.Add(badge);
            resTitle = new Label { Font = Th.F(22f, true), ForeColor = Th.Text, BackColor = p.BackColor, TextAlign = ContentAlignment.MiddleCenter, Bounds = new Rectangle(cx - w / 2, S(176), w, S(48)), UseMnemonic = false };
            resMsg = new Label { Font = Th.F(10.5f, false), ForeColor = Th.Muted, BackColor = p.BackColor, TextAlign = ContentAlignment.TopCenter, Bounds = new Rectangle(cx - w / 2, S(228), w, S(52)), UseMnemonic = false };
            p.Controls.Add(resTitle);
            p.Controls.Add(resMsg);

            tipCard = NewCard(p, cx - w / 2, S(296), w, S(88));
            tipTile = new IconTile { Glyph = Th.IHome, Surface = tipCard.Fill, Bounds = new Rectangle(S(20), S(17), S(54), S(54)) };
            tipCard.Controls.Add(tipTile);
            tipTitle = Lbl(tipCard, "", Th.F(11.5f, true), Th.Text, S(94), S(18), w - S(116));
            tipText = Lbl(tipCard, "", Th.F(9.5f, false), Th.Muted, S(94), S(44), w - S(116));

            resDetails = new Btn("Ver detalles", Th.IList, BtnKind.Ghost) { Height = S(48) };
            resDetails.Fit(S(18));
            resDetails.Location = new Point(S(Pad) - S(14), barY);
            resDetails.Click += delegate
            {
                showLog = true;
                detailsBtn.Text = "Ver pasos";
                detailsBtn.Glyph = Th.ICheck;
                backToResultBtn.Visible = true;
                ShowPage(2);
                LayoutRun();
            };
            p.Controls.Add(resDetails);

            resPrimary = new Btn("Cerrar", null, BtnKind.Primary) { Height = S(48) };
            resSecondary = new Btn("Instalar en otra tele", Th.ITv, BtnKind.Secondary) { Height = S(48) };
            resPrimary.Click += delegate
            {
                if (lastOk) Close();
                else StartJob(lastRevert);
            };
            resSecondary.Click += delegate { ShowPage(1); };
            p.Controls.Add(resPrimary);
            p.Controls.Add(resSecondary);
        }

        void ShowResult(bool ok, bool revert, bool asHome)
        {
            lastOk = ok;
            lastRevert = revert;
            lastHome = asHome;
            badge.Ok = ok;
            badge.Invalidate();
            side.Failed = !ok;
            if (ok)
            {
                resTitle.Text = revert ? "Launcher original restaurado" : "¡Openviu está instalado!";
                resMsg.Text = revert
                    ? "La tele vuelve a usar su launcher de fábrica. Openviu sigue instalado como una app más."
                    : asHome
                        ? "Ya es la pantalla de inicio de tu tele: sin anuncios, rápida y a tu gusto."
                        : "Está instalado como app. Puedes ponerlo como pantalla de inicio cuando quieras.";
                tipTitle.Text = revert ? "Pulsa Home en el mando" : asHome ? "Pulsa Home en el mando" : "Búscalo en Apps";
                tipText.Text = revert
                    ? "Verás el launcher original. Para volver a Openviu, instálalo de nuevo con la casilla de inicio."
                    : asHome
                        ? "Openviu aparece al momento. Mantén OK sobre una app para ver sus opciones."
                        : "Abre la fila de apps de la tele y entra en Openviu.";
                tipTile.Glyph = !revert && !asHome ? Th.IApps : Th.IHome;
                resPrimary.Text = "Terminar";
                resPrimary.Glyph = Th.ICheck;
            }
            else
            {
                bool installedAnyway = installer != null && installer.UnknownLauncher;
                resTitle.Text = installedAnyway ? "Instalado, pero no como inicio" : "No se pudo completar";
                resMsg.Text = installer != null && installer.LastError != null ? installer.LastError : "Algo falló. Mira los detalles.";
                tipTitle.Text = installedAnyway ? "Openviu está en Apps" : "Antes de reintentar";
                tipText.Text = installedAnyway
                    ? "Puedes abrirlo desde la fila de apps. Esta marca no deja cambiar su pantalla de inicio todavía."
                    : "Comprueba que la tele está encendida, la Depuración USB activada y la IP es la correcta.";
                tipTile.Glyph = installedAnyway ? Th.IApps : Th.IWarn;
                resPrimary.Text = "Reintentar";
                resPrimary.Glyph = Th.IRefresh;
            }
            resSecondary.Text = ok ? "Instalar en otra tele" : "Cambiar la IP";
            resSecondary.Glyph = ok ? Th.ITv : Th.IBack;
            resPrimary.Fit(S(28));
            resSecondary.Fit(S(22));
            resPrimary.Location = new Point(pageW - S(Pad) - resPrimary.Width, barY);
            resSecondary.Location = new Point(resPrimary.Left - S(12) - resSecondary.Width, barY);
            tipTile.Invalidate();
            ShowPage(3);
            if (!ok)
            {
                // Si falla, la barra lateral se queda en «Instalar», marcado en rojo.
                side.Current = 2;
                side.Failed = true;
                side.Invalidate();
            }
        }

        // ─────────────── navegación ───────────────

        void ShowPage(int i)
        {
            for (int k = 0; k < pages.Length; k++) pages[k].Visible = k == i;
            side.Current = i;
            if (i < 3) side.Failed = false;
            side.Invalidate();
            if (i == 0) prepNext.Focus();
            if (i == 1)
            {
                if (ip.Box.Text.Length == 0) ip.Box.Focus();
                else installBtn.Focus();
            }
            if (i == 3) resPrimary.Focus();
        }

        void LoadLastIp()
        {
            try { if (File.Exists(SettingsFile)) ip.Box.Text = File.ReadAllText(SettingsFile).Trim(); } catch { }
        }

        static void SaveIp(string addr)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(SettingsFile));
                File.WriteAllText(SettingsFile, addr);
            }
            catch { }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            e.Graphics.Clear(Th.Bg);
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Escape && !busy && pages[1].Visible) ShowPage(0);
            base.OnKeyDown(e);
        }

        /// <summary>Prueba automática: --auto IP REGISTRO (instala, guarda el registro y cierra).</summary>
        protected override async void OnShown(EventArgs e)
        {
            base.OnShown(e);
            string[] a = Environment.GetCommandLineArgs();
            if (a.Length != 4 || a[1] != "--auto" || installer == null) return;
            ShowPage(1);
            ip.Box.Text = a[2];
            await RunJob(false);
            File.WriteAllText(a[3], logBox.Text + Environment.NewLine + "[resultado] " + resTitle.Text +
                Environment.NewLine + "[pasos] " + string.Join(" | ", rows.Select(r => r.Key + "=" + r.State + " (" + r.Detail + ")")),
                Encoding.UTF8);
            Close();
        }

        /// <summary>Para las capturas de diseño (--captura): rellena cada pantalla con datos de ejemplo.</summary>
        public void ShowDemo(int demo)
        {
            Anim.T = 0.35f;
            switch (demo)
            {
                case 1:
                    ShowPage(1);
                    ip.Box.Text = "192.168.1.50";
                    SetChips(new List<string> { "192.168.1.50", "192.168.1.62" });
                    break;
                case 2:
                case 4:
                    SetupSteps(false, true);
                    ShowPage(2);
                    OnStep("connect", demo == 4 ? StepState.Waiting : StepState.Done, demo == 4 ? "Esperando a que aceptes el aviso en la tele" : "Conectado a 192.168.1.50:5555");
                    if (demo == 2) OnStep("install", StepState.Running, "Copiando Openviu a la tele (puede tardar un minuto)");
                    break;
                case 3:
                    SetupSteps(false, true);
                    foreach (StepRow r in rows) r.State = StepState.Done;
                    ShowResult(true, false, true);
                    break;
                case 5:
                    SetupSteps(false, true);
                    OnStep("connect", StepState.Failed, "La tele no responde");
                    ShowResult(false, false, true);
                    resMsg.Text = "La tele no responde en 192.168.1.50:5555. Revisa la IP, que la Depuración USB siga activada y que la tele y el PC estén en la misma red.";
                    break;
                default:
                    ShowPage(0);
                    break;
            }
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (busy && MessageBox.Show(this, "Hay una instalación en marcha. ¿Cerrar igualmente?", "Openviu",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
            {
                e.Cancel = true;
                return;
            }
            // Cierra el servicio de adb para que la carpeta se pueda borrar o mover.
            if (installer != null) installer.StopServer();
            base.OnFormClosing(e);
        }
    }
}
