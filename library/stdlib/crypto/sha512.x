module std.crypto.sha512

// Package sha512 implements the SHA-384, SHA-512, SHA-512/224, and
// SHA-512/256 hash algorithms as defined in FIPS 180-4.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/crypto/sha512/sha512.go (public API: Size, Size224, Size256,
//         Size384, BlockSize, New, New384, New512_224, New512_256, Sum512,
//         Sum384, Sum512_224, Sum512_256)
//         src/crypto/internal/fips140/sha512/sha512.go (Digest state,
//         Reset, Write buffering, Sum, checkSum padding, initial values)
//         src/crypto/internal/fips140/sha512/sha512block.go (K table and
//         the compression function)
//         (test tables: src/crypto/sha512/sha512_test.go, TestGolden)
// API map:
//   Size                            -> sha512_Size
//   Size224                         -> sha512_Size224
//   Size256                         -> sha512_Size256
//   Size384                         -> sha512_Size384
//   BlockSize                       -> sha512_BlockSize
//   New                             -> sha512.new_digest
//   New384                          -> sha512.new_384
//   New512_224                      -> sha512.new_512_224
//   New512_256                      -> sha512.new_512_256
//   Sum512                          -> sha512.sum512
//   Sum384                          -> sha512.sum384
//   Sum512_224                      -> sha512.sum512_224
//   Sum512_256                      -> sha512.sum512_256
//   Digest.Write                    -> sha512.Digest.write
//   Digest.Sum                      -> sha512.Digest.sum
//   Digest.Reset/Size/BlockSize     -> sha512.Digest.reset / .size / .block_size
//   Digest.MarshalBinary and friends -> deferred: no encoding.BinaryMarshaler
//
// Deviations:
//   * Go's hash.Hash interface does not exist in X.  The four constructors
//     return *sha512.Digest directly; every method Go guarantees through
//     the interface is present on the class.
//   * Go's `New` is exported as `new_digest`: `new` is a reserved word in X
//     and cannot follow a package qualifier (same reason as hash/crc32).
//   * Go returns [Size]byte and friends from the Sum* functions.  X has no
//     fixed-size array return, so each returns a [integer] byte array of
//     exactly Size/Size384/Size224/Size256 elements.
//   * Go's []byte is `[integer]` (one element per byte); Write/Sum take the
//     byte array directly, and Sum extends and returns its argument the way
//     `append` does (the hash's own Sum appends the digest bytes
//     big-endian).  `count` is len(data), spelled explicitly because X
//     arrays carry no slice headers.
//   * Go stores the length as uint64 and the padding's upper 8 bytes are
//     documented always zero.  X integers are signed 64-bit, so the
//     bit-length shift wraps modulo 2^64 exactly as Go does and the upper
//     length word is emitted as eight zero bytes, verbatim.
//   * MarshalBinary/AppendBinary/UnmarshalBinary/Clone are Go 1.19+
//     conveniences layered on the fips140 state; they serialize the
//     in-memory struct layout, which X does not share, so they are not
//     ported.  Sum already copies the digest the way Go's `*d0 = *d` does,
//     which is the observable behaviour those tests exercise.
//   * The blocks are processed one at a time.  Go batches up to 64 KiB per
//     block() call for the assembly paths; the result is identical.

/// Size is the size of a SHA-512 checksum in bytes.
export const sha512_Size: integer = 64

/// Size224 is the size of a SHA-512/224 checksum in bytes.
export const sha512_Size224: integer = 28

/// Size256 is the size of a SHA-512/256 checksum in bytes.
export const sha512_Size256: integer = 32

/// Size384 is the size of a SHA-384 checksum in bytes.
export const sha512_Size384: integer = 48

/// BlockSize is the block size of the SHA-512/224, SHA-512/256, SHA-384
/// and SHA-512 hash functions.
export const sha512_BlockSize: integer = 128

