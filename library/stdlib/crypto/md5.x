module std.crypto.md5

// Package md5 implements the MD5 hash algorithm as defined in RFC 1321.
//
// MD5 is cryptographically broken and should not be used for secure
// applications.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/crypto/md5/md5.go (API shape, Size/BlockSize, Write buffering,
//         padding and little-endian Sum)
//         src/crypto/md5/md5block.go (blockGeneric, _K additive constants)
//         src/crypto/md5/md5_test.go (TestGolden, TestSize, TestBlockSize)
// API map:
//   Size                           -> md5.Size
//   BlockSize                      -> md5.BlockSize
//   New                            -> md5.new_digest
//   Sum                            -> md5.sum
//   Digest.Write                   -> md5.Digest.write
//   Digest.Sum                     -> md5.Digest.sum
//   Digest.Reset                   -> md5.Digest.reset
//   Digest.Size                    -> md5.Digest.size
//   Digest.BlockSize               -> md5.Digest.block_size
//   Digest.Clone/MarshalBinary/AppendBinary/UnmarshalBinary
//                                  -> deferred: X has no encoding.BinaryMarshaler
//
// Deviations:
//   * Go's hash.Hash interface does not exist in X.  New is exported as
//     new_digest (`new` is a reserved word and cannot follow a package
//     qualifier, same reason as hash/crc32); it returns md5_Digest directly
//     and the five methods Go guarantees through the interface are present
//     on the class.
//   * Go returns uint32 values; X has only a signed 64-bit integer.  Every
//     state word is masked with 0xFFFFFFFF after each addition and rotation,
//     reproducing Go's uint32 wraparound.  `>>` is arithmetic in X, so the
//     local md5_lshr supplies the logical shift Go's uint32 gets for free.
//   * Go's []byte is `[integer]` (one element per byte, 0..255).  Write
//     takes (data, count) instead of a slice; Sum appends the 16 bytes
//     little-endian (Go's checkSum writes each uint32 with LEPutUint32).
//     It returns a fresh array: X arrays are reference values, so mutating
//     the argument would be visible to the caller, which Go's
//     append-into-nil never is.
//   * Go's digest.x is a [BlockSize]byte and digest.len a uint64.  X has no
//     fixed byte arrays here, so the block buffer is a 64-element [integer]
//     array allocated once per digest; the total byte count is an integer
//     (messages shorter than 2^61 bytes, the only ones that fit a 64-bit bit
//     length, are exact).
//   * Go's blockGeneric is a generated unrolled sequence.  This port uses the
//     equivalent RFC 1321 loop: the per-step F formulas, message-word order
//     and shift amounts are Go's, indexed by round.  TestGolden pins every
//     published value.
//   * Sum runs on a deep copy of the state, as Go's d0 := *d does, so writing
//     may continue after Sum (TestGolden's half-write case checks this).
//   * Go's fips140only enforcement and crypto.RegisterHash init hook are
//     absent: there is no FIPS mode and no crypto registry in X.

/// Size is the size of an MD5 checksum in bytes.
export const md5_Size: integer = 16

/// BlockSize is the block size of MD5 in bytes.
export const md5_BlockSize: integer = 64

const md5_mask: integer = 0xFFFFFFFF

const md5_init0: integer = 0x67452301
const md5_init1: integer = 0xEFCDAB89
const md5_init2: integer = 0x98BADCFE
const md5_init3: integer = 0x10325476

// md5_k holds Go's per-step additive constants:
// md5_k[i] = int((1<<32) * abs(sin(i+1 radians))).
const md5_k: [integer] = [
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
    0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
    0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
    0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
    0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
    0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
    0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
    0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
    0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
]

// md5_s holds the per-step left-rotation amounts.
const md5_s: [integer] = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
]

// ---- bit helpers ----------------------------------------------------------

// md5_lshr is a logical right shift of a non-negative 32-bit pattern, which
// X's arithmetic `>>` would otherwise sign-extend.
function md5_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u & md5_mask
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// md5_rotl32 is bits.RotateLeft32: rotate the low 32 bits of v left by k.
function md5_rotl32(v: integer, k: integer) -> integer {
    let x = v & md5_mask
    let s = k & 31
    if s == 0 {
        return x
    }
    return ((x << s) | md5_lshr(x, 32 - s)) & md5_mask
}

