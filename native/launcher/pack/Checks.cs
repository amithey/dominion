using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;

namespace Dominion.Update
{
    /// Checks of the update engine with made-up versions of a small game.
    static class Checks
    {
        static int _bad, _good;
        static string _dir;
        static void Is(bool ok, string what) { if (ok) _good++; else { _bad++; } Console.WriteLine((ok ? "  ok    " : "  FAIL  ") + what); }

        static byte[] Noise(int seed, int n) { var b = new byte[n]; new Random(seed).NextBytes(b); return b; }

        static void Version(string tag, byte[] game, string readme)
        {
            string d = Path.Combine(_dir, "in"); Directory.CreateDirectory(d);
            File.WriteAllBytes(Path.Combine(d, "g"), game);
            File.WriteAllText(Path.Combine(d, "r"), readme);
            File.WriteAllText(Path.Combine(d, "l"), "launcher");
            Pack.Make(Path.Combine(_dir, "src", tag), tag.TrimStart('v').Split('-')[0], "ALPHA", "abc", Path.Combine(d, "l"), "1.0.0",
                new List<string[]> { new[] { "DOMINION.exe", Path.Combine(d, "g") }, new[] { "licenses/a.txt", Path.Combine(d, "r") } });
        }

        class Cut : Stream
        {
            readonly Stream _s; int _left; readonly bool _spoil;
            public Cut(Stream s, int left, bool spoil) { _s = s; _left = left; _spoil = spoil; }
            public override int Read(byte[] b, int o, int c)
            {
                if (_left <= 0 && !_spoil) return 0;
                int n = _s.Read(b, o, _spoil ? c : Math.Min(c, _left));
                if (_spoil && _left > 0 && n > 0) { b[o] ^= 0x55; }
                _left -= n;
                return n;
            }
            public override bool CanRead => true; public override bool CanSeek => false; public override bool CanWrite => false;
            public override long Length => 0; public override long Position { get => 0; set { } }
            public override void Flush() { }
            public override long Seek(long o, SeekOrigin w) => 0;
            public override void SetLength(long v) { }
            public override void Write(byte[] b, int o, int c) { }
        }

        public static int Run()
        {
            _dir = Path.Combine(Path.GetTempPath(), "dominion-checks-" + Guid.NewGuid().ToString("N"));
            try { Body(); }
            catch (Exception e) { _bad++; Console.WriteLine(e); }
            finally { Directory.Delete(_dir, true); }
            Console.WriteLine("LAUNCHER_CHECKS {0}: {1} right, {2} wrong", _bad == 0 ? "PASS" : "FAIL", _good, _bad);
            return _bad == 0 ? 0 : 1;
        }