// Initial hash values, FIPS 180-4 section 5.3.5 (SHA-512/224, /256) and
// 5.3.6 (SHA-384, SHA-512).
const sha512_init0: integer = 0x6a09e667f3bcc908
const sha512_init1: integer = 0xbb67ae8584caa73b
const sha512_init2: integer = 0x3c6ef372fe94f82b
const sha512_init3: integer = 0xa54ff53a5f1d36f1
const sha512_init4: integer = 0x510e527fade682d1
const sha512_init5: integer = 0x9b05688c2b3e6c1f
const sha512_init6: integer = 0x1f83d9abfb41bd6b
const sha512_init7: integer = 0x5be0cd19137e2179

const sha512_init0_224: integer = 0x8c3d37c819544da2
const sha512_init1_224: integer = 0x73e1996689dcd4d6
const sha512_init2_224: integer = 0x1dfab7ae32ff9c82
const sha512_init3_224: integer = 0x679dd514582f9fcf
const sha512_init4_224: integer = 0x0f6d2b697bd44da8
const sha512_init5_224: integer = 0x77e36f7304c48942
const sha512_init6_224: integer = 0x3f9d85a86a1d36c8
const sha512_init7_224: integer = 0x1112e6ad91d692a1

const sha512_init0_256: integer = 0x22312194fc2bf72c
const sha512_init1_256: integer = 0x9f555fa3c84c64c2
const sha512_init2_256: integer = 0x2393b86b6f53b151
const sha512_init3_256: integer = 0x963877195940eabd
const sha512_init4_256: integer = 0x96283ee2a88effe3
const sha512_init5_256: integer = 0xbe5e1e2553863992
const sha512_init6_256: integer = 0x2b0199fc2c85b8aa
const sha512_init7_256: integer = 0x0eb72ddc81c52ca2

const sha512_init0_384: integer = 0xcbbb9d5dc1059ed8
const sha512_init1_384: integer = 0x629a292a367cd507
const sha512_init2_384: integer = 0x9159015a3070dd17
const sha512_init3_384: integer = 0x152fecd8f70e5939
const sha512_init4_384: integer = 0x67332667ffc00b31
const sha512_init5_384: integer = 0x8eb44a8768581511
const sha512_init6_384: integer = 0xdb0c2e0d64f98fa7
const sha512_init7_384: integer = 0x47b5481dbefa4fa4

/// sha512_K is the round-constant table from FIPS 180-4 section 4.2.3,
/// copied verbatim from Go's _K.  Constants at or above 2^63 are written as
/// hex literals holding the same 64-bit pattern (they are negative
/// integers); changing any value changes every digest.
const sha512_K: [integer] = [
    0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f,
    0xe9b5dba58189dbbc, 0x3956c25bf348b538, 0x59f111f1b605d019,
    0x923f82a4af194f9b, 0xab1c5ed5da6d8118, 0xd807aa98a3030242,
    0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2,
    0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235,
    0xc19bf174cf692694, 0xe49b69c19ef14ad2, 0xefbe4786384f25e3,
    0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65, 0x2de92c6f592b0275,
    0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
    0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f,
    0xbf597fc7beef0ee4, 0xc6e00bf33da88fc2, 0xd5a79147930aa725,
    0x06ca6351e003826f, 0x142929670a0e6e70, 0x27b70a8546d22ffc,
    0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df,
    0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6,
    0x92722c851482353b, 0xa2bfe8a14cf10364, 0xa81a664bbc423001,
    0xc24b8b70d0f89791, 0xc76c51a30654be30, 0xd192e819d6ef5218,
    0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8,
    0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99,
    0x34b0bcb5e19b48a8, 0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb,
    0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3, 0x748f82ee5defb2fc,
    0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec,
    0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915,
    0xc67178f2e372532b, 0xca273eceea26619c, 0xd186b8c721c0c207,
    0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178, 0x06f067aa72176fba,
    0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b,
    0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc,
    0x431d67c49c100d4c, 0x4cc5d4becb3e42b6, 0x597f299cfc657e2a,
    0x5fcb6fab3ad6faec, 0x6c44198c4a475817
]

// ---- 64-bit helpers -------------------------------------------------------

