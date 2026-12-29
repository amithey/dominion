using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows;

namespace Dominion.Update
{
    /// DOMINION-Launcher.exe                     the window
    ///   --source <folder>                       versions from a folder instead of GitHub (to try a build)
    ///   --dir <folder>                          the game's folder
    ///   --do update|check|repair --log <file>   without a window, for the checks on GitHub; the exit code tells
    ///   --shot <file.png> --state <name>        a picture of the window in a made-up state
    static class Program
    {
        [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int how);

        [STAThread]
        static int Main(string[] args)
        {
            var o = new Dictionary<string, string>();
            for (int i = 0; i < args.Length; i++)
                if (args[i].StartsWith("--")) o[args[i].Substring(2)] = i + 1 < args.Length && !args[i + 1].StartsWith("--") ? args[++i] : "";
            string dir, folder, act, shot, state;
            o.TryGetValue("dir", out dir);
            var home = new Home(dir);
            ISource source = o.TryGetValue("source", out folder) ? (ISource)new FolderSource(folder) : new GitHubSource(home.Data);
            if (o.TryGetValue("do", out act)) return Headless(home, source, act, o.ContainsKey("log") ? o["log"] : null);
            if (o.TryGetValue("shot", out shot))
            {
                o.TryGetValue("state", out state);
                return MainWindow.Shot(home, shot, state ?? "ready");
            }

            using (var one = new Mutex(false, "Local\\DOMINION-Launcher"))
            {
                bool mine;
                try { mine = one.WaitOne(o.ContainsKey("renewed") ? 15000 : 0); } catch (AbandonedMutexException) { mine = true; }
                if (!mine)
                {
                    foreach (var p in Process.GetProcessesByName(Process.GetCurrentProcess().ProcessName))
                        if (p.Id != Process.GetCurrentProcess().Id && p.MainWindowHandle != IntPtr.Zero) { ShowWindow(p.MainWindowHandle, 9); SetForegroundWindow(p.MainWindowHandle); }
                    return 0;
                }
                try { File.Delete(Home.Self + ".old"); } catch (Exception) { }
                AppDomain.CurrentDomain.UnhandledException += (s, e) => home.Log("CRASH " + e.ExceptionObject);
                var app = new Application();
                app.Run(new MainWindow(home, source, args, o.ContainsKey("renewed")));
                one.ReleaseMutex();
            }
            return 0;
        }

        static int Headless(Home home, ISource source, string act, string log)
        {
            Action<string> say = t => { home.Log(t); if (log != null) File.AppendAllText(log, t + Environment.NewLine); };
            try
            {
                var u = new Updater(home.Folder, source);
                var r = SourceTools.Newest(source.Releases(), home.Settings.tests);
                if (r == null) { say("NO_VERSION"); return 3; }
                var clock = Stopwatch.StartNew();
                var plan = u.Prepare(r, act == "repair", home.Older, CancellationToken.None);
                say(string.Format("PLAN {0}: {1} files, download {2}, game now {3}", r.Tag, plan.Files.Count, Words.Size(plan.Download), home.GameVersion() ?? "none"));
                if (act == "check") return 0;
                u.Install(r, plan, CancellationToken.None);
                say(string.Format("DONE {0} in {1:0.0} s", home.GameVersion(), clock.Elapsed.TotalSeconds));
                return 0;
            }
            catch (Exception e) { say("FAILED " + e); return 1; }
        }
    }
}
