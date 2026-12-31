// SHA-256 message digest helpers (FIPS 180-4).
//
// Pure X implementation using 64-bit integer arithmetic and bitwise
// operations.  One-shot helpers digest/hex hash a complete Bytes value;
// incremental hashing uses init/update/final (with new/write/sum aliases).
// The 64-bit length field encodes the bit length modulo 2^64.

module sha256

import bytes
import hex

constant SHA256_SIZE = 32
constant SHA256_BLOCK_SIZE = 64
constant SHA256_HEX_SIZE = 64

record Sha256Hash {
    h: [integer],
    buffer: Bytes,
    total_bytes: integer,
}

// Initial hash values H0..H7 (FIPS 180-4 section 5.3.3).
function sha256_initial_words() -> [integer] {
    return [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    ]
}

// Round constants K0..K63 (FIPS 180-4 section 4.2.2).
function sha256_round_constants() -> [integer] {
    return [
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
}

function sha256_rotr32(value: integer, count: integer) -> integer {
    let v = value & 4294967295
    let r = count & 31
    if r == 0 then { return v }
    return ((v >> r) | (v << (32 - r))) & 4294967295
}

function sha256_read_u32_be(data: Bytes, offset: integer) -> integer {
    let b0 = bytes.at(data, offset) & 255
    let b1 = bytes.at(data, offset + 1) & 255
    let b2 = bytes.at(data, offset + 2) & 255
    let b3 = bytes.at(data, offset + 3) & 255
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function sha256_append_u32_be(out: Bytes, value: integer) {
    let v = value & 4294967295
    bytes.append(out, (v >> 24) & 255)
    bytes.append(out, (v >> 16) & 255)
    bytes.append(out, (v >> 8) & 255)
    bytes.append(out, v & 255)
}

// Adds count bytes to a 64-bit wrapping byte counter (two's-complement bit
// pattern semantics).
function sha256_add_bytes(total: integer, count: integer) -> integer {
    let lo_sum = (total & 4294967295) + (count & 4294967295)
    let lo = lo_sum & 4294967295
    let carry = lo_sum >> 32
    let hi_sum = ((total >> 32) & 4294967295) + ((count >> 32) & 4294967295) + carry
    let hi = hi_sum & 4294967295
    return (hi << 32) | lo
}

// Bit length of byte_count bytes modulo 2^64, returned as a signed 64-bit
// bit pattern.
function sha256_bit_length(byte_count: integer) -> integer {
    let lo = byte_count & 4294967295
    let hi = (byte_count >> 32) & 4294967295
    let out_lo = (lo << 3) & 4294967295
    let out_hi = ((hi << 3) | (lo >> 29)) & 4294967295
    return (out_hi << 32) | out_lo
}

// Appends the 8-byte big-endian bit length (modulo 2^64) for byte_count bytes.
function sha256_append_length(out: Bytes, byte_count: integer) {
    let bit_length = sha256_bit_length(byte_count)
    sha256_append_u32_be(out, (bit_length >> 32) & 4294967295)
    sha256_append_u32_be(out, bit_length & 4294967295)
}

function sha256_process_block(mutable state: Sha256Hash, data: Bytes, offset: integer) {
    let constants = sha256_round_constants()
    let mutable schedule: [integer] = []
    let mutable index = 0
    while index < 16 {
        schedule.push(sha256_read_u32_be(data, offset + index * 4))
        index += 1
    }
    while index < 64 {
        let x = schedule[index - 15]
        let y = schedule[index - 2]
        let s0 = sha256_rotr32(x, 7) ^ sha256_rotr32(x, 18) ^ (x >> 3)
        let s1 = sha256_rotr32(y, 17) ^ sha256_rotr32(y, 19) ^ (y >> 10)
        let next = (schedule[index - 16] + s0 + schedule[index - 7] + s1) & 4294967295
        schedule.push(next)
        index += 1
    }
    let mutable a = state.h[0]
    let mutable b = state.h[1]
    let mutable c = state.h[2]
    let mutable d = state.h[3]
    let mutable e = state.h[4]
    let mutable f = state.h[5]
    let mutable g = state.h[6]
    let mutable h = state.h[7]
    let mutable round = 0
    while round < 64 {
        let s1 = sha256_rotr32(e, 6) ^ sha256_rotr32(e, 11) ^ sha256_rotr32(e, 25)
        let ch = (e & f) ^ ((e ^ 4294967295) & g)
        let temp1 = (h + s1 + ch + constants[round] + schedule[round]) & 4294967295
        let s0 = sha256_rotr32(a, 2) ^ sha256_rotr32(a, 13) ^ sha256_rotr32(a, 22)
        let maj = (a & b) ^ (a & c) ^ (b & c)
        let temp2 = (s0 + maj) & 4294967295
        h = g
        g = f
        f = e
        e = (d + temp1) & 4294967295
        d = c
        c = b
        b = a
        a = (temp1 + temp2) & 4294967295
        round += 1
    }
    state.h[0] = (state.h[0] + a) & 4294967295
    state.h[1] = (state.h[1] + b) & 4294967295
    state.h[2] = (state.h[2] + c) & 4294967295
    state.h[3] = (state.h[3] + d) & 4294967295
    state.h[4] = (state.h[4] + e) & 4294967295
    state.h[5] = (state.h[5] + f) & 4294967295
    state.h[6] = (state.h[6] + g) & 4294967295
    state.h[7] = (state.h[7] + h) & 4294967295
}

function sha256_copy_words(words: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < words.length() {
        out.push(words[index])
        index += 1
    }
    return out
}

function sha256_new() -> Sha256Hash {
    return Sha256Hash(h: sha256_initial_words(), buffer: bytes.new(), total_bytes: 0)
}

function sha256_init() -> Sha256Hash {
    return sha256_new()
}

function sha256_reset(mutable state: Sha256Hash) {
    state.h = sha256_initial_words()
    state.buffer = bytes.new()
    state.total_bytes = 0
}

function sha256_clone(state: Sha256Hash) -> Sha256Hash {
    return Sha256Hash(
        h: sha256_copy_words(state.h),
        buffer: bytes.copy(state.buffer),
        total_bytes: state.total_bytes)
}

function sha256_update(mutable state: Sha256Hash, data: Bytes) -> integer {
    let count = bytes.length(data)
    if count == 0 then { return 0 }
    state.total_bytes = sha256_add_bytes(state.total_bytes, count)
    let mutable offset = 0
    if bytes.length(state.buffer) > 0 then {
        let buffered = bytes.length(state.buffer)
        let mutable take = 64 - buffered
        if take > count then { take = count }
        let mutable index = 0
        while index < take {
            bytes.append(state.buffer, bytes.at(data, index) & 255)
            index += 1
        }
        offset += take
        if bytes.length(state.buffer) == 64 then {
            sha256_process_block(state, state.buffer, 0)
            bytes.clear(state.buffer)
        }
    }
    while offset + 64 <= count {
        sha256_process_block(state, data, offset)
        offset += 64
    }
    while offset < count {
        bytes.append(state.buffer, bytes.at(data, offset) & 255)
        offset += 1
    }
    return count
}

function sha256_write(mutable state: Sha256Hash, data: Bytes) -> integer {
    return sha256_update(state, data)
}

function sha256_finalize(mutable state: Sha256Hash) -> Bytes {
    let total = state.total_bytes
    bytes.append(state.buffer, 128)
    while bytes.length(state.buffer) % 64 != 56 {
        bytes.append(state.buffer, 0)
    }
    sha256_append_length(state.buffer, total)
    let padded_length = bytes.length(state.buffer)
    let mutable offset = 0
    while offset < padded_length {
        sha256_process_block(state, state.buffer, offset)
        offset += 64
    }
    let out = bytes.new(SHA256_SIZE)
    let mutable index = 0
    while index < 8 {
        sha256_append_u32_be(out, state.h[index])
        index += 1
    }
    return out
}

// Returns the digest for the bytes written so far without modifying state.
function sha256_sum(state: Sha256Hash) -> Bytes {
    let mutable copy = sha256_clone(state)
    return sha256_finalize(copy)
}

function sha256_final(state: Sha256Hash) -> Bytes {
    return sha256_sum(state)
}

function sha256_final_hex(state: Sha256Hash) -> string {
    return hex.encode(sha256_sum(state))
}

function sha256_digest(data: Bytes) -> Bytes {
    let mutable state = sha256_new()
    sha256_update(state, data)
    return sha256_finalize(state)
}

function sha256_hex(data: Bytes) -> string {
    return hex.encode(sha256_digest(data))
}

function sha256_size() -> integer { return SHA256_SIZE }
function sha256_block_size() -> integer { return SHA256_BLOCK_SIZE }
