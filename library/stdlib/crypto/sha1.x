module std.crypto.sha1

// Package sha1 implements the SHA-1 hash algorithm as defined in RFC 3174.
//
// SHA-1 is cryptographically broken and should not be used for secure
// applications.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/crypto/sha1/sha1.go (API shape, Size/BlockSize, Write buffering,
//         padding and big-endian Sum)
//         src/crypto/sha1/sha1block.go (blockGeneric, _K0.._K3)
//         src/crypto/sha1/sha1_test.go (TestGolden, TestSize, TestBlockSize)
// API map:
//   Size                           -> sha1.Size
//   BlockSize                      -> sha1.BlockSize
//   New                            -> sha1.new_digest
//   Sum                            -> sha1.sum
//   Digest.Write                   -> sha1.Digest.write
//   Digest.Sum                     -> sha1.Digest.sum
//   Digest.Reset                   -> sha1.Digest.reset
//   Digest.Size                    -> sha1.Digest.size
//   Digest.BlockSize               -> sha1.Digest.block_size
//   Digest.ConstantTimeSum/constSum
//                                  -> deferred: no need for constant-time code
//   Digest.Clone/MarshalBinary/AppendBinary/UnmarshalBinary
//                                  -> deferred: no encoding.BinaryMarshaler
//
// Deviations:
//   * Go's hash.Hash interface does not exist in X.  New is exported as
//     new_digest (`new` is a reserved word and cannot follow a package
//     qualifier, same reason as hash/crc32); it returns sha1_Digest directly
//     and the five methods Go guarantees through the interface are present
//     on the class.
//   * Go returns uint32 values; X has only a signed 64-bit integer.  Every
//     state word and round value is masked with 0xFFFFFFFF after arithmetic,
//     reproducing Go's uint32 wraparound.  `>>` is arithmetic in X, so the
//     local sha1_lshr supplies the logical shift Go's uint32 gets for free.
//   * Go's []byte is `[integer]` (one element per byte, 0..255).  Write
//     takes (data, count) instead of a slice; Sum appends the 20 bytes
//     big-endian (Go's checkSum writes each uint32 with BEPutUint32).
//     It returns a fresh array: X arrays are reference values, so mutating
//     the argument would be visible to the caller, which Go's
//     append-into-nil never is.
//   * Go's digest.x is a [chunk]byte and digest.len a uint64.  X has no
//     fixed byte arrays here, so the block buffer is a 64-element [integer]
//     array allocated once per digest; the total byte count is an integer
//     (messages shorter than 2^61 bytes, the only ones that fit the 64-bit
//     bit length, are exact).
//   * Go's Sum runs on a deep copy of the state, as d0 := *d does, so
//     writing may continue after Sum (TestGolden's half-write case checks
//     this).  The SHA-1 padding is computed from len % 64 exactly as Go's
//     checkSum, which differs from the MD5 formula only in the branch at the
//     56-byte boundary.
//   * Go's fips140only enforcement, boring.Enabled backend selection and
//     crypto.RegisterHash init hook are absent: there is no FIPS mode, no
//     BoringCrypto and no crypto registry in X.

/// Size is the size of a SHA-1 checksum in bytes.
export const sha1_Size: integer = 20

/// BlockSize is the block size of SHA-1 in bytes.
export const sha1_BlockSize: integer = 64

const sha1_mask: integer = 0xFFFFFFFF

const sha1_init0: integer = 0x67452301
const sha1_init1: integer = 0xEFCDAB89
const sha1_init2: integer = 0x98BADCFE
const sha1_init3: integer = 0x10325476
const sha1_init4: integer = 0xC3D2E1F0

const sha1_k0: integer = 0x5A827999
const sha1_k1: integer = 0x6ED9EBA1
const sha1_k2: integer = 0x8F1BBCDC
const sha1_k3: integer = 0xCA62C1D6

// ---- bit helpers ----------------------------------------------------------