// md5_le32 reads a little-endian uint32 from b[off:off+4].
function md5_le32(b: [integer], off: integer) -> integer {
    return ((b[off] & 0xFF)
        | ((b[off + 1] & 0xFF) << 8)
        | ((b[off + 2] & 0xFF) << 16)
        | ((b[off + 3] & 0xFF) << 24)) & md5_mask
}

// md5_zero_block returns a 64-entry zeroed block buffer.
function md5_zero_block() -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < md5_BlockSize {
        b.push(0)
        i = i + 1
    }
    return b
}

// ---- compression ----------------------------------------------------------

// md5_block applies Go's blockGeneric to count / 64 blocks of p starting at
// offset off, updating digest d's four state words.  count must be a multiple
// of BlockSize.
function md5_block(d: md5_Digest, p: [integer], off: integer, count: integer) {
    let a = d.s0
    let b = d.s1
    let c = d.s2
    let dd = d.s3
    let x: [integer] = []
    let j = 0
    while j < 16 {
        x.push(0)
        j = j + 1
    }
    let blocks = count / md5_BlockSize
    let bi = 0
    let base = off
    while bi < blocks {
        let aa = a
        let bb = b
        let cc = c
        let ddd = dd
        j = 0
        while j < 16 {
            x[j] = md5_le32(p, base + j * 4)
            j = j + 1
        }
        let i = 0
        while i < 64 {
            let f = 0
            let g = 0
            if i < 16 {
                f = (b & c) | ((~b) & dd)
                g = i
            } else if i < 32 {
                f = (dd & b) | ((~dd) & c)
                g = (5 * i + 1) % 16
            } else if i < 48 {
                f = b ^ (c ^ dd)
                g = (3 * i + 5) % 16
            } else {
                f = c ^ (b | (~dd))
                g = (7 * i) % 16
            }
            let temp = dd
            dd = c
            c = b
            b = (b + md5_rotl32(a + (f & md5_mask) + md5_k[i] + x[g], md5_s[i])) & md5_mask
            a = temp
            i = i + 1
        }
        a = (a + aa) & md5_mask
        b = (b + bb) & md5_mask
        c = (c + cc) & md5_mask
        dd = (dd + ddd) & md5_mask
        base = base + md5_BlockSize
        bi = bi + 1
    }
    d.s0 = a
    d.s1 = b
    d.s2 = c
    d.s3 = dd
}

// ---- digest ---------------------------------------------------------------

/// Digest is a running MD5 checksum.  It mirrors Go's digest type, which
/// satisfies hash.Hash.
export class md5_Digest {
    /// The four 32-bit chaining words (RFC 1321 A, B, C, D).
    public let mutable s0: integer
    public let mutable s1: integer
    public let mutable s2: integer
    public let mutable s3: integer
    /// Tail buffer holding fewer than BlockSize unprocessed bytes.
    public let mutable x: [integer]
    /// Number of bytes currently in x.
    public let mutable nx: integer
    /// Total number of bytes written so far.
    public let mutable total: integer

    public new() {
        this.s0 = 0
        this.s1 = 0
        this.s2 = 0
        this.s3 = 0
        this.x = md5_zero_block()
        this.nx = 0
        this.total = 0
        this.reset()
    }

    /// reset discards the current state, returning the digest to its initial
    /// value.
    public function reset() {
        this.s0 = md5_init0
        this.s1 = md5_init1
        this.s2 = md5_init2
        this.s3 = md5_init3
        this.nx = 0
        this.total = 0
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return md5_Size
    }

    /// block_size returns the block size of the hash, always 64.
    public function block_size() -> integer {
        return md5_BlockSize
    }

