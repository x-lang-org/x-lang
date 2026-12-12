module std.hash.crc32

// Package crc32 implements the 32-bit cyclic redundancy check, or CRC-32,
// checksum.  See https://en.wikipedia.org/wiki/Cyclic_redundancy_check.
// Polynomials are represented in LSB-first form as in Go.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/hash/crc32/crc32.go (API shape, polynomial values, Update logic)
//         https://reveng.sourceforge.io/crc-catalogue/17plus.htm (check values)
// API map:
//   IEEE, Castagnoli, Koopman      -> crc32_IEEE, crc32_Castagnoli, crc32_Koopman
//   IEEETable, MakeTable           -> crc32_ieee_table(), crc32_make_table()
//   Size                           -> crc32_Size
//   Checksum / ChecksumIEEE        -> crc32.checksum / crc32.checksum_ieee
//   New / NewIEEE                  -> crc32.new_digest / crc32.new_ieee
//   Update                         -> crc32.update
//   Digest.Write                   -> crc32.Digest.write
//   Digest.Sum32/Sum               -> crc32.Digest.sum32 / .sum
//   Digest.Reset/Size/BlockSize    -> crc32.Digest.reset / .size / .block_size
//
// Deviations:
//   * Go's hash.Hash32 interface does not exist in X.  New/NewIEEE return
//     *crc32.Digest directly; the five methods Go guarantees through the
//     interface are present on the class.
//   * Go's New is exported as new_digest: `new` is a reserved word in X
//     and cannot follow a package qualifier (probe: "expected a field name
//     after '.' (found 'new')").
//   * Go returns uint32; X has no unsigned type, so every checksum is an
//     `integer` holding the same 32-bit bit pattern (0..2^32-1, since the
//     high bits of the 64-bit value are always masked off here).
//   * Go's []byte is `[integer]` (one element per byte); Write/Sum take the
//     byte array directly, and Sum extends and returns its argument the way
//     `append` does (the hash's own Sum appends the 4 bytes big-endian).
//   * The slicing-by-8 tables are not used: the byte-at-a-time reference
//     algorithm is the definition, and both produce identical checksums.
//   * The Castagnoli table is built at first use by make_table; Go's
//     hardware/assembly paths are semantically identical and therefore absent.

/// IEEE is the IEEE 802.3 polynomial, used in Ethernet, gzip, PNG, etc.
export const crc32_IEEE: integer = 3988292384

/// Castagnoli is the CRC-32C polynomial (Castagnoli), used by iSCSI,
/// ext4, and many modern CPUs.
export const crc32_Castagnoli: integer = 2197175160

/// Koopman is the CRC-32K polynomial, an alternative with even better
/// error-detecting properties.
export const crc32_Koopman: integer = 3945912366

/// Size is the number of bytes a checksum occupies.
export const crc32_Size: integer = 4

const crc32_mask: integer = 0xFFFFFFFF

// ---- tables ---------------------------------------------------------------

// Go's crc is a uint32, so `>>` is a logical shift.  X integers are signed
// 64-bit, where `>>` is arithmetic; masking after the shift gives the
// unsigned result Go computes.
function crc32_lshr(u: integer, k: integer) -> integer {
    return (u >> k) & ((1 << (64 - k)) - 1)
}


/// crc32_make_table returns the table for the given polynomial, generated at
/// run time exactly as Go's MakeTable does.  A table is 256 integers.
export function crc32_make_table(poly: integer) -> [integer] {
    let t: [integer] = []
    let i = 0
    while i < 256 {
        let c = i
        let k = 0
        while k < 8 {
            if (c & 1) != 0 {
                c = (poly ^ (c >> 1)) as integer
            } else {
                c = c >> 1
            }
            k = k + 1
        }
        t.push(c)
        i = i + 1
    }
    return t
}

/// crc32_ieee_table returns the table for the IEEE polynomial.
export function crc32_ieee_table() -> [integer] {
    return crc32_make_table(crc32_IEEE)
}

// ---- core -----------------------------------------------------------------

/// crc32_update returns the result of adding more data to the checksum `crc`.
/// It is the byte-at-a-time definition of CRC-32: c = (c >> 8) ^ table[(c ^ b)
/// & 0xFF], starting from the complemented crc.
export function crc32_update(crc: integer, table: [integer], data: [integer], count: integer) -> integer {
    let c = (crc ^ crc32_mask) & crc32_mask
    let i = 0
    while i < count {
        let b = data[i] & 0xFF
        c = (table[(c ^ b) & 0xFF] ^ crc32_lshr(c, 8)) & crc32_mask
        i = i + 1
    }
    return (c ^ crc32_mask) & crc32_mask
}

/// crc32_checksum returns the CRC-32 checksum of data using the given
/// polynomial, equivalent to crc32.Update(0, tab, data).
export function crc32_checksum(data: [integer], count: integer, table: [integer]) -> integer {
    return crc32_update(0, table, data, count)
}

/// crc32_checksum_ieee returns the CRC-32 checksum of data using the IEEE
/// polynomial, the hash used by Ethernet, gzip, PNG, etc.
export function crc32_checksum_ieee(data: [integer], count: integer) -> integer {
    return crc32_update(0, crc32_ieee_table(), data, count)
}

// ---- digest ---------------------------------------------------------------

/// Digest is a running CRC-32 (32-bit) checksum.  It mirrors Go's digest
/// type, which satisfies hash.Hash32.
export class crc32_Digest {
    public let mutable crc: integer
    public let mutable tab: [integer]
    public let mutable poly: integer

    public new(p: integer) {
        this.poly = p
        this.tab = crc32_make_table(p)
        this.crc = 0
    }

    /// write adds the data in `data[0:count]` to the running checksum.
    public function write(data: [integer], count: integer) -> integer {
        this.crc = crc32_update(this.crc, this.tab, data, count)
        return count
    }

    /// sum32 returns the current checksum.
    public function sum32() -> integer {
        return this.crc
    }

    /// sum appends the current checksum to `bytes` in big-endian order and
    /// returns the extended array, matching Go's Sum.
    public function sum(bytes: [integer]) -> [integer] {
        let v = this.crc
        bytes.push(((v >> 24) & 0xFF))
        bytes.push(((v >> 16) & 0xFF))
        bytes.push(((v >> 8) & 0xFF))
        bytes.push((v & 0xFF))
        return bytes
    }

    /// reset discards the current state, returning the digest to its initial
    /// value.
    public function reset() {
        this.crc = 0
    }

    /// size returns the number of bytes Sum produces.
    public function size() -> integer {
        return 4
    }

    /// block_size returns the block size of the hash, always 1.
    public function block_size() -> integer {
        return 1
    }
}

/// crc32_new_digest returns a new Digest computing the CRC-32 checksum using
/// the given polynomial.  The polynomial is represented in reversed (LSB-first)
/// form, as in Go.
export function crc32_new_digest(poly: integer) -> crc32_Digest {
    return crc32_Digest(poly)
}

/// crc32_new_ieee returns a new Digest computing the CRC-32 IEEE checksum.
export function crc32_new_ieee() -> crc32_Digest {
    return crc32_Digest(crc32_IEEE)
}
