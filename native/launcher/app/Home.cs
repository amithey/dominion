using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Serialization;
using Microsoft.Win32;

namespace Dominion.Update
{
    [DataContract]
    public class Settings
    {
        [DataMember] public bool updateByItself = true;
        [DataMember] public bool stayOpen;
        [DataMember] public bool tests;
        [OnDeserializing] void Default(StreamingContext c) { updateByItself = true; }
    }

    /// Where things are on this computer, and the game as a program.
    public class Home
    {
        public const string Game = "DOMINION.exe";
        const string Uninstall = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\{6F1C2A7E-4B3D-4E8A-9C21-D0A1B2C3E4F5}_is1"; // the AppId in dominion.iss

        public readonly string Folder;              // of the game
        public readonly string Data;                // of the launcher: settings, log, the list of versions
        public Settings Settings;
        public readonly List<string> Older = new List<string>();        // other installs, whose pieces can be used

        public static string Self { get { return Assembly.GetExecutingAssembly().Location; } }
        public static string Version { get { return Assembly.GetExecutingAssembly().GetName().Version.ToString(3); } }
        public string Exe { get { return Path.Combine(Folder, Game); } }

        public Home(string folder)
        {
            string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            Data = folder == null ? Path.Combine(local, "DOMINION Launcher") : Path.Combine(folder, ".launcher");
            Directory.CreateDirectory(Data);
            string mine = Path.Combine(local, "Programs", "DOMINION");
            if (folder == null)
            {
                string beside = Path.GetDirectoryName(Self), installed = InstalledAt();
                // Installed beside the game: that folder. Started from Downloads or a USB stick: the folder the installer used, or the usual one.
                bool belongs = File.Exists(Path.Combine(beside, "unins000.exe")) || File.Exists(Path.Combine(beside, Game));
                folder = belongs ? beside : installed ?? mine;
                if (!Writable(folder)) { Older.Add(Path.Combine(folder, Game)); folder = mine; }     // installed for all users
                if (installed != null) Older.Add(Path.Combine(installed, Game));
            }
            Folder = Path.GetFullPath(folder);
            try { Settings = Json.Read<Settings>(File.ReadAllBytes(Path.Combine(Data, "settings.json"))); } catch (Exception) { Settings = new Settings(); }
        }

        public void Save() { try { File.WriteAllBytes(Path.Combine(Data, "settings.json"), Json.Write(Settings)); } catch (IOException e) { Log(e.Message); } }

        static string InstalledAt()
        {
            foreach (var root in new[] { Registry.CurrentUser, Registry.LocalMachine })
                using (var k = root.OpenSubKey(Uninstall))
                {
                    var d = k == null ? null : k.GetValue("InstallLocation") as string;
                    if (!string.IsNullOrEmpty(d) && Directory.Exists(d)) return d;
                }
            return null;
        }

        /// "Apps" in Windows shows the version that is really there.
        public void TellWindows(string version)
        {
            try
            {
                using (var k = Registry.CurrentUser.OpenSubKey(Uninstall, true))
                    if (k != null && string.Equals((k.GetValue("InstallLocation") as string ?? "").TrimEnd('\\'), Folder.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))
                        k.SetValue("DisplayVersion", version);
            }
            catch (Exception e) { Log(e.Message); }
        }

        static bool Writable(string folder)
        {
            try
            {
                Directory.CreateDirectory(folder);
                string f = Path.Combine(folder, ".write" + Process.GetCurrentProcess().Id);
                using (new FileStream(f, FileMode.Create, FileAccess.Write, FileShare.None, 1, FileOptions.DeleteOnClose)) { }
                return true;
            }
            catch (UnauthorizedAccessException) { return false; }
            catch (IOException) { return false; }
        }

        /// "1.4.0" as the game's own file says, or null.
        public string GameVersion()
        {
            if (!File.Exists(Exe)) return null;
            var v = FileVersionInfo.GetVersionInfo(Exe);
            return v.FileMajorPart + "." + v.FileMinorPart + "." + v.FileBuildPart;
        }

        public Process Running()
        {
            foreach (var p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(Game)))
                try { if (string.Equals(p.MainModule.FileName, Exe, StringComparison.OrdinalIgnoreCase)) return p; } catch (Exception) { }
            return null;
        }

        public Process Play() { return Process.Start(new ProcessStartInfo(Exe) { WorkingDirectory = Folder, UseShellExecute = false }); }

        public void Log(string line)
        {
            try
            {
                string f = Path.Combine(Data, "launcher.log");
                if (File.Exists(f) && new FileInfo(f).Length > 1 << 20) File.Delete(f);
                File.AppendAllText(f, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ") + line + Environment.NewLine);
            }
            catch (IOException) { }
        }
    }
}