    /// write adds the data in data[0:count] to the running checksum and
    /// returns the number of bytes consumed.  It processes full blocks
    /// directly from data and buffers only the tail, so any split across
    /// calls (including lengths that straddle a block boundary) produces the
    /// same digest as one call.
    public function write(data: [integer], count: integer) -> integer {
        this.total = this.total + count
        let pos = 0
        if this.nx > 0 {
            let n = md5_BlockSize - this.nx
            if n > count {
                n = count
            }
            let j = 0
            while j < n {
                this.x[this.nx + j] = data[j] & 0xFF
                j = j + 1
            }
            this.nx = this.nx + n
            pos = n
            if this.nx == md5_BlockSize {
                md5_block(this, this.x, 0, md5_BlockSize)
                this.nx = 0
            }
        }
        if count - pos >= md5_BlockSize {
            let n = (count - pos) / md5_BlockSize * md5_BlockSize
            md5_block(this, data, pos, n)
            pos = pos + n
        }
        if pos < count {
            let j = 0
            while pos < count {
                this.x[j] = data[pos] & 0xFF
                j = j + 1
                pos = pos + 1
            }
            this.nx = j
        }
        return count
    }

    /// snapshot returns a deep copy of the digest (Go's d0 := *d).
    function snapshot() -> md5_Digest {
        let d = md5_Digest()
        d.s0 = this.s0
        d.s1 = this.s1
        d.s2 = this.s2
        d.s3 = this.s3
        d.nx = this.nx
        d.total = this.total
        let i = 0
        while i < md5_BlockSize {
            d.x[i] = this.x[i]
            i = i + 1
        }
        return d
    }

    /// finish appends the RFC 1321 padding to the digest: 0x80, zeros until
    /// 56 bytes mod 64, then the message length in bits as 8 little-endian
    /// bytes (Go's checkSum).
    function finish() {
        let pad = (55 - this.total) % 64
        if pad < 0 {
            pad = pad + 64
        }
        let tmp: [integer] = []
        tmp.push(0x80)
        let i = 0
        while i < pad {
            tmp.push(0)
            i = i + 1
        }
        let bits = this.total << 3
        let j = 0
        while j < 8 {
            tmp.push((bits >> (j * 8)) & 0xFF)
            j = j + 1
        }
        this.write(tmp, tmp.length())
    }

    /// sum appends the current checksum to in_bytes in little-endian order
    /// and returns the extended array, matching Go's Sum.  The digest state
    /// is not modified: caller may keep writing and summing.
    public function sum(in_bytes: [integer]) -> [integer] {
        let d0 = this.snapshot()
        d0.finish()
        // Arrays are reference values in X, so copy: Go's Sum must leave the
        // caller's slice untouched (it appends into spare capacity at most).
        let out: [integer] = []
        let k = 0
        while k < in_bytes.length() {
            out.push(in_bytes[k] & 0xFF)
            k = k + 1
        }
        out.push(d0.s0 & 0xFF)
        out.push((d0.s0 >> 8) & 0xFF)
        out.push((d0.s0 >> 16) & 0xFF)
        out.push((d0.s0 >> 24) & 0xFF)
        out.push(d0.s1 & 0xFF)
        out.push((d0.s1 >> 8) & 0xFF)
        out.push((d0.s1 >> 16) & 0xFF)
        out.push((d0.s1 >> 24) & 0xFF)
        out.push(d0.s2 & 0xFF)
        out.push((d0.s2 >> 8) & 0xFF)
        out.push((d0.s2 >> 16) & 0xFF)
        out.push((d0.s2 >> 24) & 0xFF)
        out.push(d0.s3 & 0xFF)
        out.push((d0.s3 >> 8) & 0xFF)
        out.push((d0.s3 >> 16) & 0xFF)
        out.push((d0.s3 >> 24) & 0xFF)
        return out
    }
}

// ---- constructors ---------------------------------------------------------

/// md5_new_digest returns a new Digest computing the MD5 checksum.  Go's
/// New returns a hash.Hash; X has no interfaces, so the concrete class is
/// returned directly.
export function md5_new_digest() -> md5_Digest {
    return md5_Digest()
}

/// md5_sum returns the MD5 checksum of data[0:count] as 16 bytes
/// little-endian (Go's package-level Sum).
export function md5_sum(data: [integer], count: integer) -> [integer] {
    let d = md5_Digest()
    d.write(data, count)
    let empty: [integer] = []
    return d.sum(empty)
}
