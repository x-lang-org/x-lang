module std.hash.adler32

// Package adler32 implements the Adler-32 checksum.
// It is defined in RFC 1950: s1 is the sum of all bytes, s2 is the sum of all
// s1 values, both modulo 65521, with s1 initialized to 1 and s2 to zero.  The
// checksum is stored as s2*65536 + s1 in most-significant-byte first order.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/hash/adler32/adler32.go
//         (test tables: src/hash/adler32/adler32_test.go, `golden`)
// API map:
//   Size                    -> adler32_Size
//   New                     -> adler32.new_digest
//   Checksum                -> adler32.checksum         (data, count)
//   digest.Reset            -> adler32.Digest.reset
//   digest.Size             -> adler32.Digest.size
//   digest.BlockSize        -> adler32.Digest.block_size
//   digest.Write            -> adler32.Digest.write      (data, count) -> integer
//   digest.Sum32            -> adler32.Digest.sum32
//   digest.Sum              -> adler32.Digest.sum        (in: [integer]) -> [integer]
//   update / updateGeneric  -> adler32.update            (d, data, count)
//   AppendBinary, MarshalBinary, UnmarshalBinary, Clone
//                           -> deferred: they exist only to satisfy
//                              encoding.BinaryMarshaler / BinaryAppender /
//                              Cloner, which X has no interfaces for; the
//                              state encoding (`adl\x01` + 4 big-endian bytes)
//                              also needs a raw 0x01 string escape X lacks.
//
// Deviations:
//   * Go's hash.Hash32 interface does not exist in X.  New returns
//     adler32_Digest directly; the five methods Go guarantees through the
//     interface are present on the class.
//   * Go's New is exported as new_digest: `new` is a reserved word in X and
//     cannot follow a package qualifier (same reason as hash/crc32).
//   * Go returns uint32; X has no unsigned type, so checksums are `integer`
//     values holding the same 32-bit bit pattern.  Adler-32 values are always
//     below 2^32, so they are non-negative here.
//   * Go's []byte is `[integer]` (one element per byte, 0..255).  Arrays
//     cannot be sliced without a copy, so update/checksum/write take an
//     explicit count, matching std.hash.crc32's convention.
//   * Go's update chunks the input at nmax = 5552 bytes so the uint32 sums
//     cannot overflow before the modular reduction.  The chunking is kept
//     byte-for-byte; the result is identical for any input.
//   * updateSIMD is not ported: updateGeneric is the definition of the
//     checksum, and both paths produce identical results.
//   * The digest is a single packed integer (s2<<16 | s1) exactly as Go's
//     unexported `digest uint32`.

/// Size is the number of bytes an Adler-32 checksum occupies.
export const adler32_Size: integer = 4

// mod is the largest prime less than 65536.
const adler32_mod: integer = 65521

// nmax is the largest n such that the deferred uint32 sums cannot overflow:
// 255*n*(n+1)/2 + (n+1)*(mod-1) <= 2^32-1.  RFC 1950 mentions 5552.
const adler32_nmax: integer = 5552

// ---- core -----------------------------------------------------------------

/// adler32_update adds `data[0:count]` to the packed checksum `d`, one byte at
/// a time, reducing modulo 65521 after every nmax-byte chunk.  It is Go's
/// updateGeneric; the SIMD variant is semantically identical.
export function adler32_update(d: integer, data: [integer], count: integer) -> integer {
    let s1 = d & 0xFFFF
    let s2 = (d >> 16) & 0xFFFF
    let off = 0
    let remaining = count
    while remaining > 0 {
        let mut n = remaining
        if n > adler32_nmax {
            n = adler32_nmax
        }
        let end = off + n
        let i = off
        while i + 4 <= end {
            s1 = s1 + (data[i] & 0xFF)
            s2 = s2 + s1
            s1 = s1 + (data[i + 1] & 0xFF)
            s2 = s2 + s1
            s1 = s1 + (data[i + 2] & 0xFF)
            s2 = s2 + s1
            s1 = s1 + (data[i + 3] & 0xFF)
            s2 = s2 + s1
            i = i + 4
        }
        while i < end {
            s1 = s1 + (data[i] & 0xFF)
            s2 = s2 + s1
            i = i + 1
        }
        s1 = s1 % adler32_mod
        s2 = s2 % adler32_mod
        off = end
        remaining = remaining - n
    }
    return (s2 << 16) | s1
}

/// adler32_checksum returns the Adler-32 checksum of `data[0:count]`,
/// equivalent to Go's Checksum(data).
export function adler32_checksum(data: [integer], count: integer) -> integer {
    return adler32_update(1, data, count)
}

// ---- digest ---------------------------------------------------------------

/// Digest is a running Adler-32 checksum.  It mirrors Go's unexported digest
/// type, which satisfies hash.Hash32.
export class adler32_Digest {
    /// Packed state: low 16 bits are s1, high 16 bits are s2.
    public let mutable state: integer

    public new() {
        this.state = 1
    }

    /// write adds the data in `data[0:count]` to the running checksum.
    public function write(data: [integer], count: integer) -> integer {
        this.state = adler32_update(this.state, data, count)
        return count
    }

    /// sum32 returns the current checksum.
    public function sum32() -> integer {
        return this.state
    }

    /// sum appends the current checksum to `bytes` in big-endian order and
    /// returns the extended array, matching Go's Sum.
    public function sum(bytes: [integer]) -> [integer] {
        let v = this.state
        bytes.push(((v >> 24) & 0xFF))
        bytes.push(((v >> 16) & 0xFF))
        bytes.push(((v >> 8) & 0xFF))
        bytes.push((v & 0xFF))
        return bytes
    }

    /// reset discards the current state, returning the digest to its initial
    /// value (s1 = 1, s2 = 0).
    public function reset() {
        this.state = 1
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return 4
    }

    /// block_size returns the block size of the hash, always 4.
    public function block_size() -> integer {
        return 4
    }
}

/// adler32_new_digest returns a new Digest computing the Adler-32 checksum,
/// equivalent to Go's New.
export function adler32_new_digest() -> adler32_Digest {
    return adler32_Digest()
}
