using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.Serialization;
using System.Threading;

namespace Dominion.Update
{
    /// A version that can be read about and, when it carries update files, installed.
    public class Release
    {
        public string Tag, Title, Notes;
        public DateTime Date;
        public bool Test;                                   // for those who ask for test versions
        public Dictionary<string, string> Files = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); // name -> where
        public string Version { get { return Tag.TrimStart('v').Split('-')[0]; } }
        public bool Updatable { get { return Files.ContainsKey("update.json") && Files.ContainsKey("update.index") && Files.ContainsKey("update.pack"); } }
    }

    public interface ISource
    {
        List<Release> Releases();
        /// Opens `count` bytes of a file from `from`; count < 0 = to the end.
        Stream Open(Release r, string file, long from, long count, CancellationToken stop);
    }

    public static class SourceTools
    {
        public static byte[] Get(this ISource s, Release r, string file, CancellationToken stop, int most = 64 << 20)
        {
            for (int again = 0; ; again++)
            {
                try
                {
                    using (var i = s.Open(r, file, 0, -1, stop))
                    using (var m = new MemoryStream())
                    {
                        var buf = new byte[1 << 16];
                        int n;
                        while ((n = i.Read(buf, 0, buf.Length)) > 0)
                        {
                            stop.ThrowIfCancellationRequested();
                            m.Write(buf, 0, n);
                            if (m.Length > most) throw new InvalidDataException(file + " is larger than it can be.");
                        }
                        return m.ToArray();
                    }
                }
                catch (Exception e)
                {
                    if (stop.IsCancellationRequested) throw new OperationCanceledException();
                    if (again >= 3 || !(e is WebException || e is IOException)) throw;
                    stop.WaitHandle.WaitOne(1000 << again);
                }
            }
        }

        /// The release to play: the newest that can be installed.
        public static Release Newest(IEnumerable<Release> all, bool tests)
        {
            return all.Where(r => r.Updatable && (tests || !r.Test)).OrderByDescending(r => r, new ByAge()).FirstOrDefault();
        }

        class ByAge : IComparer<Release>
        {
            public int Compare(Release a, Release b)
            {
                int c = Versions.Compare(a.Version, b.Version);
                if (c != 0) return c;
                if (a.Test != b.Test) return a.Test ? -1 : 1;     // 1.5.0 itself comes after its tests
                return a.Date.CompareTo(b.Date);
            }
        }
    }

    /// The public releases of the game on GitHub. Nobody has to sign in. A tag that holds "-test" is a test version.
    public class GitHubSource : ISource
    {
        public const string Repo = "amithey/dominion";
        readonly string _cache;
        readonly Dictionary<string, string> _direct = new Dictionary<string, string>();
        public bool FromCache;

        public GitHubSource(string cacheFolder)
        {
            _cache = cacheFolder;
            ServicePointManager.DefaultConnectionLimit = 16;
        }

        [DataContract] class Asset { [DataMember] public string name; [DataMember] public string browser_download_url; }
        [DataContract]
        class Item
        {
            [DataMember] public string tag_name; [DataMember] public string name; [DataMember] public string body;
            [DataMember] public bool draft; [DataMember] public string published_at; [DataMember] public List<Asset> assets;
        }

        static HttpWebRequest Ask(string url)
        {
#pragma warning disable SYSLIB0014
            var q = (HttpWebRequest)WebRequest.Create(url);
#pragma warning restore SYSLIB0014
            q.UserAgent = "DOMINION-Launcher";
            q.Timeout = 20000;
            q.ReadWriteTimeout = 30000;
            return q;
        }

        public List<Release> Releases()
        {
            string file = Path.Combine(_cache, "releases.json"), mark = Path.Combine(_cache, "releases.etag");
            byte[] data = null;
            FromCache = false;
            var q = Ask("https://api.github.com/repos/" + Repo + "/releases?per_page=30");
            q.Accept = "application/vnd.github+json";
            // An unchanged list costs nothing of the 60 questions an hour that GitHub answers without a sign-in.
            if (File.Exists(file) && File.Exists(mark)) q.Headers["If-None-Match"] = File.ReadAllText(mark);
            try
            {
                using (var a = (HttpWebResponse)q.GetResponse())
                using (var m = new MemoryStream())
                {
                    a.GetResponseStream().CopyTo(m);
                    data = m.ToArray();
                    Directory.CreateDirectory(_cache);
                    File.WriteAllBytes(file, data);
                    if (a.Headers["ETag"] != null) File.WriteAllText(mark, a.Headers["ETag"]); else File.Delete(mark);
                }
            }
            catch (WebException e)
            {
                var a = e.Response as HttpWebResponse;
                if (!File.Exists(file)) throw;
                FromCache = a == null || a.StatusCode != HttpStatusCode.NotModified;
                data = File.ReadAllBytes(file);
            }
            return Read(data);
        }

        public static List<Release> Read(byte[] data)
        {
            var all = new List<Release>();
            foreach (var i in Json.Read<List<Item>>(data))
            {
                if (i.draft) continue;
                var r = new Release { Tag = i.tag_name, Title = i.name ?? i.tag_name, Notes = i.body ?? "", Test = i.tag_name.Contains("-test") };
                DateTime.TryParse(i.published_at, null, System.Globalization.DateTimeStyles.AdjustToUniversal, out r.Date);
                foreach (var a in i.assets ?? new List<Asset>()) r.Files[a.name] = a.browser_download_url;
                all.Add(r);
            }
            return all;
        }

        public Stream Open(Release r, string file, long from, long count, CancellationToken stop)
        {
            string url = r.Files[file], direct;
            // GitHub sends every download on to a signed address that holds for some minutes; asking for it once is enough.
            lock (_direct) _direct.TryGetValue(url, out direct);
            for (; ; )
            {
                var q = Ask(direct ?? url);
                if (count >= 0) q.AddRange(from, from + count - 1); else if (from > 0) q.AddRange(from);
                var cut = stop.Register(q.Abort);
                try
                {
                    var a = (HttpWebResponse)q.GetResponse();
                    if ((count >= 0 || from > 0) && a.StatusCode != HttpStatusCode.PartialContent) { a.Close(); throw new IOException("The server did not send the part that was asked for."); }
                    lock (_direct) _direct[url] = a.ResponseUri.AbsoluteUri;
                    return new Closing(a.GetResponseStream(), a, cut);
                }
                catch (WebException e)
                {
                    cut.Dispose();
                    if (direct == null || !(e.Response is HttpWebResponse)) throw;
                    e.Response.Close();
                    direct = null;                          // the signed address has run out: ask again
                    lock (_direct) _direct.Remove(url);
                }
            }
        }

        class Closing : Stream
        {
            readonly Stream _s; readonly IDisposable _a, _b;
            public Closing(Stream s, IDisposable a, IDisposable b) { _s = s; _a = a; _b = b; }
            public override int Read(byte[] b, int o, int c) { return _s.Read(b, o, c); }
            protected override void Dispose(bool d) { if (d) { _b.Dispose(); _a.Dispose(); } base.Dispose(d); }
            public override bool CanRead { get { return true; } }
            public override bool CanSeek { get { return false; } }
            public override bool CanWrite { get { return false; } }
            public override long Length { get { throw new NotSupportedException(); } }
            public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
            public override void Flush() { }
            public override long Seek(long o, SeekOrigin w) { throw new NotSupportedException(); }
            public override void SetLength(long v) { throw new NotSupportedException(); }
            public override void Write(byte[] b, int o, int c) { throw new NotSupportedException(); }
        }
    }

    /// Versions in folders of this computer: <folder>/<tag>/update.json and the rest, notes in notes.md. For tests and for trying a build.
    public class FolderSource : ISource
    {
        readonly string _root;
        public Func<long, Stream, Stream> Trouble;          // tests put a fault here
        public long Sent;
        public int Asked;
        public FolderSource(string root) { _root = root; }

        public List<Release> Releases()
        {
            var all = new List<Release>();
            foreach (var d in Directory.GetDirectories(_root))
            {
                var r = new Release { Tag = Path.GetFileName(d), Title = "DOMINION " + Path.GetFileName(d), Notes = "", Date = Directory.GetLastWriteTimeUtc(d) };
                r.Test = r.Tag.Contains("-test");
                foreach (var f in Directory.GetFiles(d)) r.Files[Path.GetFileName(f)] = f;
                if (r.Files.ContainsKey("notes.md")) r.Notes = File.ReadAllText(r.Files["notes.md"]);
                all.Add(r);
            }
            return all;
        }

        public Stream Open(Release r, string file, long from, long count, CancellationToken stop)
        {
            using (var f = new FileStream(r.Files[file], FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            {
                f.Position = from;
                var b = new byte[count < 0 ? f.Length - from : count];
                int at = 0, n;
                while (at < b.Length && (n = f.Read(b, at, b.Length - at)) > 0) at += n;
                Interlocked.Add(ref Sent, at);
                Interlocked.Increment(ref Asked);
                Stream s = new MemoryStream(b, 0, at);
                return Trouble == null ? s : Trouble(from, s);
            }
        }
    }
}
