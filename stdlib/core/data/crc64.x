// CRC-64 checksum helpers (Go hash/crc64): ISO (0xd800000000000000) and ECMA
// (0xc96c5795d7870f42) reflected polynomials, plus arbitrary reflected
// polynomial tables via MakeTable.  Results are signed 64-bit bit patterns
// (two's-complement interpretation of the unsigned CRC).

module crc64

import bytes
import limits

constant CRC64_ISO = 0
constant CRC64_ECMA = 1
constant CRC64_SIZE = 8
constant CRC64_ISO_POLY = -2882303761517117440
constant CRC64_ECMA_POLY = -3932672073523589310

function crc64_shift_right_logical(value: integer, count: integer) -> integer {
    if count <= 0 then { return value }
    return (value >> count) & (limits.INTEGER_MAX >> (count - 1))
}

function crc64_poly_from_selector(table: integer) -> integer {
    if table == 0 then { return CRC64_ISO_POLY }
    if table == 1 then { return CRC64_ECMA_POLY }
    return table
}

// Maps a table selector to its polynomial: 0/1 are ISO/ECMA, any other
// table value is treated as a reflected polynomial.
function crc64_poly(table: integer) -> integer {
    if table == 0 then { return 0xd800000000000000 }
    if table == 1 then { return 0xc96c5795d7870f42 }
    return table
}

function crc64_update_with_poly(crc: integer, data: Bytes, poly: integer) -> integer {
    let mutable value = crc ^ (0 - 1)
    let count = bytes.length(data)
    let mutable i = 0
    while i < count {
        let b = bytes.at(data, i) & 255
        value = value ^ b
        let mutable bit = 0
        while bit < 8 {
            if (value & 1) != 0 then {
                value = crc64_shift_right_logical(value, 1) ^ poly
            } else {
                value = crc64_shift_right_logical(value, 1)
            }
            bit += 1
        }
        i += 1
    }
    return value ^ (0 - 1)
}

function crc64_checksum(data: Bytes, table: integer = 0) -> integer {
    return crc64_update_with_poly(0, data, crc64_poly_from_selector(table))
}

// Update continues a previously computed CRC with additional data.
function crc64_update(crc: integer, data: Bytes, table: integer = 0) -> integer {
    return crc64_update_with_poly(crc, data, crc64_poly_from_selector(table))
}

// MakeTable maps a reflected polynomial to its selector code (0 = ISO,
// 1 = ECMA); any other polynomial is returned as its own table value and is
// accepted directly by crc64_checksum/crc64_update.
function crc64_make_table(poly: integer) -> integer {
    if poly == CRC64_ISO_POLY or (poly & 0xffffffffffffffff) == 0xd800000000000000 then { return 0 }
    if poly == CRC64_ECMA_POLY or (poly & 0xffffffffffffffff) == 0xc96c5795d7870f42 then { return 1 }
    return poly
}

// crc64_checksum_poly computes a CRC-64 using an arbitrary reflected polynomial.
function crc64_checksum_poly(data: Bytes, poly: integer) -> integer {
    return crc64_update_with_poly(0, data, poly)
}

function crc64_update_poly(crc: integer, data: Bytes, poly: integer) -> integer {
    return crc64_update_with_poly(crc, data, poly)
}

function crc64_new(crc: integer, table: integer = 0) -> integer {
    return crc
}