// Go's digest works on uint64, so `>>` is a logical shift.  X integers are
// signed 64-bit, where `>>` is arithmetic; masking off the bits shifted in
// from the sign gives the unsigned result Go computes.
function sha512_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// sha512_rotr is bits.RotateLeft64(x, -n) for 0 < n < 64.  The left shift
// discards the bits that would leave the word, so no mask is needed on that
// half.
function sha512_rotr(x: integer, n: integer) -> integer {
    return sha512_lshr(x, n) | (x << (64 - n))
}

// ---- compression function -------------------------------------------------

// sha512_block applies one 128-byte block of p, starting at `off`, to the
// eight state words in h.  It is Go's blockGeneric; 64-bit addition wraps
// modulo 2^64, which is what X's signed integers do.
function sha512_block(h: [integer], p: [integer], off: integer) {
    let w: [integer] = []
    let i = 0
    while i < 80 {
        w.push(0)
        i = i + 1
    }

    let aa = h[0]
    let bb = h[1]
    let cc = h[2]
    let dd = h[3]
    let ee = h[4]
    let ff = h[5]
    let gg = h[6]
    let hh = h[7]

    i = 0
    while i < 80 {
        if i < 16 {
            let j = off + i * 8
            w[i] = ((p[j] & 0xFF) << 56)
                | ((p[j + 1] & 0xFF) << 48)
                | ((p[j + 2] & 0xFF) << 40)
                | ((p[j + 3] & 0xFF) << 32)
                | ((p[j + 4] & 0xFF) << 24)
                | ((p[j + 5] & 0xFF) << 16)
                | ((p[j + 6] & 0xFF) << 8)
                | (p[j + 7] & 0xFF)
        } else {
            let v1 = w[i - 2]
            let s1 = sha512_rotr(v1, 19) ^ sha512_rotr(v1, 61) ^ sha512_lshr(v1, 6)
            let v2 = w[i - 15]
            let s0 = sha512_rotr(v2, 1) ^ sha512_rotr(v2, 8) ^ sha512_lshr(v2, 7)
            w[i] = s1 + w[i - 7] + s0 + w[i - 16]
        }

        let e_rot = sha512_rotr(ee, 14) ^ sha512_rotr(ee, 18) ^ sha512_rotr(ee, 41)
        let ch = (ee & ff) ^ ((~ee) & gg)
        let t1 = hh + e_rot + ch + sha512_K[i] + w[i]

        let a_rot = sha512_rotr(aa, 28) ^ sha512_rotr(aa, 34) ^ sha512_rotr(aa, 39)
        let maj = (aa & bb) ^ (aa & cc) ^ (bb & cc)
        let t2 = a_rot + maj

        hh = gg
        gg = ff
        ff = ee
        ee = dd + t1
        dd = cc
        cc = bb
        bb = aa
        aa = t1 + t2
        i = i + 1
    }

    h[0] = h[0] + aa
    h[1] = h[1] + bb
    h[2] = h[2] + cc
    h[3] = h[3] + dd
    h[4] = h[4] + ee
    h[5] = h[5] + ff
    h[6] = h[6] + gg
    h[7] = h[7] + hh
}

// ---- digest ---------------------------------------------------------------

/// Digest is a SHA-384, SHA-512, SHA-512/224, or SHA-512/256 hash.  It
/// mirrors Go's Digest, which satisfies hash.Hash; `sz` selects the
/// variant (28, 32, 48, or 64).
export class sha512_Digest {
    public let mutable h: [integer]
    public let mutable x: [integer]
    public let mutable nx: integer
    public let mutable len: integer
    public let mutable sz: integer

    public new(sz: integer) {
        this.h = [] as [integer]
        let i = 0
        while i < 8 {
            this.h.push(0)
            i = i + 1
        }
        this.x = [] as [integer]
        i = 0
        while i < sha512_BlockSize {
            this.x.push(0)
            i = i + 1
        }
        this.nx = 0
        this.len = 0
        this.sz = sz
        this.reset()
    }