// sha1_lshr is a logical right shift of a non-negative 32-bit pattern, which
// X's arithmetic `>>` would otherwise sign-extend.
function sha1_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u & sha1_mask
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// sha1_rotl32 is bits.RotateLeft32: rotate the low 32 bits of v left by k.
function sha1_rotl32(v: integer, k: integer) -> integer {
    let x = v & sha1_mask
    let s = k & 31
    if s == 0 {
        return x
    }
    return ((x << s) | sha1_lshr(x, 32 - s)) & sha1_mask
}

// sha1_be32 reads a big-endian uint32 from b[off:off+4].
function sha1_be32(b: [integer], off: integer) -> integer {
    return (((b[off] & 0xFF) << 24)
        | ((b[off + 1] & 0xFF) << 16)
        | ((b[off + 2] & 0xFF) << 8)
        | (b[off + 3] & 0xFF)) & sha1_mask
}

// sha1_zero_block returns a 64-entry zeroed block buffer.
function sha1_zero_block() -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < sha1_BlockSize {
        b.push(0)
        i = i + 1
    }
    return b
}

// ---- compression ----------------------------------------------------------

// sha1_block applies Go's blockGeneric to count / 64 blocks of p starting at
// offset off, updating digest d's five state words.  count must be a
// multiple of BlockSize.
function sha1_block(d: sha1_Digest, p: [integer], off: integer, count: integer) {
    let h0 = d.h0
    let h1 = d.h1
    let h2 = d.h2
    let h3 = d.h3
    let h4 = d.h4
    let w: [integer] = []
    let t = 0
    while t < 16 {
        w.push(0)
        t = t + 1
    }
    let blocks = count / sha1_BlockSize
    let bi = 0
    let base = off
    while bi < blocks {
        let i = 0
        while i < 16 {
            w[i] = sha1_be32(p, base + i * 4)
            i = i + 1
        }
        let a = h0
        let b = h1
        let c = h2
        let dd = h3
        let e = h4
        i = 0
        while i < 80 {
            if i >= 16 {
                let tmp = w[(i - 3) & 0xF] ^ w[(i - 8) & 0xF] ^ w[(i - 14) & 0xF] ^ w[i & 0xF]
                w[i & 0xF] = sha1_rotl32(tmp, 1)
            }
            let f = 0
            let k = 0
            if i < 20 {
                f = (b & c) | ((~b) & dd)
                k = sha1_k0
            } else if i < 40 {
                f = b ^ c ^ dd
                k = sha1_k1
            } else if i < 60 {
                f = ((b | c) & dd) | (b & c)
                k = sha1_k2
            } else {
                f = b ^ c ^ dd
                k = sha1_k3
            }
            let temp = (sha1_rotl32(a, 5) + (f & sha1_mask) + e + w[i & 0xF] + k) & sha1_mask
            e = dd
            dd = c
            c = sha1_rotl32(b, 30)
            b = a
            a = temp
            i = i + 1
        }
        h0 = (h0 + a) & sha1_mask
        h1 = (h1 + b) & sha1_mask
        h2 = (h2 + c) & sha1_mask
        h3 = (h3 + dd) & sha1_mask
        h4 = (h4 + e) & sha1_mask
        base = base + sha1_BlockSize
        bi = bi + 1
    }
    d.h0 = h0
    d.h1 = h1
    d.h2 = h2
    d.h3 = h3
    d.h4 = h4
}

// ---- digest ---------------------------------------------------------------

/// Digest is a running SHA-1 checksum.  It mirrors Go's digest type, which
/// satisfies hash.Hash.
export class sha1_Digest {
    /// The five 32-bit chaining words (RFC 3174 H0..H4).
    public let mutable h0: integer
    public let mutable h1: integer
    public let mutable h2: integer
    public let mutable h3: integer
    public let mutable h4: integer
    /// Tail buffer holding fewer than BlockSize unprocessed bytes.
    public let mutable x: [integer]
    /// Number of bytes currently in x.
    public let mutable nx: integer
    /// Total number of bytes written so far.
    public let mutable total: integer

    public new() {
        this.h0 = 0
        this.h1 = 0
        this.h2 = 0
        this.h3 = 0
        this.h4 = 0
        this.x = sha1_zero_block()
        this.nx = 0
        this.total = 0
        this.reset()
    }

