using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;

namespace Dominion.Update
{
    /// Makes the update files of a version, and checks the update engine.
    ///   dominion-pack make <out> <version> <label> <commit> <launcher.exe> <launcher version> <name in the game's folder>=<file> ...
    ///   dominion-pack compare <update folder> <old game file>      how much a player who has the old file downloads
    ///   dominion-pack test                                          the checks (no network)
    static class Pack
    {
        static int Main(string[] a)
        {
            try
            {
                if (a.Length > 7 && a[0] == "make") { Make(a[1], a[2], a[3], a[4], a[5], a[6], a.Skip(7).Select(x => x.Split(new[] { '=' }, 2)).ToList()); return 0; }
                if (a.Length == 3 && a[0] == "compare") { Compare(a[1], a[2]); return 0; }
                if (a.Length == 1 && a[0] == "test") return Checks.Run();
            }
            catch (Exception e) { Console.Error.WriteLine(e); return 1; }
            Console.Error.WriteLine("usage: dominion-pack make|compare|test (see Pack.cs)");
            return 2;
        }

        public static void Make(string dir, string version, string label, string commit, string launcher, string launcherVersion, List<string[]> files)
        {
            Directory.CreateDirectory(dir);
            var index = new PatchIndex();
            var known = new Dictionary<PieceId, Piece>();
            long at = 0;
            using (var pack = File.Create(Path.Combine(dir, "update.pack")))
                foreach (var f in files)
                {
                    var e = new FileEntry { Path = f[0], Size = new FileInfo(f[1]).Length, Sha256 = Sha.OfFile(f[1]) };
                    var pieces = new List<Piece>();
                    var wait = new List<KeyValuePair<PieceId, byte[]>>();
                    Action flush = () =>
                    {
                        var packed = new byte[wait.Count][];
                        Parallel.For(0, wait.Count, i =>
                        {
                            if (known.ContainsKey(wait[i].Key)) return;
                            using (var m = new MemoryStream())
                            {
                                using (var z = new DeflateStream(m, CompressionLevel.SmallestSize, true)) z.Write(wait[i].Value, 0, wait[i].Value.Length);
                                packed[i] = m.Length < wait[i].Value.Length ? m.ToArray() : wait[i].Value;
                            }
                        });
                        for (int i = 0; i < wait.Count; i++)
                        {
                            Piece p;
                            if (!known.TryGetValue(wait[i].Key, out p))
                            {
                                p = new Piece { Id = wait[i].Key, Length = wait[i].Value.Length, Packed = packed[i].Length, At = at };
                                pack.Write(packed[i], 0, packed[i].Length);
                                at += packed[i].Length;
                                known[p.Id] = p;
                            }
                            pieces.Add(p);
                        }
                        wait.Clear();
                    };
                    using (var s = File.OpenRead(f[1]))
                        Cutter.Cut(s, (id, b, from, n, off) =>
                        {
                            var c = new byte[n];
                            Buffer.BlockCopy(b, from, c, 0, n);
                            wait.Add(new KeyValuePair<PieceId, byte[]>(id, c));
                            if (wait.Count == 4096) flush();
                        });
                    flush();
                    e.Pieces = pieces.ToArray();
                    index.Files.Add(e);
                }
            string list = Path.Combine(dir, "update.index");
            index.Save(list);
            var info = new UpdateInfo
            {
                Format = UpdateInfo.KnownFormat, Version = version, Label = label, Commit = commit,
                Size = index.Files.Sum(e => e.Size), PackSize = at, IndexSha256 = Sha.OfFile(list),
                Launcher = new LauncherInfo { Version = launcherVersion, Sha256 = Sha.OfFile(launcher), Size = new FileInfo(launcher).Length }
            };
            File.WriteAllBytes(Path.Combine(dir, "update.json"), Json.Write(info));
            if (at >= 2147483648L) throw new Exception("update.pack is over 2 GB, more than GitHub takes in one file.");
            Console.WriteLine("Update files of {0}: {1} pieces, pack {2}, list {3}", version, known.Count, Words.Size(at), Words.Size(new FileInfo(list).Length));
        }

        static void Compare(string update, string old)
        {
            string dir = Path.Combine(Path.GetTempPath(), "dominion-compare-" + Guid.NewGuid().ToString("N"));
            try
            {
                Directory.CreateDirectory(dir);
                var src = new FolderSource(Path.GetDirectoryName(Path.GetFullPath(update)));
                var r = src.Releases().First(x => x.Tag == Path.GetFileName(Path.GetFullPath(update)));
                var plan = new Updater(dir, src).Prepare(r, true, new[] { old }, CancellationToken.None);
                Console.WriteLine("DOWNLOAD {0} of {1}", Words.Size(plan.Download), Words.Size(plan.Write));
            }
            finally { Directory.Delete(dir, true); }
        }
    }
}
