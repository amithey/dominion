using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Runtime.Serialization;
using System.Threading;

namespace Dominion.Update
{
    public enum Stage { Comparing, Copying, Downloading, Checking, Finishing }

    public class Progress
    {
        public Stage Stage;
        public long Done, Total;            // bytes of this stage
    }

    /// The game stands open, so its file cannot be replaced.
    public class GameOpenException : IOException { public GameOpenException(Exception e) : base("DOMINION is open. Close the game and try again.", e) { } }

    /// installed.json: what the launcher last put in the folder.
    [DataContract]
    public class Installed
    {
        [DataContract]
        public class File { [DataMember] public string path; [DataMember] public string sha256; [DataMember] public long size; [DataMember] public long time; }
        [DataMember] public string tag;
        [DataMember] public string version;
        [DataMember] public List<File> files = new List<File>();
    }

    /// What one update takes.
    public class Plan
    {
        public PatchIndex Index;
        public List<FileEntry> Files = new List<FileEntry>();                    // those that differ
        internal Dictionary<PieceId, Place> Have = new Dictionary<PieceId, Place>();
        public long Download;                                                    // bytes to fetch, packed
        public long Write;
        internal struct Place { public string File; public long At; }
    }

    /// Brings a folder to a version. The files in the folder are cut into pieces as the new version was; pieces that are already
    /// here are copied, the others are fetched from update.pack. The new files are put together beside the old ones and take their
    /// place only when every byte is right, so a cut line or a power failure never breaks the game that is installed.
    public class Updater
    {
        const long Gap = 96 << 10;          // two pieces this near are fetched in one go, with what lies between
        const long Most = 4 << 20;          // of one request
        const int Lines = 6;                // requests at the same time

        public readonly string Folder;
        readonly ISource _source;
        public Action<Progress> Report = p => { };
        public int Tries = 6;
        public int Pause = 1000;            // before the second try of a request; doubles each time

        string Work { get { return Path.Combine(Folder, ".update"); } }
        string StateFile { get { return Path.Combine(Folder, "installed.json"); } }

        public Updater(string folder, ISource source) { Folder = folder; _source = source; }

        string Full(string path) { return Path.Combine(Folder, path.Replace('/', Path.DirectorySeparatorChar)); }

        // ------------------------------------------------------------ what is installed
        public Installed State()
        {
            try { return Json.Read<Installed>(File.ReadAllBytes(StateFile)); } catch (Exception) { return null; }
        }

        /// True when the file is the one the launcher put there, untouched since (its size and time say so; nothing is read).
        bool Untouched(Installed s, FileEntry e)
        {
            var k = s == null ? null : s.files.FirstOrDefault(f => f.path == e.Path);
            var i = new FileInfo(Full(e.Path));
            return k != null && i.Exists && k.sha256 == e.Sha256 && k.size == i.Length && k.time == i.LastWriteTimeUtc.Ticks;
        }

        /// The tag this folder stands at according to the launcher, or null when something else has written the game since.
        public string InstalledTag(string mainFile)
        {
            var s = State();
            var k = s == null ? null : s.files.FirstOrDefault(f => f.path == mainFile);
            var i = new FileInfo(Full(mainFile));
            return k != null && i.Exists && k.size == i.Length && k.time == i.LastWriteTimeUtc.Ticks ? s.tag : null;
        }