    /// reset discards the current state, returning the digest to its initial
    /// value.
    public function reset() {
        this.h0 = sha1_init0
        this.h1 = sha1_init1
        this.h2 = sha1_init2
        this.h3 = sha1_init3
        this.h4 = sha1_init4
        this.nx = 0
        this.total = 0
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return sha1_Size
    }

    /// block_size returns the block size of the hash, always 64.
    public function block_size() -> integer {
        return sha1_BlockSize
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
            let n = sha1_BlockSize - this.nx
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
            if this.nx == sha1_BlockSize {
                sha1_block(this, this.x, 0, sha1_BlockSize)
                this.nx = 0
            }
        }
        if count - pos >= sha1_BlockSize {
            let n = (count - pos) / sha1_BlockSize * sha1_BlockSize
            sha1_block(this, data, pos, n)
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
    function snapshot() -> sha1_Digest {
        let d = sha1_Digest()
        d.h0 = this.h0
        d.h1 = this.h1
        d.h2 = this.h2
        d.h3 = this.h3
        d.h4 = this.h4
        d.nx = this.nx
        d.total = this.total
        let i = 0
        while i < sha1_BlockSize {
            d.x[i] = this.x[i]
            i = i + 1
        }
        return d
    }

    /// finish appends the RFC 3174 padding to the digest: 0x80, zeros until
    /// 56 bytes mod 64, then the message length in bits as 8 big-endian
    /// bytes (Go's checkSum, including its len%64 < 56 branch).
    function finish() {
        let rem = this.total % 64
        let t = 0
        if rem < 56 {
            t = 56 - rem
        } else {
            t = 64 + 56 - rem
        }
        let tmp: [integer] = []
        tmp.push(0x80)
        let i = 1
        while i < t {
            tmp.push(0)
            i = i + 1
        }
        let bits = this.total << 3
        let j = 7
        while j >= 0 {
            tmp.push((bits >> (j * 8)) & 0xFF)
            j = j - 1
        }
        this.write(tmp, tmp.length())
    }

    /// sum appends the current checksum to in_bytes in big-endian order and
    /// returns the extended array, matching Go's Sum.  The digest state is
    /// not modified: caller may keep writing and summing.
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
        out.push((d0.h0 >> 24) & 0xFF)
        out.push((d0.h0 >> 16) & 0xFF)
        out.push((d0.h0 >> 8) & 0xFF)
        out.push(d0.h0 & 0xFF)
        out.push((d0.h1 >> 24) & 0xFF)
        out.push((d0.h1 >> 16) & 0xFF)
        out.push((d0.h1 >> 8) & 0xFF)
        out.push(d0.h1 & 0xFF)
        out.push((d0.h2 >> 24) & 0xFF)
        out.push((d0.h2 >> 16) & 0xFF)
        out.push((d0.h2 >> 8) & 0xFF)
        out.push(d0.h2 & 0xFF)
        out.push((d0.h3 >> 24) & 0xFF)
        out.push((d0.h3 >> 16) & 0xFF)
        out.push((d0.h3 >> 8) & 0xFF)
        out.push(d0.h3 & 0xFF)
        out.push((d0.h4 >> 24) & 0xFF)
        out.push((d0.h4 >> 16) & 0xFF)
        out.push((d0.h4 >> 8) & 0xFF)
        out.push(d0.h4 & 0xFF)
        return out
    }
}

// ---- constructors ---------------------------------------------------------

/// sha1_new_digest returns a new Digest computing the SHA-1 checksum.  Go's
/// New returns a hash.Hash; X has no interfaces, so the concrete class is
/// returned directly.
export function sha1_new_digest() -> sha1_Digest {
    return sha1_Digest()
}

/// sha1_sum returns the SHA-1 checksum of data[0:count] as 20 bytes
/// big-endian (Go's package-level Sum).
export function sha1_sum(data: [integer], count: integer) -> [integer] {
    let d = sha1_Digest()
    d.write(data, count)
    let empty: [integer] = []
    return d.sum(empty)
}