    /// reset discards the current state, returning the digest to its
    /// variant's initial hash value (FIPS 180-4 sections 5.3.5 and 5.3.6).
    public function reset() {
        if this.sz == sha512_Size384 {
            this.h[0] = sha512_init0_384
            this.h[1] = sha512_init1_384
            this.h[2] = sha512_init2_384
            this.h[3] = sha512_init3_384
            this.h[4] = sha512_init4_384
            this.h[5] = sha512_init5_384
            this.h[6] = sha512_init6_384
            this.h[7] = sha512_init7_384
        } else if this.sz == sha512_Size224 {
            this.h[0] = sha512_init0_224
            this.h[1] = sha512_init1_224
            this.h[2] = sha512_init2_224
            this.h[3] = sha512_init3_224
            this.h[4] = sha512_init4_224
            this.h[5] = sha512_init5_224
            this.h[6] = sha512_init6_224
            this.h[7] = sha512_init7_224
        } else if this.sz == sha512_Size256 {
            this.h[0] = sha512_init0_256
            this.h[1] = sha512_init1_256
            this.h[2] = sha512_init2_256
            this.h[3] = sha512_init3_256
            this.h[4] = sha512_init4_256
            this.h[5] = sha512_init5_256
            this.h[6] = sha512_init6_256
            this.h[7] = sha512_init7_256
        } else {
            this.h[0] = sha512_init0
            this.h[1] = sha512_init1
            this.h[2] = sha512_init2
            this.h[3] = sha512_init3
            this.h[4] = sha512_init4
            this.h[5] = sha512_init5
            this.h[6] = sha512_init6
            this.h[7] = sha512_init7
        }
        this.nx = 0
        this.len = 0
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return this.sz
    }

    /// block_size returns the block size of the hash, always 128.
    public function block_size() -> integer {
        return sha512_BlockSize
    }

    /// write adds the bytes in data[0:count] to the running hash and returns
    /// count (Go's Write, whose error is always nil here).  Partial blocks
    /// are buffered across calls, exactly like Go's digest.
    public function write(data: [integer], count: integer) -> integer {
        this.len = this.len + count
        let i = 0

        if this.nx > 0 {
            let room = sha512_BlockSize - this.nx
            let take = count
            if take > room {
                take = room
            }
            let j = 0
            while j < take {
                this.x[this.nx + j] = data[j] & 0xFF
                j = j + 1
            }
            this.nx = this.nx + take
            i = take
            if this.nx == sha512_BlockSize {
                sha512_block(this.h, this.x, 0)
                this.nx = 0
            }
        }

        while i + sha512_BlockSize <= count {
            sha512_block(this.h, data, i)
            i = i + sha512_BlockSize
        }

        if i < count {
            let j = 0
            while i + j < count {
                this.x[j] = data[i + j] & 0xFF
                j = j + 1
            }
            this.nx = count - i
        }
        return count
    }

    // clone_digest copies the state so the caller can keep writing and
    // summing, the way Go's `*d0 = *d` does.  The byte buffer and the state
    // array are reference values in X, so both are copied element by
    // element.
    function clone_digest() -> sha512_Digest {
        let d = sha512_Digest(this.sz)
        let i = 0
        while i < 8 {
            d.h[i] = this.h[i]
            i = i + 1
        }
        i = 0
        while i < sha512_BlockSize {
            d.x[i] = this.x[i]
            i = i + 1
        }
        d.nx = this.nx
        d.len = this.len
        return d
    }

    // emit appends the digest words to `bytes` in big-endian order, stopping
    // at this variant's size: whole words first, then the high half of the
    // next word for SHA-512/224 (28 bytes = 3.5 words), exactly the prefix
    // of the 64-byte state that Go's `hash[:d.size]` selects.
    function emit(bytes: [integer]) -> [integer] {
        let words = this.sz / 8
        let i = 0
        while i < words {
            let v = this.h[i]
            bytes.push(sha512_lshr(v, 56) & 0xFF)
            bytes.push(sha512_lshr(v, 48) & 0xFF)
            bytes.push(sha512_lshr(v, 40) & 0xFF)
            bytes.push(sha512_lshr(v, 32) & 0xFF)
            bytes.push(sha512_lshr(v, 24) & 0xFF)
            bytes.push(sha512_lshr(v, 16) & 0xFF)
            bytes.push(sha512_lshr(v, 8) & 0xFF)
            bytes.push(v & 0xFF)
            i = i + 1
        }
        if this.sz % 8 != 0 {
            let v = this.h[words]
            bytes.push(sha512_lshr(v, 56) & 0xFF)
            bytes.push(sha512_lshr(v, 48) & 0xFF)
            bytes.push(sha512_lshr(v, 40) & 0xFF)
            bytes.push(sha512_lshr(v, 32) & 0xFF)
        }
        return bytes
    }

