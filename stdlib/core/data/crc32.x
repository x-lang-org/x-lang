// CRC-32 helpers (Go hash/crc32 semantics): IEEE, Castagnoli (CRC-32C) and
// Koopman polynomials with incremental updates backed by hash.x.

module crc32

import bytes
import hash

constant CRC32_IEEE = 0
constant CRC32_CASTAGNOLI = 1
constant CRC32_KOOPMAN = 2
constant CRC32_SIZE = 4
constant CRC32_IEEE_TABLE = 0
constant CRC32_CASTAGNOLI_TABLE = 1
constant CRC32_KOOPMAN_TABLE = 2

// Go hash/crc32 semantics: only the three well-known table selectors
// (0 = IEEE, 1 = Castagnoli, 2 = Koopman) are recognized; any other selector
// falls back to the IEEE table, matching crc32.make_table's 0 return for
// unknown polynomials.
function crc32_checksum(data: Bytes, table: integer = 0) -> integer {
    if table == 1 then { return hash.crc32c(data) }
    if table == 2 then { return hash.crc32_koopman(data) }
    return hash.crc32(data)
}

function crc32_checksum_ieee(data: Bytes) -> integer {
    return hash.crc32(data)
}

// Reflected CRC-32 step with an arbitrary 32-bit polynomial (used for tables
// made with crc32.make_table for polynomials other than the three constants).
function crc32_update_with_poly(crc: integer, data: Bytes, poly: integer) -> integer {
    let masked_poly = poly & 4294967295
    let mutable value = (crc ^ 4294967295) & 4294967295
    let count = bytes.length(data)
    let mutable index = 0
    while index < count {
        value = value ^ (bytes.at(data, index) & 255)
        let mutable bit = 0
        while bit < 8 {
            if (value & 1) != 0 then {
                value = (value >> 1) ^ masked_poly
            } else {
                value = value >> 1
            }
            bit += 1
        }
        index += 1
    }
    return (value ^ 4294967295) & 4294967295
}

function crc32_checksum_poly(data: Bytes, poly: integer) -> integer {
    return crc32_update_with_poly(0, data, poly)
}

function crc32_koopman_update(previous: integer, data: Bytes) -> integer {
    return crc32_update_with_poly(previous, data, 0xeb31d82e)
}

function crc32_update(crc: integer, data: Bytes, table: integer = 0) -> integer {
    if table == 1 then { return hash.crc32c_update(crc, data) }
    if table == 2 then { return crc32_koopman_update(crc, data) }
    return hash.crc32_update(crc, data)
}

// Maps a reflected polynomial to a table selector: the three well-known
// polynomials keep their 0/1/2 selector ids; any other polynomial maps to 0
// (IEEE), matching Go's crc32.MakeTable returning the IEEE table for unknown
// polynomials.
function crc32_make_table(poly: integer) -> integer {
    let masked = poly & 4294967295
    if masked == 0x82f63b78 then { return 1 }
    if masked == 0xeb31d82e then { return 2 }
    return 0
}

function crc32_new(crc: integer, table: integer = 0) -> integer {
    return crc
}

function crc32_new_ieee() -> integer {
    return 0
}
