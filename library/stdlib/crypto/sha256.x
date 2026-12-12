module std.crypto.sha256

// Package sha256 implements the SHA-224 and SHA-256 hash algorithms as
// defined in FIPS 180-4.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/crypto/sha256/sha256.go (public API: Size, Size224,
//         BlockSize, New, New224, Sum256, Sum224)
//         src/crypto/internal/fips140/sha256/sha256.go (Digest state,
//         Reset, Write buffering, Sum, checkSum padding, initial values)
//         src/crypto/internal/fips140/sha256/sha256block.go (K table and
//         the compression function)
//         (test tables: src/crypto/sha256/sha256_test.go, TestGolden)
// API map:
//   Size                            -> sha256_Size
//   Size224                         -> sha256_Size224
//   BlockSize                       -> sha256_BlockSize
//   New                             -> sha256.new_digest
//   New224                          -> sha256.new_224
//   Sum256                          -> sha256.sum256
//   Sum224                          -> sha256.sum224
//   Digest.Write                    -> sha256.Digest.write
//   Digest.Sum                      -> sha256.Digest.sum
//   Digest.Reset/Size/BlockSize     -> sha256.Digest.reset / .size / .block_size
//   Digest.MarshalBinary and friends -> deferred: no encoding.BinaryMarshaler
//
// Deviations:
//   * Go's hash.Hash interface does not exist in X.  New/New224 return
//     *sha256.Digest directly; every method Go guarantees through the
//     interface is present on the class.
//   * Go's `New` is exported as `new_digest`: `new` is a reserved word in X
//     and cannot follow a package qualifier (same reason as hash/crc32).
//   * Go returns [Size]byte / [Size224]byte from Sum256 / Sum224.  X has no
//     fixed-size array return, so both return a [integer] byte array of
//     exactly 32 or 28 elements.
//   * Go's []byte is `[integer]` (one element per byte); Write/Sum take the
//     byte array directly, and Sum extends and returns its argument the way
//     `append` does (the hash's own Sum appends the digest bytes
//     big-endian).  `count` is len(data), spelled explicitly because X
//     arrays carry no slice headers.
//   * The 64-bit message length is a signed integer here: lengths up to
//     2^60-1 are exact, and beyond that the shift into the padding wraps
//     modulo 2^64 exactly as Go's uint64 does.
//   * MarshalBinary/AppendBinary/UnmarshalBinary/Clone are Go 1.19+
//     conveniences layered on the fips140 state; they serialize the
//     in-memory struct layout, which X does not share, so they are not
//     ported.  Sum already copies the digest the way Go's `d0 := *d` does,
//     which is the observable behaviour those tests exercise.
//   * The blocks are processed one at a time.  Go batches up to 64 KiB per
//     block() call for the assembly paths; the result is identical.

/// Size is the size of a SHA-256 checksum in bytes.
export const sha256_Size: integer = 32

/// Size224 is the size of a SHA-224 checksum in bytes.
export const sha256_Size224: integer = 28

/// BlockSize is the block size of SHA-256 and SHA-224 in bytes.
export const sha256_BlockSize: integer = 64

const sha256_mask32: integer = 0xFFFFFFFF

// Initial hash values, FIPS 180-4 section 5.3.3 (SHA-256) and 5.3.4
// (SHA-224).
const sha256_init0: integer = 0x6A09E667
const sha256_init1: integer = 0xBB67AE85
const sha256_init2: integer = 0x3C6EF372
const sha256_init3: integer = 0xA54FF53A
const sha256_init4: integer = 0x510E527F
const sha256_init5: integer = 0x9B05688C
const sha256_init6: integer = 0x1F83D9AB
const sha256_init7: integer = 0x5BE0CD19

const sha256_init0_224: integer = 0xC1059ED8
const sha256_init1_224: integer = 0x367CD507
const sha256_init2_224: integer = 0x3070DD17
const sha256_init3_224: integer = 0xF70E5939
const sha256_init4_224: integer = 0xFFC00B31
const sha256_init5_224: integer = 0x68581511
const sha256_init6_224: integer = 0x64F98FA7
const sha256_init7_224: integer = 0xBEFA4FA4

/// sha256_K is the round-constant table from FIPS 180-4 section 4.2.2,
/// copied verbatim from Go's _K.  Changing any value changes every digest.
const sha256_K: [integer] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5,
    0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
    0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
    0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
    0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
    0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
]

