module std.hash.crc64

// Package crc64 implements the 64-bit cyclic redundancy check, or CRC-64,
// checksum.  See https://en.wikipedia.org/wiki/Cyclic_redundancy_check.
// Polynomials are represented in LSB-first form as in Go.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/hash/crc64/crc64.go (API shape, polynomial values, Update logic)
//         (test tables: src/hash/crc64/crc64_test.go, TestGolden)
// API map:
//   Size                            -> crc64_Size
//   ISO, ECMA                       -> crc64_ISO, crc64_ECMA
//   MakeTable                       -> crc64.make_table
//   Table                           -> [integer] (256 entries)
//   Update                          -> crc64.update
//   Checksum                        -> crc64.checksum
//   New                             -> crc64.new_digest
//   Digest.Write                    -> crc64.Digest.write
//   Digest.Sum64                    -> crc64.Digest.sum64
//   Digest.Sum                      -> crc64.Digest.sum
//   Digest.Reset/Size/BlockSize     -> crc64.Digest.reset / .size / .block_size
//   Digest.MarshalBinary and friends -> deferred: no encoding.BinaryMarshaler
//
// Deviations:
//   * Go's hash.Hash64 interface does not exist in X.  New returns
//     *crc64.Digest directly; the five methods Go guarantees through the
//     interface are present on the class.  MarshalBinary/AppendBinary/
//     UnmarshalBinary/Clone are Go 1.19+ conveniences that need the
//     encoding.BinaryMarshaler machinery and are not ported.
//   * Go's `New` is exported as `new_digest`: `new` is a reserved word in X
//     and cannot follow a package qualifier (same reason as hash/crc32).
//   * Go returns uint64; X has no unsigned type, so every checksum is an
//     `integer` holding the same 64-bit bit pattern.  Values at or above
//     2^63 are negative; compare them with crc64.u_lt/u_ge (or print them
//     with strconv.format_uint, which formats the bit pattern).
//   * Go's []byte is `[integer]` (one element per byte); Write/Sum take the
//     byte array directly, and Sum extends and returns its argument the way
//     `append` does (the hash's own Sum appends the 8 bytes big-endian).
//   * The slicing-by-8 tables are not used: the byte-at-a-time reference
//     algorithm is the definition, and both produce identical checksums.
//     Go's MakeTable returns a pointer into a prebuilt slicing table; this
//     implementation always builds the plain 256-entry table, which gives
//     the same Update results.

/// Size is the number of bytes a CRC-64 checksum occupies.
export const crc64_Size: integer = 8

/// ISO is the ISO polynomial, defined in ISO 3309 and used in HDLC.
export const crc64_ISO: integer = -2882303761517117440

/// ECMA is the ECMA polynomial, defined in ECMA 182.
export const crc64_ECMA: integer = -3932672073523589310

// Go's crc is a uint64, so `>>` is a logical shift.  X integers are signed
// 64-bit, where `>>` is arithmetic; masking after the shift gives the
// unsigned result Go computes.
function crc64_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

/// crc64_u_lt compares two checksums as unsigned 64-bit values.
export function crc64_u_lt(a: integer, b: integer) -> boolean {
    let min_int = (0 - 9223372036854775807) - 1
    return (a ^ min_int) < (b ^ min_int)
}

// ---- tables ---------------------------------------------------------------

/// crc64_make_table returns the table for the given polynomial, generated at
/// run time exactly as Go's MakeTable does.  A table is 256 integers.
export function crc64_make_table(poly: integer) -> [integer] {
    let t: [integer] = []
    let i = 0
    while i < 256 {
        let c = i
        let k = 0
        while k < 8 {
            if (c & 1) != 0 {
                c = poly ^ crc64_lshr(c, 1)
            } else {
                c = crc64_lshr(c, 1)
            }
            k = k + 1
        }
        t.push(c)
        i = i + 1
    }
    return t
}

// ---- core -----------------------------------------------------------------

/// crc64_update returns the result of adding the bytes in `data[0:count]` to
/// the checksum `crc`.  It is the byte-at-a-time definition of CRC-64:
/// c = table[(c ^ b) & 0xFF] ^ (c >> 8), starting from the complemented crc.
export function crc64_update(crc: integer, table: [integer], data: [integer], count: integer) -> integer {
    let c = ~crc
    let i = 0
    while i < count {
        let b = data[i] & 0xFF
        let idx = (c ^ b) & 0xFF
        c = table[idx] ^ crc64_lshr(c, 8)
        i = i + 1
    }
    return ~c
}

/// crc64_checksum returns the CRC-64 checksum of `data[0:count]` using the
/// given polynomial table, equivalent to crc64.Update(0, tab, data).
export function crc64_checksum(data: [integer], count: integer, table: [integer]) -> integer {
    return crc64_update(0, table, data, count)
}

// ---- digest ---------------------------------------------------------------

/// Digest is a running CRC-64 checksum.  It mirrors Go's digest type, which
/// satisfies hash.Hash64.
export class crc64_Digest {
    public let mutable crc: integer
    public let mutable tab: [integer]

    public new(table: [integer]) {
        this.crc = 0
        this.tab = table
    }

    /// write adds the data in `data[0:count]` to the running checksum.
    public function write(data: [integer], count: integer) -> integer {
        this.crc = crc64_update(this.crc, this.tab, data, count)
        return count
    }

    /// sum64 returns the current checksum.
    public function sum64() -> integer {
        return this.crc
    }

    /// sum appends the current checksum to `bytes` in big-endian order and
    /// returns the extended array, matching Go's Sum.
    public function sum(bytes: [integer]) -> [integer] {
        let v = this.crc
        bytes.push(crc64_lshr(v, 56) & 0xFF)
        bytes.push(crc64_lshr(v, 48) & 0xFF)
        bytes.push(crc64_lshr(v, 40) & 0xFF)
        bytes.push(crc64_lshr(v, 32) & 0xFF)
        bytes.push(crc64_lshr(v, 24) & 0xFF)
        bytes.push(crc64_lshr(v, 16) & 0xFF)
        bytes.push(crc64_lshr(v, 8) & 0xFF)
        bytes.push(v & 0xFF)
        return bytes
    }

    /// reset discards the current state, returning the digest to its initial
    /// value.
    public function reset() {
        this.crc = 0
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return 8
    }

    /// block_size returns the block size of the hash, always 1.
    public function block_size() -> integer {
        return 1
    }
}

/// crc64_new_digest returns a new Digest computing the CRC-64 checksum using
/// the polynomial represented by the table.  Its sum method lays the value
/// out in big-endian byte order, as in Go.
export function crc64_new_digest(table: [integer]) -> crc64_Digest {
    return crc64_Digest(table)
}
