using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using System.Threading;
using System.Threading.Tasks;

namespace Dominion.Update
{
    /// The first 16 bytes of the SHA-256 of a piece: its name everywhere.
    public struct PieceId : IEquatable<PieceId>
    {
        public ulong A, B;
        public bool Equals(PieceId o) { return A == o.A && B == o.B; }
        public override bool Equals(object o) { return o is PieceId && Equals((PieceId)o); }
        public override int GetHashCode() { return (int)A; }

        [ThreadStatic] static SHA256 _sha;
        public static PieceId Of(byte[] data, int at, int count)
        {
            if (_sha == null) _sha = Sha.New();
            var h = _sha.ComputeHash(data, at, count);
            return new PieceId { A = BitConverter.ToUInt64(h, 0), B = BitConverter.ToUInt64(h, 8) };
        }
    }

    public static class Sha
    {
        /// Windows' own SHA-256. SHA256.Create() on .NET Framework is many times slower.
        public static SHA256 New()
        {
#pragma warning disable SYSLIB0021
            return new SHA256CryptoServiceProvider();
#pragma warning restore SYSLIB0021
        }

        public static string Hex(byte[] h) { return BitConverter.ToString(h).Replace("-", "").ToLowerInvariant(); }

        public static string OfFile(string path, Action<long> read = null, CancellationToken stop = default(CancellationToken))
        {
            using (var sha = New())
            using (var f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete, 1 << 20, FileOptions.SequentialScan))
            {
                var buf = new byte[1 << 22];
                int n;
                while ((n = f.Read(buf, 0, buf.Length)) > 0)
                {
                    stop.ThrowIfCancellationRequested();
                    sha.TransformBlock(buf, 0, n, null, 0);
                    if (read != null) read(n);
                }
                sha.TransformFinalBlock(buf, 0, 0);
                return Hex(sha.Hash);
            }
        }
    }

    /// Cuts a file into pieces where its content says so (a rolling "gear" hash), not at fixed places. Bytes added in the middle
    /// move everything behind them, and still only the pieces around the change are new. The figures below are part of the update
    /// format: another cut gives other pieces, and the first update after such a change is a full download.
    public static class Cutter
    {
        public const int Min = 4 << 10, Max = 64 << 10;     // about 20 KB on average
        const int Bits = 14;
        const ulong Mask = ((1UL << Bits) - 1) << (64 - Bits);
        static readonly ulong[] Gear = MakeGear();

        static ulong[] MakeGear()
        {
            var g = new ulong[256];
            ulong x = 88172645463325252;
            for (int i = 0; i < 256; i++)
            {
                x ^= x << 13; x ^= x >> 7; x ^= x << 17;
                g[i] = unchecked(x * 0x2545F4914F6CDD1DUL);
            }
            return g;
        }

        /// The length of the piece that starts at `at`; `end` is where the known bytes stop.
        static int Next(byte[] b, int at, int end)
        {
            int left = end - at;
            if (left <= Min) return left;
            int stop = at + Math.Min(left, Max);
            ulong h = 0;
            var gear = Gear;
            int i = at + Min - 64;
            for (; i < at + Min; i++) h = (h << 1) + gear[b[i]];
            for (; i < stop; i++)
            {
                h = (h << 1) + gear[b[i]];
                if ((h & Mask) == 0) return i + 1 - at;
            }
            return stop - at;
        }

        public delegate void Found(PieceId id, byte[] data, int at, int length, long offset);

        /// Cuts a whole stream and tells of every piece in order.
        public static void Cut(Stream s, Found found, CancellationToken stop = default(CancellationToken))
        {
            var buf = new byte[16 << 20];
            int have = 0;
            long offset = 0;
            bool ended = false;
            var cuts = new List<int>();
            while (!ended || have > 0)
            {
                stop.ThrowIfCancellationRequested();
                while (!ended && have < buf.Length)
                {
                    int n = s.Read(buf, have, buf.Length - have);
                    if (n == 0) ended = true;
                    have += n;
                }
                cuts.Clear();
                int at = 0;
                while (at < have && (ended || have - at >= Max))
                {
                    cuts.Add(at);
                    at += Next(buf, at, have);
                }
                var ids = new PieceId[cuts.Count];
                Parallel.For(0, cuts.Count, i => ids[i] = PieceId.Of(buf, cuts[i], (i + 1 < cuts.Count ? cuts[i + 1] : at) - cuts[i]));
                for (int i = 0; i < ids.Length; i++)
                    found(ids[i], buf, cuts[i], (i + 1 < cuts.Count ? cuts[i + 1] : at) - cuts[i], offset + cuts[i]);
                Buffer.BlockCopy(buf, at, buf, 0, have - at);
                have -= at;
                offset += at;
            }
        }
    }
}