    // check_sum appends the SHA-512 padding (a 1 bit, zeros, then the
    // 128-bit big-endian message length in bits) to this digest.  Go's
    // checkSum does the same into a copy; the upper length word is always
    // zero, because len is 64 bits wide.
    function check_sum() {
        let rem = this.len % sha512_BlockSize
        let padlen = 0
        if rem < 112 {
            padlen = 112 - rem
        } else {
            padlen = sha512_BlockSize + 112 - rem
        }

        let pad: [integer] = []
        pad.push(0x80)
        let i = 1
        while i < padlen {
            pad.push(0)
            i = i + 1
        }
        pad.push(0)
        pad.push(0)
        pad.push(0)
        pad.push(0)
        pad.push(0)
        pad.push(0)
        pad.push(0)
        pad.push(0)
        let bits = this.len << 3
        pad.push(sha512_lshr(bits, 56) & 0xFF)
        pad.push(sha512_lshr(bits, 48) & 0xFF)
        pad.push(sha512_lshr(bits, 40) & 0xFF)
        pad.push(sha512_lshr(bits, 32) & 0xFF)
        pad.push(sha512_lshr(bits, 24) & 0xFF)
        pad.push(sha512_lshr(bits, 16) & 0xFF)
        pad.push(sha512_lshr(bits, 8) & 0xFF)
        pad.push(bits & 0xFF)
        this.write(pad, padlen + 16)
    }

    /// sum appends the current digest to `bytes` in big-endian order and
    /// returns the extended array, matching Go's Sum.  The digest is left
    /// unchanged so the caller can keep writing and summing.
    public function sum(bytes: [integer]) -> [integer] {
        let d = this.clone_digest()
        d.check_sum()
        d.emit(bytes)
        return bytes
    }
}

// ---- constructors and one-shot helpers ------------------------------------

/// new_digest returns a new Digest computing the SHA-512 hash.
export function sha512_new_digest() -> sha512_Digest {
    return sha512_Digest(sha512_Size)
}

/// new_384 returns a new Digest computing the SHA-384 hash.
export function sha512_new_384() -> sha512_Digest {
    return sha512_Digest(sha512_Size384)
}

/// new_512_224 returns a new Digest computing the SHA-512/224 hash.
export function sha512_new_512_224() -> sha512_Digest {
    return sha512_Digest(sha512_Size224)
}

/// new_512_256 returns a new Digest computing the SHA-512/256 hash.
export function sha512_new_512_256() -> sha512_Digest {
    return sha512_Digest(sha512_Size256)
}

/// sum512 returns the SHA-512 checksum of data[0:count] as a 64-byte array.
export function sha512_sum512(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha512_new_digest()
    h.write(data, count)
    return h.sum(out)
}

/// sum384 returns the SHA-384 checksum of data[0:count] as a 48-byte array.
export function sha512_sum384(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha512_new_384()
    h.write(data, count)
    return h.sum(out)
}

/// sum512_224 returns the SHA-512/224 checksum of data[0:count] as a
/// 28-byte array.
export function sha512_sum512_224(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha512_new_512_224()
    h.write(data, count)
    return h.sum(out)
}

/// sum512_256 returns the SHA-512/256 checksum of data[0:count] as a
/// 32-byte array.
export function sha512_sum512_256(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha512_new_512_256()
    h.write(data, count)
    return h.sum(out)
}
