// X standard library: non-cryptographic checksums and hashes (module hash)
//
// These functions are deterministic, data-independent of platform endianness,
// and are not suitable for security purposes.  Results wider than 63 bits are
// returned as signed 64-bit bit patterns (the two's-complement interpretation
// of the unsigned value).

module hash

import limits
import math

function hash_shift_right_logical(value: integer, bits: integer) -> integer {
    if bits <= 0 then {
        return value
    }
    return (value >> bits) & (limits.INTEGER_MAX >> (bits - 1))
}

// CRC-32/ISO-HDLC (reflected polynomial 0xEDB88320), result 0..2^32-1.
function hash_crc32(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = 4294967295
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 3988292384
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ 4294967295
}

// Adler-32, result 0..2^32-1.
function hash_adler32(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable a = 1
    let mutable b = 0
    let mutable index = 0
    while index < count {
        a = (a + _runtime_bytes_get(data, index)) % 65521
        b = (b + a) % 65521
        index += 1
    }
    return (b << 16) | a
}

// FNV-1a 32-bit, result 0..2^32-1.
function hash_fnv1a_32(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable state = 2166136261
    let mutable index = 0
    while index < count {
        state = state ^ _runtime_bytes_get(data, index)
        state = (state * 16777619) & 4294967295
        index += 1
    }
    return state
}

// FNV-1a 64-bit returned as a signed 64-bit bit pattern.
function hash_fnv1a_64(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable state = -3750763034362895579
    let mutable index = 0
    while index < count {
        state = state ^ _runtime_bytes_get(data, index)
        state = math.wrapping_mul(state, 1099511628211)
        index += 1
    }
    return state
}

// CRC-64/XZ (reflected polynomial 0xC96C5795D7870F42), signed bit pattern.
function hash_crc64(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = -1
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = hash_shift_right_logical(crc, 1) ^ (-3932672073523589310)
            } else {
                crc = hash_shift_right_logical(crc, 1)
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ (-1)
}

// General non-cryptographic 64-bit hash: FNV-1a 64 followed by the MurmurHash3
// 64-bit finalizer.
function hash_bytes(data: Bytes) -> integer {
    let mutable state = hash_fnv1a_64(data)
    state = state ^ hash_shift_right_logical(state, 33)
    state = math.wrapping_mul(state, -49064778989728563)
    state = state ^ hash_shift_right_logical(state, 33)
    state = math.wrapping_mul(state, -4265267296055464877)
    state = state ^ hash_shift_right_logical(state, 33)
    return state
}

// CRC-32C (Castagnoli, reflected polynomial 0x82F63B78), result 0..2^32-1.
function hash_crc32c(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = 4294967295
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 2197175160
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ 4294967295
}

// CRC-32K (Koopman, reflected polynomial 0xEB31D82E), result 0..2^32-1.
function hash_crc32_koopman(data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = 4294967295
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

// Incremental CRC-32/ISO-HDLC update from a previous CRC value.
function hash_crc32_update(previous: integer, data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = previous ^ 4294967295
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 3988292384
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ 4294967295
}

// Incremental CRC-32C update from a previous CRC value.
function hash_crc32c_update(previous: integer, data: Bytes) -> integer {
    let count = _runtime_bytes_length(data)
    let mutable crc = previous ^ 4294967295
    let mutable index = 0
    while index < count {
        crc = crc ^ _runtime_bytes_get(data, index)
        let mutable bit = 0
        while bit < 8 {
            if (crc & 1) != 0 then {
                crc = (crc >> 1) ^ 2197175160
            } else {
                crc = crc >> 1
            }
            bit += 1
        }
        index += 1
    }
    return crc ^ 4294967295
}
