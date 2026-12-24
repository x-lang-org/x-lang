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

function crc32_checksum(data: Bytes, table: integer = 0) -> integer {
    if table == 1 then { return hash.crc32c(data) }
    if table == 2 then { return hash.crc32_koopman(data) }
    return hash.crc32(data)
}

function crc32_checksum_ieee(data: Bytes) -> integer {
    return hash.crc32(data)
}

function crc32_koopman_update(previous: integer, data: Bytes) -> integer {
    let count = bytes.length(data)
    let mutable crc = previous ^ 4294967295
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 3945912366
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ 4294967295
}

function crc32_update(crc: integer, data: Bytes, table: integer = 0) -> integer {
    if table == 1 then { return hash.crc32c_update(crc, data) }
    if table == 2 then { return crc32_koopman_update(crc, data) }
    return hash.crc32_update(crc, data)
}

function crc32_make_table(poly: integer) -> integer {
    if poly == 0x82f63b78 then { return 1 }
    if poly == 0xeb31d82e then { return 2 }
    return 0
}

function crc32_new(crc: integer, table: integer = 0) -> integer {
    return crc
}

function crc32_new_ieee() -> integer {
    return 0
}