// ---- 32-bit helpers -------------------------------------------------------

// Go's digest works on uint32, so `>>` is a logical shift.  X integers are
// signed 64-bit, where `>>` is arithmetic; masking after the shift gives the
// unsigned result Go computes.
function sha256_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// sha256_rotr is bits.RotateLeft32(x, -n) for 0 < n < 32.  The left half
// comes back through the low 32 bits of the shifted value.
function sha256_rotr(x: integer, n: integer) -> integer {
    let r = sha256_lshr(x, n) | ((x << (32 - n)) & sha256_mask32)
    return r & sha256_mask32
}

// ---- compression function -------------------------------------------------

// sha256_block applies one 64-byte block of p, starting at `off`, to the
// eight state words in h.  It is Go's blockGeneric with the uint32
// arithmetic made explicit: every addition is reduced modulo 2^32.
function sha256_block(h: [integer], p: [integer], off: integer) {
    let w: [integer] = []
    let i = 0
    while i < 64 {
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
    while i < 64 {
        if i < 16 {
            let j = off + i * 4
            w[i] = (((p[j] & 0xFF) << 24)
                | ((p[j + 1] & 0xFF) << 16)
                | ((p[j + 2] & 0xFF) << 8)
                | (p[j + 3] & 0xFF)) & sha256_mask32
        } else {
            let v1 = w[i - 2]
            let s1 = sha256_rotr(v1, 17) ^ sha256_rotr(v1, 19) ^ sha256_lshr(v1, 10)
            let v2 = w[i - 15]
            let s0 = sha256_rotr(v2, 7) ^ sha256_rotr(v2, 18) ^ sha256_lshr(v2, 3)
            w[i] = (s1 + w[i - 7] + s0 + w[i - 16]) & sha256_mask32
        }

        let e_rot = sha256_rotr(ee, 6) ^ sha256_rotr(ee, 11) ^ sha256_rotr(ee, 25)
        let ch = (ee & ff) ^ ((~ee) & gg)
        let t1 = (hh + e_rot + ch + sha256_K[i] + w[i]) & sha256_mask32

        let a_rot = sha256_rotr(aa, 2) ^ sha256_rotr(aa, 13) ^ sha256_rotr(aa, 22)
        let maj = (aa & bb) ^ (aa & cc) ^ (bb & cc)
        let t2 = (a_rot + maj) & sha256_mask32

        hh = gg
        gg = ff
        ff = ee
        ee = (dd + t1) & sha256_mask32
        dd = cc
        cc = bb
        bb = aa
        aa = (t1 + t2) & sha256_mask32
        i = i + 1
    }

    h[0] = (h[0] + aa) & sha256_mask32
    h[1] = (h[1] + bb) & sha256_mask32
    h[2] = (h[2] + cc) & sha256_mask32
    h[3] = (h[3] + dd) & sha256_mask32
    h[4] = (h[4] + ee) & sha256_mask32
    h[5] = (h[5] + ff) & sha256_mask32
    h[6] = (h[6] + gg) & sha256_mask32
    h[7] = (h[7] + hh) & sha256_mask32
}

// ---- digest ---------------------------------------------------------------

/// Digest is a SHA-224 or SHA-256 hash.  It mirrors Go's Digest, which
/// satisfies hash.Hash.
export class sha256_Digest {
    public let mutable h: [integer]
    public let mutable x: [integer]
    public let mutable nx: integer
    public let mutable len: integer
    public let mutable is224: boolean

    public new(short: boolean) {
        this.h = [] as [integer]
        let i = 0
        while i < 8 {
            this.h.push(0)
            i = i + 1
        }
        this.x = [] as [integer]
        i = 0
        while i < sha256_BlockSize {
            this.x.push(0)
            i = i + 1
        }
        this.nx = 0
        this.len = 0
        this.is224 = short
        this.reset()
    }

    /// reset discards the current state, returning the digest to its initial
    /// value (the SHA-224 or SHA-256 initial hash value, per FIPS 180-4).
    public function reset() {
        if this.is224 {
            this.h[0] = sha256_init0_224
            this.h[1] = sha256_init1_224
            this.h[2] = sha256_init2_224
            this.h[3] = sha256_init3_224
            this.h[4] = sha256_init4_224
            this.h[5] = sha256_init5_224
            this.h[6] = sha256_init6_224
            this.h[7] = sha256_init7_224
        } else {
            this.h[0] = sha256_init0
            this.h[1] = sha256_init1
            this.h[2] = sha256_init2
            this.h[3] = sha256_init3
            this.h[4] = sha256_init4
            this.h[5] = sha256_init5
            this.h[6] = sha256_init6
            this.h[7] = sha256_init7
        }
        this.nx = 0
        this.len = 0
    }

    /// size returns the number of bytes Sum produces: 28 for SHA-224, 32 for
    /// SHA-256.
    public function size() -> integer {
        if this.is224 {
            return sha256_Size224
        }
        return sha256_Size
    }

    /// block_size returns the block size of the hash, always 64.
    public function block_size() -> integer {
        return sha256_BlockSize
    }

    /// write adds the bytes in data[0:count] to the running hash and returns
    /// count (Go's Write, whose error is always nil here).  Partial blocks
    /// are buffered across calls, exactly like Go's digest.
    public function write(data: [integer], count: integer) -> integer {
        this.len = this.len + count
        let i = 0

        if this.nx > 0 {
            let room = sha256_BlockSize - this.nx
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
            if this.nx == sha256_BlockSize {
                sha256_block(this.h, this.x, 0)
                this.nx = 0
            }
        }

        while i + sha256_BlockSize <= count {
            sha256_block(this.h, data, i)
            i = i + sha256_BlockSize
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
    // summing, the way Go's `d0 := *d` does.  The byte buffer and the state
    // array are reference values in X, so both are copied element by
    // element.
    function clone_digest() -> sha256_Digest {
        let d = sha256_Digest(this.is224)
        let i = 0
        while i < 8 {
            d.h[i] = this.h[i]
            i = i + 1
        }
        i = 0
        while i < sha256_BlockSize {
            d.x[i] = this.x[i]
            i = i + 1
        }
        d.nx = this.nx
        d.len = this.len
        return d
    }

    // emit appends the digest words to `bytes` in big-endian order.
    // SHA-224 stops after h[6]; SHA-256 writes all eight words.
    function emit(bytes: [integer]) -> [integer] {
        let words = 8
        if this.is224 {
            words = 7
        }
        let i = 0
        while i < words {
            let v = this.h[i]
            bytes.push((v >> 24) & 0xFF)
            bytes.push((v >> 16) & 0xFF)
            bytes.push((v >> 8) & 0xFF)
            bytes.push(v & 0xFF)
            i = i + 1
        }
        return bytes
    }

    // check_sum appends the SHA-256 padding (a 1 bit, zeros, then the
    // 64-bit big-endian message length in bits) to this digest.  Go's
    // checkSum does the same into a copy.
    function check_sum() {
        let rem = this.len % sha256_BlockSize
        let padlen = 0
        if rem < 56 {
            padlen = 56 - rem
        } else {
            padlen = sha256_BlockSize + 56 - rem
        }

        let pad: [integer] = []
        pad.push(0x80)
        let i = 1
        while i < padlen {
            pad.push(0)
            i = i + 1
        }
        let bits = this.len << 3
        pad.push(sha256_lshr(bits, 56) & 0xFF)
        pad.push(sha256_lshr(bits, 48) & 0xFF)
        pad.push(sha256_lshr(bits, 40) & 0xFF)
        pad.push(sha256_lshr(bits, 32) & 0xFF)
        pad.push(sha256_lshr(bits, 24) & 0xFF)
        pad.push(sha256_lshr(bits, 16) & 0xFF)
        pad.push(sha256_lshr(bits, 8) & 0xFF)
        pad.push(bits & 0xFF)
        this.write(pad, padlen + 8)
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

/// new_digest returns a new Digest computing the SHA-256 hash.
export function sha256_new_digest() -> sha256_Digest {
    return sha256_Digest(false)
}

/// new_224 returns a new Digest computing the SHA-224 hash.
export function sha256_new_224() -> sha256_Digest {
    return sha256_Digest(true)
}

/// sum256 returns the SHA-256 checksum of data[0:count] as a 32-byte array.
export function sha256_sum256(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha256_new_digest()
    h.write(data, count)
    return h.sum(out)
}

/// sum224 returns the SHA-224 checksum of data[0:count] as a 28-byte array.
export function sha256_sum224(data: [integer], count: integer) -> [integer] {
    let out: [integer] = []
    let h = sha256_new_224()
    h.write(data, count)
    return h.sum(out)
}
