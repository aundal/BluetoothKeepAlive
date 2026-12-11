// BluetoothKeepAlive - holder en stille lydstrøm åben, så Bluetooth-headsettet ikke kobler fra ved stilhed.
// Tray-ikon ved uret: højreklik for status, aktiver/deaktiver, foretrukken enhed, log og afslut.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Media;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32;

namespace BluetoothKeepAlive
{
    // ---------- COM-interfaces til lyd-enheder ----------
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
        int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice device);
        int RegisterEndpointNotificationCallback(IntPtr client);
        int UnregisterEndpointNotificationCallback(IntPtr client);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
        int OpenPropertyStore(int access, out IntPtr store);
        int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        int GetState(out int state);
    }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumeratorCom { }

    [ComImport, Guid("5D3E9C2A-7B1F-4E8A-9C3D-2F1A0B4E5D6C"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMNotificationClient
    {
        int OnDeviceStateChanged([MarshalAs(UnmanagedType.LPWStr)] string id, int newState);
        int OnDeviceAdded([MarshalAs(UnmanagedType.LPWStr)] string id);
        int OnDeviceRemoved([MarshalAs(UnmanagedType.LPWStr)] string id);
        int OnDefaultDeviceChanged(int flow, int role, [MarshalAs(UnmanagedType.LPWStr)] string id);
        int OnPropertyValueChanged([MarshalAs(UnmanagedType.LPWStr)] string id, IntPtr key);
    }

    class DeviceNotificationClient : IMMNotificationClient
    {
        private readonly Action _onChanged;
        public DeviceNotificationClient(Action onChanged) { _onChanged = onChanged; }
        public int OnDeviceStateChanged(string id, int newState) { _onChanged(); return 0; }
        public int OnDeviceAdded(string id) { _onChanged(); return 0; }
        public int OnDeviceRemoved(string id) { _onChanged(); return 0; }
        public int OnDefaultDeviceChanged(int flow, int role, string id) { return 0; }
        public int OnPropertyValueChanged(string id, IntPtr key) { return 0; }
    }

    class AudioDevice
    {
        public string Id;
        public string Label;
        public bool IsActive;
    }

    static class AudioHelper
    {
        // Sætter standardenhed via PowerShell AudioDeviceCmdlets (virker på alle Windows-versioner)
        public static bool SetDefault(string id)
        {
            try
            {
                // Installer AudioDeviceCmdlets hvis det mangler (engangs-installation)
                string modPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "WindowsPowerShell", "Modules", "AudioDeviceCmdlets");
                if (!Directory.Exists(modPath))
                {
                    var ip = new ProcessStartInfo
                    {
                        FileName = "powershell.exe",
                        Arguments = "-NoProfile -ExecutionPolicy Bypass -Command \"Install-Module AudioDeviceCmdlets -Scope CurrentUser -Force -AllowClobber -ErrorAction SilentlyContinue\"",
                        UseShellExecute = false,
                        CreateNoWindow = true,
                        WindowStyle = ProcessWindowStyle.Hidden
                    };
                    using (var ip2 = Process.Start(ip)) { ip2.WaitForExit(120000); }
                }
                string fullId = id.StartsWith("{0.0.0.") ? id : "{0.0.0.00000000}." + id;
                var psi = new ProcessStartInfo
                {
                    FileName = "powershell.exe",
                    Arguments = "-NoProfile -ExecutionPolicy Bypass -Command \"Import-Module AudioDeviceCmdlets -ErrorAction Stop; Set-AudioDevice -Id '" + fullId + "'\"",
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WindowStyle = ProcessWindowStyle.Hidden
                };
                using (var p = Process.Start(psi))
                {
                    p.WaitForExit(15000);
                    return p.ExitCode == 0;
                }
            }
            catch { return false; }
        }

        public static string GetDefaultId()
        {
            try
            {
                var en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                IMMDevice dev;
                int hr = en.GetDefaultAudioEndpoint(0, 0, out dev);
                if (hr != 0) return null;
                string id;
                dev.GetId(out id);
                return id;
            }
            catch { return null; }
        }

        public static List<AudioDevice> GetRenderDevices()
        {
            var result = new List<AudioDevice>();
            string root = @"SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render";
            using (var key = Registry.LocalMachine.OpenSubKey(root))
            {
                if (key == null) return result;
                foreach (string subName in key.GetSubKeyNames())
                {
                    using (var sub = key.OpenSubKey(subName))
                    using (var props = sub.OpenSubKey("Properties"))
                    {
                        if (props == null) continue;
                        string name = props.GetValue("{a45c254e-df1c-4efd-8020-67d146a850e0},2") as string;
                        string desc = props.GetValue("{b3f8fa53-0004-438e-9003-51a46e139bfc},6") as string;
                        if (string.IsNullOrEmpty(name)) continue;
                        int state = 0;
                        object s = sub.GetValue("DeviceState");
                        if (s != null) state = Convert.ToInt32(s);
                        result.Add(new AudioDevice
                        {
                            Id = subName,
                            Label = name + " (" + desc + ")",
                            IsActive = (state & 1) != 0
                        });
                    }
                }
            }
            return result.OrderByDescending(d => d.IsActive).ThenBy(d => d.Label).ToList();
        }
    }

    class Program
    {
        static string Dir = AppDomain.CurrentDomain.BaseDirectory;
        static string LogFile = Path.Combine(Dir, "keepalive.log");
        // Stilhed genereres i hukommelsen (ingen ekstern fil nødvendig)
        static string IcoFile = Path.Combine(Dir, "bt.ico");
        static string CfgFile = Path.Combine(Dir, "preferred-devices.txt");
        static string OldCfgFile = Path.Combine(Dir, "preferred-device.txt");
        static DateTime StartTime = DateTime.Now;

        static SoundPlayer _player;
        static NotifyIcon _notify;
        static ContextMenuStrip _menu;
        static ToolStripMenuItem _miStatus, _miEnabled, _miAuto, _miPref;
        static System.Windows.Forms.Timer _heartbeatTimer;
        static DeviceNotificationClient _notificationClient;
        static IMMDeviceEnumerator _enumerator;

        static void WriteLog(string msg)
        {
            try
            {
                string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + msg;
                File.AppendAllText(LogFile, line + Environment.NewLine);
                var fi = new FileInfo(LogFile);
                if (fi.Exists && fi.Length > 200 * 1024)
                {
                    if (File.Exists(LogFile + ".old")) File.Delete(LogFile + ".old"); File.Move(LogFile, LogFile + ".old");
                    File.AppendAllText(LogFile, line + Environment.NewLine);
                }
            }
            catch { }
        }

        static List<string> GetPreferredDevices()
        {
            var list = new List<string>();
            if (File.Exists(CfgFile))
            {
                list = File.ReadAllLines(CfgFile).Select(s => s.Trim()).Where(s => s.Length > 0).ToList();
            }
            else if (File.Exists(OldCfgFile))
            {
                string old = File.ReadAllText(OldCfgFile).Trim();
                if (old.Length > 0) list.Add(old);
            }
            return list;
        }

        static void SavePreferredDevices(List<string> list)
        {
            list = list.Where(s => !string.IsNullOrEmpty(s)).ToList();
            File.WriteAllLines(CfgFile, list);
        }

        static void SetDefaultDevice(string id, string label)
        {
            if (AudioHelper.SetDefault(id))
                WriteLog("Standardenhed sat til: " + label);
            else
                WriteLog("Kunne ikke sætte standardenhed: " + label);
        }

        static void ApplyPreferredPriority()
        {
            var list = GetPreferredDevices();
            if (list.Count == 0) return;
            var devices = AudioHelper.GetRenderDevices();
            foreach (string id in list)
            {
                var d = devices.FirstOrDefault(x => x.Id == id && x.IsActive);
                if (d != null)
                {
                    string current = AudioHelper.GetDefaultId();
                    // Undgå unødvendige skift hvis standarden allerede er den foretrukne
                    if (current != null && current.IndexOf(d.Id, StringComparison.OrdinalIgnoreCase) >= 0)
                        return;
                    SetDefaultDevice(d.Id, d.Label);
                    return;
                }
            }
            WriteLog("Ingen foretrukken enhed er aktiv - Windows standardvalg beholdes.");
        }

        static void TogglePreferredDevice(string id, string label)
        {
            var list = GetPreferredDevices();
            if (list.Contains(id))
            {
                list.Remove(id);
                SavePreferredDevices(list);
                WriteLog("Fjernet fra prioritetsliste: " + label);
            }
            else
            {
                list.Add(id);
                SavePreferredDevices(list);
                WriteLog("Tilføjet som prioritet " + list.Count + ": " + label);
            }
            // Første opstart: aktiver autostart én gang (markeres i registry, så den ikke gør det igen)
            try
            {
                using (var rk = Registry.CurrentUser.OpenSubKey(@"Software\BluetoothKeepAlive", true))
                {
                    if (rk == null || rk.GetValue("AutostartInitialized") == null)
                    {
                        SetAutostart(true);
                        _miAuto.Checked = true;
                        using (var create = Registry.CurrentUser.CreateSubKey(@"Software\BluetoothKeepAlive"))
                        {
                            create.SetValue("AutostartInitialized", 1, RegistryValueKind.DWord);
                        }
                        WriteLog("Første opstart: autostart aktiveret.");
                    }
                }
            }
            catch (Exception ex) { WriteLog("Første-opstart tjek fejlede: " + ex.Message); }

            ApplyPreferredPriority();
            UpdatePreferredMenu();
        }

        static void UpdatePreferredMenu()
        {
            var list = GetPreferredDevices();
            foreach (ToolStripItem item in _miPref.DropDownItems)
            {
                var mi = item as ToolStripMenuItem;
                if (mi == null || mi.Tag == null) continue;
                string id = mi.Tag.ToString();
                string tagLabel; MenuLabelStore.Labels.TryGetValue(mi, out tagLabel); if (tagLabel == null) tagLabel = mi.Text;
                int idx = list.IndexOf(id);
                if (idx >= 0)
                {
                    mi.Checked = true;
                    mi.Text = "[" + (idx + 1) + "] " + tagLabel;
                }
                else
                {
                    mi.Checked = false;
                    mi.Text = tagLabel;
                }
            }
        }

        static void RebuildPreferredMenu()
        {
            _miPref.DropDownItems.Clear();
            var list = GetPreferredDevices();
            foreach (var dev in AudioHelper.GetRenderDevices())
            {
                string suffix = dev.IsActive ? "" : " (offline)";
                string fullLabel = dev.Label + suffix;
                var mi = new ToolStripMenuItem(fullLabel);
                mi.Tag = dev.Id;
                MenuLabelStore.Labels[mi] = fullLabel;
                mi.CheckOnClick = false;
                string devId = dev.Id, devLabel = dev.Label;
                mi.Click += (s, e) =>
                {
                    TogglePreferredDevice(devId, devLabel);
                    _miPref.ShowDropDown();
                };
                _miPref.DropDownItems.Add(mi);
            }
            if (list.Count > 0)
            {
                _miPref.DropDownItems.Add(new ToolStripSeparator());
                var info = new ToolStripMenuItem("Klik en enhed for at tilføje/fjerne. Rækkefølge = prioritet.");
                info.Enabled = false;
                _miPref.DropDownItems.Add(info);
            }
            UpdatePreferredMenu();
        }

        static string GetAutostartPath()
        {
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "BluetoothKeepAlive.lnk");
        }

        static bool TestAutostart()
        {
            return File.Exists(GetAutostartPath());
        }

        static void SetAutostart(bool on)
        {
            string lnk = GetAutostartPath();
            string startupDir = Environment.GetFolderPath(Environment.SpecialFolder.Startup);
            if (on)
            {
                string exe = Path.Combine(Dir, "BluetoothKeepAlive.exe");
                var sh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
                dynamic shortcut = sh.GetType().InvokeMember("CreateShortcut", System.Reflection.BindingFlags.InvokeMethod, null, sh, new object[] { lnk });
                shortcut.TargetPath = exe;
                shortcut.WorkingDirectory = Dir;
                shortcut.IconLocation = exe;
                shortcut.Description = "BluetoothKeepAlive - holder Bluetooth-headset forbundet";
                shortcut.Save();
            }
            else
            {
                try { File.Delete(lnk); } catch { }
                try { File.Delete(Path.Combine(startupDir, "BluetoothKeepAlive.vbs")); } catch { }
            }
        }

        [STAThread]
        static byte[] BuildSilenceWav()
        {
            // 1 sample stilhed (48 bytes) - genereres i hukommelsen
            using (var ms = new MemoryStream())
            using (var w = new BinaryWriter(ms))
            {
                w.Write(System.Text.Encoding.ASCII.GetBytes("RIFF"));
                w.Write(36 + 4);
                w.Write(System.Text.Encoding.ASCII.GetBytes("WAVEfmt "));
                w.Write(16);
                w.Write((short)1);
                w.Write((short)2);
                w.Write(44100);
                w.Write(44100 * 2 * 2);
                w.Write((short)4);
                w.Write((short)16);
                w.Write(System.Text.Encoding.ASCII.GetBytes("data"));
                w.Write(4);
                w.Write(new byte[4]);
                w.Flush();
                return ms.ToArray();
            }
        }

        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            _player = new SoundPlayer(new MemoryStream(BuildSilenceWav()));
            _player.PlayLooping();

            _notify = new NotifyIcon();
            _notify.Icon = new Icon(typeof(Program).Assembly.GetManifestResourceStream("BluetoothKeepAlive.bt.ico"));
            _notify.Text = "BluetoothKeepAlive - holder headset forbundet";
            _notify.Visible = true;

            _menu = new ContextMenuStrip();
            _miStatus = new ToolStripMenuItem("Status: kører");
            _miStatus.Enabled = false;
            _miEnabled = new ToolStripMenuItem("Aktiveret");
            _miEnabled.CheckOnClick = true;
            _miEnabled.Checked = true;
            _miAuto = new ToolStripMenuItem("Start automatisk");
            _miAuto.CheckOnClick = true;
            _miAuto.Checked = TestAutostart();
            _miPref = new ToolStripMenuItem("Foretræk enhed");
            _miPref.DropDownOpening += (s, e) => RebuildPreferredMenu();
            var miLog = new ToolStripMenuItem("Åbn log");
            var miFolder = new ToolStripMenuItem("Åbn mappe");
            var miQuit = new ToolStripMenuItem("Afslut");

            _menu.Items.Add(_miStatus);
            _menu.Items.Add(_miEnabled);
            _menu.Items.Add(_miAuto);
            _menu.Items.Add(_miPref);
            _menu.Items.Add(miLog);
            _menu.Items.Add(miFolder);
            _menu.Items.Add(new ToolStripSeparator());
            _menu.Items.Add(miQuit);
            _notify.ContextMenuStrip = _menu;

            miLog.Click += (s, e) => Process.Start("notepad.exe", "\"" + LogFile + "\"");
            miFolder.Click += (s, e) => Process.Start("explorer.exe", "\"" + Dir + "\"");
            _miEnabled.Click += (s, e) =>
            {
                if (_miEnabled.Checked)
                {
                    _player.PlayLooping();
                    WriteLog("Aktiveret: stille lydstrøm startet.");
                }
                else
                {
                    _player.Stop();
                    WriteLog("Deaktiveret: stille lydstrøm stoppet (headset kan koble fra ved stilhed).");
                }
            };
            _miAuto.Click += (s, e) =>
            {
                SetAutostart(_miAuto.Checked);
                WriteLog(_miAuto.Checked ? "Autostart slået til (genvej i Startup-mappen)." : "Autostart slået fra (genvej fjernet).");
            };
            miQuit.Click += (s, e) =>
            {
                _player.Stop();
                _notify.Visible = false;
                WriteLog("Afsluttet af bruger (tray-menu).");
                Application.Exit();
            };

            _heartbeatTimer = new System.Windows.Forms.Timer();
            _heartbeatTimer.Interval = 3600000;
            _heartbeatTimer.Tick += (s, e) =>
            {
                var up = DateTime.Now - StartTime;
                _miStatus.Text = "Status: kører - oppetid " + up.ToString(@"hh\:mm\:ss");
                WriteLog("Heartbeat: kører, oppetid " + up);
            };
            _heartbeatTimer.Start();

            // Øjeblikkelig registrering af enhedsændringer (ingen polling)
            try
            {
                _enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                _notificationClient = new DeviceNotificationClient(() =>
                {
                    // Kør på UI-tråden via BeginInvoke for at undgå COM-trådproblemer
                    if (_notify != null)
                    {
                        // Simpel: kald direkte (Apply er trådsikker nok til registry/PowerShell)
                        // Første opstart: aktiver autostart én gang (markeres i registry, så den ikke gør det igen)
            try
            {
                using (var rk = Registry.CurrentUser.OpenSubKey(@"Software\BluetoothKeepAlive", true))
                {
                    if (rk == null || rk.GetValue("AutostartInitialized") == null)
                    {
                        SetAutostart(true);
                        _miAuto.Checked = true;
                        using (var create = Registry.CurrentUser.CreateSubKey(@"Software\BluetoothKeepAlive"))
                        {
                            create.SetValue("AutostartInitialized", 1, RegistryValueKind.DWord);
                        }
                        WriteLog("Første opstart: autostart aktiveret.");
                    }
                }
            }
            catch (Exception ex) { WriteLog("Første-opstart tjek fejlede: " + ex.Message); }

            ApplyPreferredPriority();
                    }
                });
                _enumerator.RegisterEndpointNotificationCallback(Marshal.GetComInterfaceForObject(_notificationClient, typeof(IMMNotificationClient)));
            }
            catch (Exception ex)
            {
                WriteLog("Kunne ikke registrere enhedsændringer: " + ex.Message);
            }

            // Første opstart: aktiver autostart én gang (markeres i registry, så den ikke gør det igen)
            try
            {
                using (var rk = Registry.CurrentUser.OpenSubKey(@"Software\BluetoothKeepAlive", true))
                {
                    if (rk == null || rk.GetValue("AutostartInitialized") == null)
                    {
                        SetAutostart(true);
                        _miAuto.Checked = true;
                        using (var create = Registry.CurrentUser.CreateSubKey(@"Software\BluetoothKeepAlive"))
                        {
                            create.SetValue("AutostartInitialized", 1, RegistryValueKind.DWord);
                        }
                        WriteLog("Første opstart: autostart aktiveret.");
                    }
                }
            }
            catch (Exception ex) { WriteLog("Første-opstart tjek fejlede: " + ex.Message); }

            ApplyPreferredPriority();
            WriteLog("Startet (tray). Holder stille lydstrøm åben.");
            Application.Run();
        }
    }

    // Gemmer label pr. menuitem (ToolStripMenuItem har ingen ekstra property)
    static class MenuLabelStore
    {
        public static readonly Dictionary<ToolStripMenuItem, string> Labels = new Dictionary<ToolStripMenuItem, string>();
    }
}