        static void Body()
        {
            Is(Versions.Compare("1.10.0", "1.9.9") > 0 && Versions.Compare("v1.4.0-alpha", "1.4.0.0") == 0 && Versions.Compare("1.3.0", "1.4.0") < 0, "versions are compared as numbers");

            // 40 MB; the second version has a bit more in the middle, one changed part, and a repeated part.
            var one = Noise(1, 40 << 20);
            Buffer.BlockCopy(one, 0, one, 30 << 20, 1 << 20);
            var two = one.Take(10 << 20).Concat(Noise(2, 300000)).Concat(one.Skip(10 << 20)).ToArray();
            Buffer.BlockCopy(Encoding.ASCII.GetBytes(new string('x', 200000)), 0, two, 25 << 20, 200000);
            Version("v1.0.0-alpha", one, "first");
            Version("v1.1.0-alpha", two, "second");
            Version("v1.2.0-test1", Noise(9, 1 << 20), "test");
            var src = new FolderSource(Path.Combine(_dir, "src"));
            var all = src.Releases();
            Is(SourceTools.Newest(all, false).Tag == "v1.1.0-alpha", "the newest version is offered, not the test version");
            Is(SourceTools.Newest(all, true).Tag == "v1.2.0-test1", "who asks for test versions gets the test version");
            Release a = all.First(r => r.Version == "1.0.0"), b = all.First(r => r.Version == "1.1.0");

            string home = Path.Combine(_dir, "game"), exe = Path.Combine(home, "DOMINION.exe");
            var go = CancellationToken.None;
            var u = new Updater(home, src) { Pause = 1 };
            var plan = u.Prepare(a, false, null, go);
            Is(plan.Download > 38 << 20 && plan.Download < 40 << 20, "the first install downloads it all, the repeated part once");
            u.Install(a, plan, go);
            Is(File.ReadAllBytes(exe).SequenceEqual(one) && File.ReadAllText(Path.Combine(home, "licenses", "a.txt")) == "first", "the first install is right");
            Is(u.InstalledTag("DOMINION.exe") == a.Tag && !Directory.Exists(Path.Combine(home, ".update")), "it is written down, and nothing is left over");
            Is(u.Prepare(a, false, null, go).Files.Count == 0, "nothing to do for the version that is installed");

            plan = u.Prepare(b, false, null, go);
            src.Sent = 0;
            Is(plan.Download < 700000, "the update downloads only what changed (" + Words.Size(plan.Download) + " of 40 MB)");
            u.Install(b, plan, go);
            Is(src.Sent == plan.Download, "and no more than it said");
            Is(File.ReadAllBytes(exe).SequenceEqual(two) && File.ReadAllText(Path.Combine(home, "licenses", "a.txt")) == "second", "the update is right");

            // Repair: bytes spoilt and a file deleted.
            using (var f = new FileStream(exe, FileMode.Open)) { f.Position = 5 << 20; f.Write(Noise(3, 1000), 0, 1000); }
            File.Delete(Path.Combine(home, "licenses", "a.txt"));
            plan = u.Prepare(b, true, null, go);
            Is(plan.Download < 200000 && plan.Files.Count == 2, "a check finds the spoilt and the missing file (" + Words.Size(plan.Download) + ")");
            u.Install(b, plan, go);
            Is(File.ReadAllBytes(exe).SequenceEqual(two) && File.Exists(Path.Combine(home, "licenses", "a.txt")), "and mends them");
            Is(u.Prepare(b, true, null, go).Files.Count == 0, "a check of a sound game finds nothing");

            // Back to the older version costs little as well.
            plan = u.Prepare(a, false, null, go);
            Is(plan.Download < 700000, "an older version is a small download too");

            // A line that breaks all the time, and one that spoils bytes.
            string h2 = Path.Combine(_dir, "game2");
            var u2 = new Updater(h2, src) { Pause = 1 };
            var luck = new Random(4);
            src.Trouble = (from, s) => { lock (luck) return luck.Next(3) > 0 ? new Cut(s, luck.Next(1 << 21), false) : luck.Next(4) == 0 ? new Cut(s, 1, true) : s; };
            long last = 0;
            u2.Report = p => { if (p.Stage == Stage.Downloading) last = Math.Max(last, p.Done); if (p.Done > p.Total) _bad++; };
            plan = u2.Prepare(a, false, null, go);
            u2.Install(a, plan, go);
            Is(File.ReadAllBytes(Path.Combine(h2, "DOMINION.exe")).SequenceEqual(one), "a line that breaks and spoils still gives the right game");
            Is(last == plan.Download, "and the progress ends at the whole");

            // Stopped half way, then started again: only the rest is downloaded.
            src.Trouble = null;
            string h3 = Path.Combine(_dir, "game3");
            var halt = new CancellationTokenSource();
            var u3 = new Updater(h3, src) { Report = p => { if (p.Stage == Stage.Downloading && p.Done > 20 << 20) halt.Cancel(); } };
            plan = u3.Prepare(a, false, null, go);
            bool stopped = false;
            try { u3.Install(a, plan, halt.Token); } catch (OperationCanceledException) { stopped = true; }
            Is(stopped && !File.Exists(Path.Combine(h3, "DOMINION.exe")), "a stopped download leaves no half game");
            src.Sent = 0;
            u3 = new Updater(h3, src);
            u3.Install(a, u3.Prepare(a, false, null, go), go);
            Is(src.Sent < 24 << 20, "going on fetches only the rest (" + Words.Size(src.Sent) + ")");
            Is(File.ReadAllBytes(Path.Combine(h3, "DOMINION.exe")).SequenceEqual(one), "and the game is right");

            // A server that is gone: the old game stays.
            src.Trouble = (from, s) => new Cut(s, 0, false);
            u3 = new Updater(h3, src) { Pause = 1 };
            src.Trouble = null; plan = u3.Prepare(b, false, null, go); src.Trouble = (from, s) => new Cut(s, 0, false);
            bool told = false;
            try { u3.Install(b, plan, go); } catch (IOException) { told = true; }
            Is(told && File.ReadAllBytes(Path.Combine(h3, "DOMINION.exe")).SequenceEqual(one), "without a server the update fails and the old game stays");
            src.Trouble = null;

            // The game is open.
            if (Path.DirectorySeparatorChar == '\\')
            {
                bool open = false;
                using (new FileStream(Path.Combine(h3, "DOMINION.exe"), FileMode.Open, FileAccess.Read, FileShare.Read))
                    try { u3.Install(b, u3.Prepare(b, false, null, go), go); } catch (GameOpenException) { open = true; }
                Is(open && File.ReadAllBytes(Path.Combine(h3, "DOMINION.exe")).SequenceEqual(one), "an open game is not replaced");
                src.Sent = 0;
                u3.Install(b, u3.Prepare(b, false, null, go), go);
                Is(src.Sent < 300000 && File.ReadAllBytes(Path.Combine(h3, "DOMINION.exe")).SequenceEqual(two), "once it is closed the update goes on with what it has");
            }

            // A game from an old installer, in another folder.
            string h4 = Path.Combine(_dir, "game4");
            var u4 = new Updater(h4, src);
            plan = u4.Prepare(b, false, new[] { Path.Combine(h2, "DOMINION.exe") }, go);
            Is(plan.Download < 700000, "an older install in another folder is used");

            var x = new PatchIndex();
            x.Files.Add(new FileEntry { Path = "../x.exe", Size = 0, Sha256 = "", Pieces = new Piece[0] });
            string evil = Path.Combine(_dir, "evil"); x.Save(evil);
            bool refused = false;
            try { PatchIndex.Load(File.ReadAllBytes(evil)); } catch (InvalidDataException) { refused = true; }
            Is(refused, "a list that names a file outside the folder is refused");

            var api = GitHubSource.Read(Encoding.UTF8.GetBytes("[{\"tag_name\":\"v1.5.0-alpha\",\"name\":\"DOMINION\",\"body\":\"n\",\"draft\":false,\"published_at\":\"2026-12-24T17:54:12Z\",\"assets\":[{\"name\":\"update.json\",\"browser_download_url\":\"u\"}]},{\"tag_name\":\"v9.0.0\",\"draft\":true,\"assets\":[]}]"));
            Is(api.Count == 1 && api[0].Version == "1.5.0" && !api[0].Updatable && api[0].Date.Year == 2026, "GitHub's list is read; drafts are left out");
        }
    }
}