        // ------------------------------------------------------------ planning
        /// `thorough` reads every file rather than trust size and time. `more` are other files that may hold pieces (an older install).
        public Plan Prepare(Release r, bool thorough, IEnumerable<string> more, CancellationToken stop)
        {
            var info = Json.Read<UpdateInfo>(_source.Get(r, "update.json", stop));
            if (info.Format != UpdateInfo.KnownFormat) throw new InvalidDataException("This update needs a newer launcher.");
            var data = _source.Get(r, "update.index", stop);
            using (var sha = Sha.New()) if (Sha.Hex(sha.ComputeHash(data)) != info.IndexSha256) throw new IOException("The list of the update arrived damaged. Try again.");
            var plan = new Plan { Index = PatchIndex.Load(data) };

            var state = State();
            foreach (var e in plan.Index.Files)
            {
                if (!thorough && Untouched(state, e)) continue;
                var i = new FileInfo(Full(e.Path));
                // A small file, or a check: compare it whole. The game itself is cut below anyway.
                if (i.Exists && i.Length == e.Size && Sha.OfFile(i.FullName, null, stop) == e.Sha256) continue;
                plan.Files.Add(e);
                plan.Write += e.Size;
            }
            if (plan.Files.Count == 0) return plan;

            var here = plan.Files.Select(e => Full(e.Path)).Concat(more ?? new string[0]).Where(File.Exists).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
            var need = new HashSet<PieceId>(plan.Files.SelectMany(e => e.Pieces).Select(p => p.Id));
            long total = here.Sum(f => new FileInfo(f).Length), done = 0;
            foreach (var f in here)
                using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 16, FileOptions.SequentialScan))
                {
                    long told = 0;
                    Cutter.Cut(s, (id, b, at, n, off) =>
                    {
                        if (need.Contains(id) && !plan.Have.ContainsKey(id)) plan.Have[id] = new Plan.Place { File = f, At = off };
                        done += n;
                        if (done - told > 8 << 20) { told = done; Report(new Progress { Stage = Stage.Comparing, Done = done, Total = total }); }
                    }, stop);
                }
            var begun = new HashSet<PieceId>();
            plan.Download = Ranges(Missing(plan.Files, id => plan.Have.ContainsKey(id) || begun.Contains(id))).Sum(x => x.Bytes);
            return plan;
        }

        // ------------------------------------------------------------ doing it
        class Hole { public FileStream File; public long At; }
        class Wanted { public Piece Piece; public bool Done; }
        class Range { public long From, Bytes; public List<Wanted> Pieces = new List<Wanted>(); }

        static List<Wanted> Missing(IEnumerable<FileEntry> files, Func<PieceId, bool> have)
        {
            var seen = new HashSet<PieceId>();
            var o = new List<Wanted>();
            foreach (var p in files.SelectMany(e => e.Pieces)) if (!have(p.Id) && seen.Add(p.Id)) o.Add(new Wanted { Piece = p });
            return o;
        }

        static List<Range> Ranges(List<Wanted> missing)
        {
            var o = new List<Range>();
            Range now = null;
            foreach (var w in missing.OrderBy(m => m.Piece.At))
            {
                long end = w.Piece.At + w.Piece.Packed;
                if (now == null || w.Piece.At - (now.From + now.Bytes) > Gap || end - now.From > Most) o.Add(now = new Range { From = w.Piece.At });
                now.Bytes = end - now.From;
                now.Pieces.Add(w);
            }
            return o;
        }

        public void Install(Release r, Plan plan, CancellationToken stop)
        {
            Directory.CreateDirectory(Folder);
            if (plan.Files.Count > 0)
            {
                Directory.CreateDirectory(Work);
                try { new DirectoryInfo(Work).Attributes |= FileAttributes.Hidden; } catch (IOException) { }
                CheckSpace(plan);
                for (int again = 0; ; again++)
                {
                    Assemble(r, plan, stop);
                    var wrong = Verify(plan, stop);
                    if (wrong.Count == 0) break;
                    // A disk that lied, or a file that changed under the copy: next time every piece is read again and only the bad ones fetched.
                    if (again > 0) throw new IOException("The new files are not right (" + string.Join(", ", wrong) + "). The game you had is untouched. Try again.");
                    plan.Have.Clear();
                }
                stop.ThrowIfCancellationRequested();
                Report(new Progress { Stage = Stage.Finishing });
                Swap(plan);
            }
            var s = new Installed { tag = r.Tag, version = r.Version };
            foreach (var e in plan.Index.Files)
            {
                var i = new FileInfo(Full(e.Path));
                s.files.Add(new Installed.File { path = e.Path, sha256 = e.Sha256, size = i.Length, time = i.LastWriteTimeUtc.Ticks });
            }
            File.WriteAllBytes(StateFile, Json.Write(s));
            Clean();
        }

        /// Throws away what an unfinished update left.
        public void Clean() { try { if (Directory.Exists(Work)) Directory.Delete(Work, true); } catch (IOException) { } catch (UnauthorizedAccessException) { } }

        string Part(FileEntry e) { return Path.Combine(Work, e.Path.Replace('/', '~') + ".part"); }

        void CheckSpace(Plan plan)
        {
            long need = plan.Files.Sum(e => e.Size - (File.Exists(Part(e)) ? new FileInfo(Part(e)).Length : 0)) + (64 << 20), free;
            try { free = new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Folder))).AvailableFreeSpace; } catch (ArgumentException) { return; }
            if (free < need) throw new IOException(string.Format("Not enough room on the disk: {0} are needed and {1} are free.", Words.Size(need), Words.Size(free)));
        }

        void Assemble(Release r, Plan plan, CancellationToken stop)
        {
            var open = new List<FileStream>();
            var from = new Dictionary<string, FileStream>();
            var done = new HashSet<PieceId>();
            var holes = new Dictionary<PieceId, List<Hole>>();
            try
            {
                long total = plan.Files.Sum(e => e.Size), at = 0, told = 0;
                foreach (var e in plan.Files)
                {
                    string part = Part(e);
                    bool resumed = File.Exists(part) && new FileInfo(part).Length == e.Size;
                    var f = new FileStream(part, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.Read, 1 << 16);
                    open.Add(f);
                    f.SetLength(e.Size);
                    long pos = 0;
                    var buf = new byte[Cutter.Max];
                    foreach (var p in e.Pieces)
                    {
                        stop.ThrowIfCancellationRequested();
                        bool good = false;
                        if (resumed) { f.Position = pos; good = Fill(f, buf, p.Length) && PieceId.Of(buf, 0, p.Length).Equals(p.Id); }
                        Plan.Place place;
                        if (!good && plan.Have.TryGetValue(p.Id, out place))
                        {
                            FileStream s;
                            if (!from.TryGetValue(place.File, out s))
                                from[place.File] = s = new FileStream(place.File, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 16);
                            if (s.Position != place.At) s.Position = place.At;
                            if (Fill(s, buf, p.Length)) { f.Position = pos; f.Write(buf, 0, p.Length); good = true; }
                        }
                        if (!good)
                        {
                            List<Hole> l;
                            if (!holes.TryGetValue(p.Id, out l)) holes[p.Id] = l = new List<Hole>();
                            l.Add(new Hole { File = f, At = pos });
                        }
                        pos += p.Length;
                        at += p.Length;
                        if (at - told > 8 << 20) { told = at; Report(new Progress { Stage = Stage.Copying, Done = at, Total = total }); }
                    }
                }
                var ranges = Ranges(Missing(plan.Files, id => !holes.ContainsKey(id)));
                if (ranges.Count > 0) Fetch(r, ranges, holes, stop);
                foreach (var f in open) f.Flush(true);
            }
            finally { foreach (var f in open) f.Dispose(); foreach (var f in from.Values) f.Dispose(); }
        }

        static bool Fill(Stream s, byte[] b, int n)
        {
            int at = 0, k;
            while (at < n && (k = s.Read(b, at, n - at)) > 0) at += k;
            return at == n;
        }

        void Fetch(Release r, List<Range> ranges, Dictionary<PieceId, List<Hole>> holes, CancellationToken stop)
        {
            long total = ranges.Sum(x => x.Bytes), got = 0;
            Report(new Progress { Stage = Stage.Downloading, Done = 0, Total = total });
            Exception failed = null;
            int next = -1;
            var gate = new object();
            using (var any = CancellationTokenSource.CreateLinkedTokenSource(stop))
            {
                ThreadStart work = () =>
                {
                    try
                    {
                        int i;
                        while ((i = Interlocked.Increment(ref next)) < ranges.Count) One(r, ranges[i], holes, gate, n => { Interlocked.Add(ref got, n); Report(new Progress { Stage = Stage.Downloading, Done = Interlocked.Read(ref got), Total = total }); }, any.Token);
                    }
                    catch (Exception e) { lock (gate) if (failed == null) failed = e; any.Cancel(); }
                };
                var lines = Enumerable.Range(0, Math.Min(Lines, ranges.Count)).Select(_ => new Thread(work) { IsBackground = true }).ToList();
                lines.ForEach(l => l.Start());
                lines.ForEach(l => l.Join());
            }
            stop.ThrowIfCancellationRequested();
            if (failed != null) throw failed is IOException || failed is WebException ? new IOException("The download stopped: " + failed.Message + " What has arrived is kept.", failed) : failed;
        }

        void One(Release r, Range x, Dictionary<PieceId, List<Hole>> holes, object gate, Action<long> arrived, CancellationToken stop)
        {
            for (int again = 0; ; again++)
            {
                long counted = 0;
                int before = x.Pieces.Count(p => p.Done);
                try
                {
                    var left = x.Pieces.Where(p => !p.Done).ToList();
                    if (left.Count == 0) return;
                    long at = left[0].Piece.At, end = x.From + x.Bytes;
                    var packed = new byte[Cutter.Max];
                    var plain = new byte[Cutter.Max];
                    using (var s = _source.Open(r, "update.pack", at, end - at, stop))
                        foreach (var w in left)
                        {
                            var p = w.Piece;
                            while (at < p.At)
                            {
                                int skip = (int)Math.Min(packed.Length, p.At - at);
                                if (!Fill(s, packed, skip)) throw new IOException("The connection was cut.");
                                at += skip;
                                arrived(skip); counted += skip;
                            }
                            stop.ThrowIfCancellationRequested();
                            if (!Fill(s, packed, p.Packed)) throw new IOException("The connection was cut.");
                            at += p.Packed;
                            var data = packed;
                            if (p.Packed < p.Length)
                            {
                                try { using (var z = new DeflateStream(new MemoryStream(packed, 0, p.Packed), CompressionMode.Decompress)) if (!Fill(z, plain, p.Length)) throw new InvalidDataException(); }
                                catch (InvalidDataException) { throw new IOException("A piece arrived damaged."); }
                                data = plain;
                            }
                            if (!PieceId.Of(data, 0, p.Length).Equals(p.Id)) throw new IOException("A piece arrived damaged.");
                            foreach (var h in holes[p.Id])
                                lock (h.File) { h.File.Position = h.At; h.File.Write(data, 0, p.Length); }
                            w.Done = true;
                            arrived(p.Packed); counted = 0;
                        }
                    return;
                }
                catch (Exception e)
                {
                    if (stop.IsCancellationRequested) throw new OperationCanceledException();
                    if (!(e is IOException || e is WebException) || e.HResult == unchecked((int)0x80070070)) throw;   // the last: the disk is full
                    arrived(-counted);
                    if (x.Pieces.Count(p => p.Done) > before) again = 0;      // it moves: a line that is only slow is not given up
                    if (again + 1 >= Tries) throw;
                    if (stop.WaitHandle.WaitOne(Pause << Math.Min(again, 4))) throw new OperationCanceledException();
                }
            }
        }

        List<string> Verify(Plan plan, CancellationToken stop)
        {
            long total = plan.Files.Sum(e => e.Size), done = 0, told = 0;
            var wrong = new List<string>();
            foreach (var e in plan.Files)
                if (Sha.OfFile(Part(e), n => { done += n; if (done - told > 16 << 20) { told = done; Report(new Progress { Stage = Stage.Checking, Done = done, Total = total }); } }, stop) != e.Sha256)
                    wrong.Add(e.Path);
            return wrong;
        }

        /// All the files change places, or none of them.
        void Swap(Plan plan)
        {
            string old = Path.Combine(Work, "old");
            if (Directory.Exists(old)) Directory.Delete(old, true);
            Directory.CreateDirectory(old);
            var moved = new List<KeyValuePair<string, string>>();   // from, to
            Action<string, string> move = (a, b) => { File.Move(a, b); moved.Add(new KeyValuePair<string, string>(a, b)); };
            try
            {
                foreach (var e in plan.Files)
                {
                    string to = Full(e.Path);
                    Directory.CreateDirectory(Path.GetDirectoryName(to));
                    if (File.Exists(to))
                    {
                        // Windows lets a running program be renamed, which would leave it playing from a file about to be deleted.
                        try { using (new FileStream(to, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) { } }
                        catch (IOException x) { throw new GameOpenException(x); }
                        move(to, Path.Combine(old, e.Path.Replace('/', '~')));
                    }
                    move(Part(e), to);
                }
            }
            catch (Exception)
            {
                for (int i = moved.Count - 1; i >= 0; i--) File.Move(moved[i].Value, moved[i].Key);
                throw;
            }
        }
    }

    public static class Words
    {
        public static string Size(long b)
        {
            if (b >= 1000000000) return (b / 1e9).ToString("0.00", System.Globalization.CultureInfo.InvariantCulture) + " GB";
            if (b >= 1000000) return (b / 1e6).ToString(b >= 100000000 ? "0" : "0.0", System.Globalization.CultureInfo.InvariantCulture) + " MB";
            return Math.Max(1, b / 1000) + " KB";
        }

        public static string Time(double seconds)
        {
            if (seconds < 60) return Math.Max(1, (int)seconds) + " s";
            if (seconds < 3600) return (int)Math.Ceiling(seconds / 60) + " min";
            return (int)(seconds / 3600) + " h " + (int)(seconds % 3600 / 60) + " min";
        }
    }
}
