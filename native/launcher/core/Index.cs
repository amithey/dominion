using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Dominion.Update
{
    /// One piece of a file, and where it lies in update.pack.
    public struct Piece
    {
        public PieceId Id;
        public int Length;          // in the file
        public int Packed;          // in the pack; the same as Length = stored as it is, else deflated
        public long At;             // in the pack
    }

    public class FileEntry
    {
        public string Path;         // relative, with "/"
        public long Size;
        public string Sha256;
        public Piece[] Pieces;
    }

    /// update.index: every file of a version as a list of pieces.
    public class PatchIndex
    {
        const int Magic = 0x31494D44; // "DMI1"
        public List<FileEntry> Files = new List<FileEntry>();

        public void Save(string path)
        {
            using (var f = File.Create(path))
            using (var z = new GZipStream(f, CompressionLevel.Optimal))
            using (var w = new BinaryWriter(z, Encoding.UTF8))
            {
                w.Write(Magic);
                w.Write(Files.Count);
                foreach (var e in Files)
                {
                    w.Write(e.Path); w.Write(e.Size); w.Write(e.Sha256); w.Write(e.Pieces.Length);
                    foreach (var p in e.Pieces) { w.Write(p.Id.A); w.Write(p.Id.B); w.Write(p.Length); w.Write(p.Packed); w.Write(p.At); }
                }
            }
        }

        public static PatchIndex Load(byte[] data)
        {
            var x = new PatchIndex();
            using (var r = new BinaryReader(new BufferedStream(new GZipStream(new MemoryStream(data), CompressionMode.Decompress), 1 << 16), Encoding.UTF8))
            {
                if (r.ReadInt32() != Magic) throw new InvalidDataException("The list of the update is not one this launcher knows.");
                int files = r.ReadInt32();
                for (int i = 0; i < files; i++)
                {
                    var e = new FileEntry { Path = r.ReadString(), Size = r.ReadInt64(), Sha256 = r.ReadString() };
                    CheckPath(e.Path);
                    e.Pieces = new Piece[r.ReadInt32()];
                    long sum = 0;
                    for (int k = 0; k < e.Pieces.Length; k++)
                    {
                        var p = new Piece { Id = new PieceId { A = r.ReadUInt64(), B = r.ReadUInt64() }, Length = r.ReadInt32(), Packed = r.ReadInt32(), At = r.ReadInt64() };
                        if (p.Length <= 0 || p.Length > Cutter.Max || p.Packed <= 0 || p.Packed > p.Length || p.At < 0) throw new InvalidDataException("The list of the update is damaged.");
                        e.Pieces[k] = p;
                        sum += p.Length;
                    }
                    if (sum != e.Size) throw new InvalidDataException("The list of the update is damaged.");
                    x.Files.Add(e);
                }
            }
            return x;
        }

        /// A file of an update stays inside the game's folder.
        static void CheckPath(string p)
        {
            if (p.Length == 0 || p.StartsWith("/") || p.Contains("\\") || p.Contains(":") || Array.IndexOf(p.Split('/'), "..") >= 0)
                throw new InvalidDataException("The update names a file outside the game's folder: " + p);
        }
    }

    [DataContract]
    public class LauncherInfo
    {
        [DataMember(Name = "version")] public string Version;
        [DataMember(Name = "sha256")] public string Sha256;
        [DataMember(Name = "size")] public long Size;
    }

    /// update.json: what a release holds, small enough to read at every start.
    [DataContract]
    public class UpdateInfo
    {
        public const int KnownFormat = 1;
        [DataMember(Name = "format")] public int Format;
        [DataMember(Name = "version")] public string Version;
        [DataMember(Name = "label")] public string Label;
        [DataMember(Name = "commit")] public string Commit;
        [DataMember(Name = "size")] public long Size;             // of all the files
        [DataMember(Name = "packSize")] public long PackSize;     // the most there is to download
        [DataMember(Name = "indexSha256")] public string IndexSha256;
        [DataMember(Name = "launcher")] public LauncherInfo Launcher;
    }

    public static class Json
    {
        public static T Read<T>(byte[] data)
        {
            int skip = data.Length > 2 && data[0] == 0xEF ? 3 : 0;
            using (var m = new MemoryStream(data, skip, data.Length - skip)) return (T)new DataContractJsonSerializer(typeof(T)).ReadObject(m);
        }

        public static byte[] Write<T>(T value)
        {
            using (var m = new MemoryStream()) { new DataContractJsonSerializer(typeof(T)).WriteObject(m, value); return m.ToArray(); }
        }
    }

    public static class Versions
    {
        /// 1.10.0 is newer than 1.9.2.
        public static int Compare(string a, string b)
        {
            var x = Parts(a); var y = Parts(b);
            for (int i = 0; i < 4; i++) if (x[i] != y[i]) return x[i].CompareTo(y[i]);
            return 0;
        }

        static int[] Parts(string v)
        {
            var o = new int[4];
            var s = (v ?? "").TrimStart('v').Split('-', ' ')[0].Split('.');
            for (int i = 0; i < 4 && i < s.Length; i++) int.TryParse(s[i], out o[i]);
            return o;
        }
    }
}
