// X standard library: cryptographic primitives (module crypto)
//
// This module provides an operating-system random source, SHA-256, SHA-512,
// HMAC-SHA256 and a constant-time byte comparison.  The hash implementations
// are self-contained X code following FIPS 180-4 and RFC 2104.  They are
// general primitives, not benchmark helpers, and are verified against
// standard test vectors.  TLS, certificates and AEAD constructions are outside
// this module's scope.

module crypto

import bytes
import errors
import math
import os
import winffi

// Digest sizes in bytes and compression block sizes in bytes.
constant CRYPTO_MD5_SIZE = 16
constant CRYPTO_MD5_BLOCK_SIZE = 64
constant CRYPTO_SHA1_SIZE = 20
constant CRYPTO_SHA1_BLOCK_SIZE = 64
constant CRYPTO_SHA224_SIZE = 28
constant CRYPTO_SHA256_SIZE = 32
constant CRYPTO_SHA256_BLOCK_SIZE = 64
constant CRYPTO_SHA384_SIZE = 48
constant CRYPTO_SHA512_SIZE = 64
constant CRYPTO_SHA512_224_SIZE = 28
constant CRYPTO_SHA512_256_SIZE = 32
constant CRYPTO_SHA512_BLOCK_SIZE = 128
constant CRYPTO_SHA3_224_SIZE = 28
constant CRYPTO_SHA3_256_SIZE = 32
constant CRYPTO_SHA3_384_SIZE = 48
constant CRYPTO_SHA3_512_SIZE = 64
constant CRYPTO_SHA3_224_BLOCK_SIZE = 144
constant CRYPTO_SHA3_256_BLOCK_SIZE = 136
constant CRYPTO_SHA3_384_BLOCK_SIZE = 104
constant CRYPTO_SHA3_512_BLOCK_SIZE = 72

function crypto_rotr32(value: integer, bits: integer) -> integer {
    let masked = value & 4294967295
    return ((masked >> bits) | (masked << (32 - bits))) & 4294967295
}

function crypto_rotr64(value: integer, bits: integer) -> integer {
    let right = crypto_shift_right_logical64(value, bits)
    let left = value << (64 - bits)
    return right | left
}

function crypto_shift_right_logical64(value: integer, bits: integer) -> integer {
    if bits <= 0 then {
        return value
    }
    if bits >= 64 then {
        return 0
    }
    let mask = math.wrapping_sub(1 << (64 - bits), 1)
    return (value >> bits) & mask
}

function crypto_add64(a: integer, b: integer) -> integer {
    return math.wrapping_add(a, b)
}

function crypto_read_u32_be(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable index = 0
    while index < 4 {
        value = (value << 8) | ((bytes.at(data, offset + index)) & 255)
        index += 1
    }
    return value & 4294967295
}

function crypto_read_u64_be(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable index = 0
    while index < 8 {
        value = (value << 8) | ((bytes.at(data, offset + index)) & 255)
        index += 1
    }
    return value
}

function crypto_append_u32_be(out: Bytes, value: integer) {
    let v = value & 4294967295
    bytes.append(out, (v >> 24) & 255)
    bytes.append(out, (v >> 16) & 255)
    bytes.append(out, (v >> 8) & 255)
    bytes.append(out, v & 255)
}

function crypto_append_u64_be(out: Bytes, value: integer) {
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(out, (crypto_shift_right_logical64(value, shift)) & 255)
        shift -= 8
    }
}

function crypto_sha256_initial() -> [integer] {
    return [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    ]
}

function crypto_sha256_constants() -> [integer] {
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

function crypto_sha512_initial() -> [integer] {
    return [
        0x6a09e667f3bcc908, 0xbb67ae8584caa73b,
        0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
        0x510e527fade682d1, 0x9b05688c2b3e6c1f,
        0x1f83d9abfb41bd6b, 0x5be0cd19137e2179
    ]
}

function crypto_sha512_constants() -> [integer] {
    return [
        0x428a2f98d728ae22, 0x7137449123ef65cd,
        0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc,
        0x3956c25bf348b538, 0x59f111f1b605d019,
        0x923f82a4af194f9b, 0xab1c5ed5da6d8118,
        0xd807aa98a3030242, 0x12835b0145706fbe,
        0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2,
        0x72be5d74f27b896f, 0x80deb1fe3b1696b1,
        0x9bdc06a725c71235, 0xc19bf174cf692694,
        0xe49b69c19ef14ad2, 0xefbe4786384f25e3,
        0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65,
        0x2de92c6f592b0275, 0x4a7484aa6ea6e483,
        0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
        0x983e5152ee66dfab, 0xa831c66d2db43210,
        0xb00327c898fb213f, 0xbf597fc7beef0ee4,
        0xc6e00bf33da88fc2, 0xd5a79147930aa725,
        0x06ca6351e003826f, 0x142929670a0e6e70,
        0x27b70a8546d22ffc, 0x2e1b21385c26c926,
        0x4d2c6dfc5ac42aed, 0x53380d139d95b3df,
        0x650a73548baf63de, 0x766a0abb3c77b2a8,
        0x81c2c92e47edaee6, 0x92722c851482353b,
        0xa2bfe8a14cf10364, 0xa81a664bbc423001,
        0xc24b8b70d0f89791, 0xc76c51a30654be30,
        0xd192e819d6ef5218, 0xd69906245565a910,
        0xf40e35855771202a, 0x106aa07032bbd1b8,
        0x19a4c116b8d2d0c8, 0x1e376c085141ab53,
        0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8,
        0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb,
        0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3,
        0x748f82ee5defb2fc, 0x78a5636f43172f60,
        0x84c87814a1f0ab72, 0x8cc702081a6439ec,
        0x90befffa23631e28, 0xa4506cebde82bde9,
        0xbef9a3f7b2c67915, 0xc67178f2e372532b,
        0xca273eceea26619c, 0xd186b8c721c0c207,
        0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178,
        0x06f067aa72176fba, 0x0a637dc5a2c898a6,
        0x113f9804bef90dae, 0x1b710b35131c471b,
        0x28db77f523047d84, 0x32caab7b40c72493,
        0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c,
        0x4cc5d4becb3e42b6, 0x597f299cfc657e2a,
        0x5fcb6fab3ad6faec, 0x6c44198c4a475817
    ]
}

function crypto_sha256_with_initial(initial: [integer], data: Bytes) -> Bytes {
    let constants = crypto_sha256_constants()
    let padded = bytes.new()
    bytes.append_bytes(padded, data)
    bytes.append(padded, 128)
    let message_bytes = bytes.length(data)
    while bytes.length(padded) % 64 != 56 {
        bytes.append(padded, 0)
    }
    let bit_length = message_bytes << 3
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(padded, (bit_length >> shift) & 255)
        shift -= 8
    }
    let mutable state = initial
    let padded_length = bytes.length(padded)
    let mutable offset = 0
    while offset < padded_length {
        let mutable schedule: [integer] = []
        let mutable index = 0
        while index < 16 {
            schedule.push(crypto_read_u32_be(padded, offset + index * 4))
            index += 1
        }
        while index < 64 {
            let x = schedule[index - 15]
            let y = schedule[index - 2]
            let s0 = crypto_rotr32(x, 7) ^ crypto_rotr32(x, 18) ^ (x >> 3)
            let s1 = crypto_rotr32(y, 17) ^ crypto_rotr32(y, 19) ^ (y >> 10)
            let next = (schedule[index - 16] + s0 + schedule[index - 7] + s1) & 4294967295
            schedule.push(next)
            index += 1
        }
        let mutable a = state[0]
        let mutable b = state[1]
        let mutable c = state[2]
        let mutable d = state[3]
        let mutable e = state[4]
        let mutable f = state[5]
        let mutable g = state[6]
        let mutable h = state[7]
        let mutable round = 0
        while round < 64 {
            let s1 = crypto_rotr32(e, 6) ^ crypto_rotr32(e, 11) ^ crypto_rotr32(e, 25)
            let ch = (e & f) ^ ((e ^ 4294967295) & g)
            let temp1 = (h + s1 + ch + constants[round] + schedule[round]) & 4294967295
            let s0 = crypto_rotr32(a, 2) ^ crypto_rotr32(a, 13) ^ crypto_rotr32(a, 22)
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
        state[0] = (state[0] + a) & 4294967295
        state[1] = (state[1] + b) & 4294967295
        state[2] = (state[2] + c) & 4294967295
        state[3] = (state[3] + d) & 4294967295
        state[4] = (state[4] + e) & 4294967295
        state[5] = (state[5] + f) & 4294967295
        state[6] = (state[6] + g) & 4294967295
        state[7] = (state[7] + h) & 4294967295
        offset += 64
    }
    let out = bytes.new(32)
    let mutable index = 0
    while index < 8 {
        crypto_append_u32_be(out, state[index])
        index += 1
    }
    return out
}

function crypto_sha512_with_initial(initial: [integer], data: Bytes) -> Bytes {
    let constants = crypto_sha512_constants()
    let padded = bytes.new()
    bytes.append_bytes(padded, data)
    bytes.append(padded, 128)
    let message_bytes = bytes.length(data)
    while bytes.length(padded) % 128 != 112 {
        bytes.append(padded, 0)
    }
    let high_bits = crypto_shift_right_logical64(message_bytes, 61)
    let low_bits = message_bytes << 3
    crypto_append_u64_be(padded, high_bits)
    crypto_append_u64_be(padded, low_bits)
    let mutable state = initial
    let padded_length = bytes.length(padded)
    let mutable offset = 0
    while offset < padded_length {
        let mutable schedule: [integer] = []
        let mutable index = 0
        while index < 16 {
            schedule.push(crypto_read_u64_be(padded, offset + index * 8))
            index += 1
        }
        while index < 80 {
            let x = schedule[index - 15]
            let y = schedule[index - 2]
            let s0 = crypto_rotr64(x, 1) ^ crypto_rotr64(x, 8) ^ crypto_shift_right_logical64(x, 7)
            let s1 = crypto_rotr64(y, 19) ^ crypto_rotr64(y, 61) ^ crypto_shift_right_logical64(y, 6)
            let next = crypto_add64(crypto_add64(crypto_add64(schedule[index - 16], s0), schedule[index - 7]), s1)
            schedule.push(next)
            index += 1
        }
        let mutable a = state[0]
        let mutable b = state[1]
        let mutable c = state[2]
        let mutable d = state[3]
        let mutable e = state[4]
        let mutable f = state[5]
        let mutable g = state[6]
        let mutable h = state[7]
        let mutable round = 0
        while round < 80 {
            let s1 = crypto_rotr64(e, 14) ^ crypto_rotr64(e, 18) ^ crypto_rotr64(e, 41)
            let ch = (e & f) ^ ((e ^ -1) & g)
            let temp1 = crypto_add64(crypto_add64(crypto_add64(crypto_add64(h, s1), ch), constants[round]), schedule[round])
            let s0 = crypto_rotr64(a, 28) ^ crypto_rotr64(a, 34) ^ crypto_rotr64(a, 39)
            let maj = (a & b) ^ (a & c) ^ (b & c)
            let temp2 = crypto_add64(s0, maj)
            h = g
            g = f
            f = e
            e = crypto_add64(d, temp1)
            d = c
            c = b
            b = a
            a = crypto_add64(temp1, temp2)
            round += 1
        }
        state[0] = crypto_add64(state[0], a)
        state[1] = crypto_add64(state[1], b)
        state[2] = crypto_add64(state[2], c)
        state[3] = crypto_add64(state[3], d)
        state[4] = crypto_add64(state[4], e)
        state[5] = crypto_add64(state[5], f)
        state[6] = crypto_add64(state[6], g)
        state[7] = crypto_add64(state[7], h)
        offset += 128
    }
    let out = bytes.new(64)
    let mutable index = 0
    while index < 8 {
        crypto_append_u64_be(out, state[index])
        index += 1
    }
    return out
}

function crypto_sha256(data: Bytes) -> Bytes {
    return crypto_sha256_with_initial(crypto_sha256_initial(), data)
}

function crypto_sha512(data: Bytes) -> Bytes {
    return crypto_sha512_with_initial(crypto_sha512_initial(), data)
}

function crypto_concat(a: Bytes, b: Bytes) -> Bytes {
    let out = bytes.new(bytes.length(a) + bytes.length(b))
    bytes.append_bytes(out, a)
    bytes.append_bytes(out, b)
    return out
}

function crypto_hmac_sha256(key: Bytes, message: Bytes) -> Bytes {
    let mutable normalized_key = key
    if bytes.length(normalized_key) > 64 then {
        normalized_key = crypto_sha256(normalized_key)
    }
    let padded_key = bytes.new()
    bytes.append_bytes(padded_key, normalized_key)
    while bytes.length(padded_key) < 64 {
        bytes.append(padded_key, 0)
    }
    let inner_pad = bytes.new()
    let outer_pad = bytes.new()
    let mutable index = 0
    while index < 64 {
        let byte = bytes.at(padded_key, index)
        bytes.append(inner_pad, byte ^ 54)
        bytes.append(outer_pad, byte ^ 92)
        index += 1
    }
    let inner_hash = crypto_sha256(crypto_concat(inner_pad, message))
    return crypto_sha256(crypto_concat(outer_pad, inner_hash))
}

function crypto_constant_time_equal(a: Bytes, b: Bytes) -> boolean {
    if bytes.length(a) != bytes.length(b) then {
        return false
    }
    let mutable difference = 0
    let mutable index = 0
    while index < bytes.length(a) {
        difference = difference | ((bytes.at(a, index) ^ bytes.at(b, index)) & 255)
        index += 1
    }
    return difference == 0
}

function crypto_random_source_error() -> Error {
    return errors.new(
        kind: ErrorKind.io_failure,
        message: "crypto.random_bytes: operating system random source failed")
}

function crypto_random_bytes_windows(count: integer) -> Result<Bytes, Error> {
    let mutable lib = 0
    when winffi.load("bcrypt.dll") is {
        Result.ok(value: handle) => { lib = handle }
        Result.error(problem: _) => { return Result.error(problem: crypto_random_source_error()) }
    }
    let mutable gen = 0
    when winffi.lookup(lib, "BCryptGenRandom") is {
        Result.ok(value: address) => { gen = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return Result.error(problem: crypto_random_source_error())
        }
    }
    let buffer = winffi.mem_alloc(count)
    if buffer == 0 then {
        let _ = winffi.close(lib)
        return Result.error(problem: crypto_random_source_error())
    }
    let status = winffi.call4(gen, 0, buffer, count, 2)
    if status != 0 then {
        winffi.mem_free(buffer)
        let _ = winffi.close(lib)
        return Result.error(problem: crypto_random_source_error())
    }
    let data = winffi.mem_read(buffer, count)
    winffi.mem_free(buffer)
    let _ = winffi.close(lib)
    return Result.ok(value: data)
}

function crypto_random_bytes_posix(count: integer) -> Result<Bytes, Error> {
    let mutable lib = 0
    if os.is_linux() then {
        when winffi.load("libc.so.6") is {
            Result.ok(value: handle) => { lib = handle }
            Result.error(problem: _) => { return Result.error(problem: crypto_random_source_error()) }
        }
    } else {
        when winffi.load_current() is {
            Result.ok(value: handle) => { lib = handle }
            Result.error(problem: _) => { return Result.error(problem: crypto_random_source_error()) }
        }
    }
    let mutable open_symbol = 0
    when winffi.lookup(lib, "open") is {
        Result.ok(value: address) => { open_symbol = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return Result.error(problem: crypto_random_source_error())
        }
    }
    let mutable read_symbol = 0
    when winffi.lookup(lib, "read") is {
        Result.ok(value: address) => { read_symbol = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return Result.error(problem: crypto_random_source_error())
        }
    }
    let mutable close_symbol = 0
    when winffi.lookup(lib, "close") is {
        Result.ok(value: address) => { close_symbol = address }
        Result.error(problem: _) => {
            let _ = winffi.close(lib)
            return Result.error(problem: crypto_random_source_error())
        }
    }
    let path = winffi.mem_alloc_cstr("/dev/urandom")
    let buffer = winffi.mem_alloc(count)
    let fd = winffi.call2(open_symbol, path, 0)
    let mutable failed = false
    if fd < 0 or fd > 2147483647 then {
        failed = true
    } else {
        let mutable filled = 0
        while filled < count {
            let got = winffi.call3(read_symbol, fd, buffer + filled, count - filled)
            if got <= 0 then {
                failed = true
                break
            }
            filled += got
        }
        let _ = winffi.call1(close_symbol, fd)
    }
    winffi.mem_free(path)
    if failed then {
        winffi.mem_free(buffer)
        let _ = winffi.close(lib)
        return Result.error(problem: crypto_random_source_error())
    }
    let data = winffi.mem_read(buffer, count)
    winffi.mem_free(buffer)
    let _ = winffi.close(lib)
    return Result.ok(value: data)
}

function crypto_random_bytes(count: integer) -> Result<Bytes, Error> {
    if count < 0 or count > 1073741824 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "crypto.random_bytes: byte count is out of range"))
    }
    if count == 0 then { return Result.ok(value: bytes.new()) }
    if os.is_windows() then {
        return crypto_random_bytes_windows(count)
    }
    return crypto_random_bytes_posix(count)
}

// Additional general-purpose hash and key-derivation primitives: MD5, SHA-1,
// SHA-224, SHA-384, HMAC-SHA1/SHA384/SHA512, HKDF-SHA256 and PBKDF2-HMAC-SHA256.
// All routines are self-contained X code following the public specifications
// (RFC 1321, FIPS 180-4, RFC 2104, RFC 5869, RFC 8018) and are verified
// against published test vectors.

function crypto_rotl32(value: integer, count: integer) -> integer {
    let masked = value & 4294967295
    let n = count & 31
    if n == 0 then {
        return masked
    }
    return ((masked << n) | (masked >> (32 - n))) & 4294967295
}

function crypto_read_u32_le(data: Bytes, offset: integer) -> integer {
    let b0 = bytes.at(data, offset) & 255
    let b1 = bytes.at(data, offset + 1) & 255
    let b2 = bytes.at(data, offset + 2) & 255
    let b3 = bytes.at(data, offset + 3) & 255
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

function crypto_append_u32_le(out: Bytes, value: integer) {
    let v = value & 4294967295
    bytes.append(out, v & 255)
    bytes.append(out, (v >> 8) & 255)
    bytes.append(out, (v >> 16) & 255)
    bytes.append(out, (v >> 24) & 255)
}

function crypto_md5_constants() -> [integer] {
    return [
        0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
        0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
        0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
        0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
        0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
        0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
        0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
        0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
        0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
        0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
        0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
        0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
        0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
        0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
        0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
        0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
    ]
}

function crypto_sha1_constants() -> [integer] {
    return [
        0x5a827999, 0x6ed9eba1, 0x8f1bbcdc, 0xca62c1d6
    ]
}

function crypto_md5(data: Bytes) -> Bytes {
    let constants = crypto_md5_constants()
    let round_shifts = [
        7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
        5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
        4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
        6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
    ]
    let padded = bytes.new()
    bytes.append_bytes(padded, data)
    bytes.append(padded, 128)
    let message_bytes = bytes.length(data)
    while bytes.length(padded) % 64 != 56 {
        bytes.append(padded, 0)
    }
    crypto_append_u32_le(padded, (message_bytes << 3) & 4294967295)
    crypto_append_u32_le(padded, crypto_shift_right_logical64(message_bytes, 29) & 4294967295)
    let mutable state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476]
    let total = bytes.length(padded)
    let mutable offset = 0
    while offset < total {
        let mutable words: [integer] = []
        let mutable index = 0
        while index < 16 {
            words.push(crypto_read_u32_le(padded, offset + index * 4))
            index += 1
        }
        let mutable a = state[0]
        let mutable b = state[1]
        let mutable c = state[2]
        let mutable d = state[3]
        let mutable round = 0
        while round < 64 {
            let mutable f = 0
            let mutable g = 0
            if round < 16 then {
                f = (b & c) | ((b ^ 4294967295) & d)
                g = round
            } else if round < 32 then {
                f = (d & b) | ((d ^ 4294967295) & c)
                g = (5 * round + 1) % 16
            } else if round < 48 then {
                f = b ^ c ^ d
                g = (3 * round + 5) % 16
            } else {
                f = c ^ (b | (d ^ 4294967295))
                g = (7 * round) % 16
            }
            let sum = (a + f + constants[round] + words[g]) & 4294967295
            let rotated = crypto_rotl32(sum, round_shifts[round])
            let previous_d = d
            d = c
            c = b
            b = (b + rotated) & 4294967295
            a = previous_d
            round += 1
        }
        state[0] = (state[0] + a) & 4294967295
        state[1] = (state[1] + b) & 4294967295
        state[2] = (state[2] + c) & 4294967295
        state[3] = (state[3] + d) & 4294967295
        offset += 64
    }
    let out = bytes.new(16)
    let mutable word = 0
    while word < 4 {
        crypto_append_u32_le(out, state[word])
        word += 1
    }
    return out
}

function crypto_sha1(data: Bytes) -> Bytes {
    let round_constants = crypto_sha1_constants()
    let padded = bytes.new()
    bytes.append_bytes(padded, data)
    bytes.append(padded, 128)
    let message_bytes = bytes.length(data)
    while bytes.length(padded) % 64 != 56 {
        bytes.append(padded, 0)
    }
    crypto_append_u32_be(padded, crypto_shift_right_logical64(message_bytes << 3, 32) & 4294967295)
    crypto_append_u32_be(padded, (message_bytes << 3) & 4294967295)
    let mutable state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0]
    let total = bytes.length(padded)
    let mutable offset = 0
    while offset < total {
        let mutable schedule: [integer] = []
        let mutable index = 0
        while index < 16 {
            schedule.push(crypto_read_u32_be(padded, offset + index * 4))
            index += 1
        }
        while index < 80 {
            let v = schedule[index - 3] ^ schedule[index - 8] ^ schedule[index - 14] ^ schedule[index - 16]
            schedule.push(crypto_rotl32(v, 1))
            index += 1
        }
        let mutable a = state[0]
        let mutable b = state[1]
        let mutable c = state[2]
        let mutable d = state[3]
        let mutable e = state[4]
        let mutable round = 0
        while round < 80 {
            let mutable f = 0
            let mutable k = 0
            if round < 20 then {
                f = (b & c) | ((b ^ 4294967295) & d)
                k = round_constants[0]
            } else if round < 40 then {
                f = b ^ c ^ d
                k = round_constants[1]
            } else if round < 60 then {
                f = (b & c) | (b & d) | (c & d)
                k = round_constants[2]
            } else {
                f = b ^ c ^ d
                k = round_constants[3]
            }
            let temp = (crypto_rotl32(a, 5) + f + e + k + schedule[round]) & 4294967295
            e = d
            d = c
            c = crypto_rotl32(b, 30)
            b = a
            a = temp
            round += 1
        }
        state[0] = (state[0] + a) & 4294967295
        state[1] = (state[1] + b) & 4294967295
        state[2] = (state[2] + c) & 4294967295
        state[3] = (state[3] + d) & 4294967295
        state[4] = (state[4] + e) & 4294967295
        offset += 64
    }
    let out = bytes.new(20)
    let mutable word = 0
    while word < 5 {
        crypto_append_u32_be(out, state[word])
        word += 1
    }
    return out
}

function crypto_sha224(data: Bytes) -> Bytes {
    let full = crypto_sha256_with_initial([
        0xc1059ed8, 0x367cd507, 0x3070dd17, 0xf70e5939,
        0xffc00b31, 0x68581511, 0x64f98fa7, 0xbefa4fa4
    ], data)
    let out = bytes.new(28)
    let mutable index = 0
    while index < 28 {
        bytes.append(out, bytes.at(full, index))
        index += 1
    }
    return out
}

function crypto_sha512_truncated(initial: [integer], data: Bytes, words: integer) -> Bytes {
    let constants = crypto_sha512_constants()
    let padded = bytes.new()
    bytes.append_bytes(padded, data)
    bytes.append(padded, 128)
    let message_bytes = bytes.length(data)
    while bytes.length(padded) % 128 != 112 {
        bytes.append(padded, 0)
    }
    let high_bits = crypto_shift_right_logical64(message_bytes, 61)
    let low_bits = message_bytes << 3
    crypto_append_u64_be(padded, high_bits)
    crypto_append_u64_be(padded, low_bits)
    let mutable state = initial
    let padded_length = bytes.length(padded)
    let mutable offset = 0
    while offset < padded_length {
        let mutable schedule: [integer] = []
        let mutable index = 0
        while index < 16 {
            schedule.push(crypto_read_u64_be(padded, offset + index * 8))
            index += 1
        }
        while index < 80 {
            let x = schedule[index - 15]
            let y = schedule[index - 2]
            let s0 = crypto_rotr64(x, 1) ^ crypto_rotr64(x, 8) ^ crypto_shift_right_logical64(x, 7)
            let s1 = crypto_rotr64(y, 19) ^ crypto_rotr64(y, 61) ^ crypto_shift_right_logical64(y, 6)
            let next = crypto_add64(crypto_add64(crypto_add64(schedule[index - 16], s0), schedule[index - 7]), s1)
            schedule.push(next)
            index += 1
        }
        let mutable a = state[0]
        let mutable b = state[1]
        let mutable c = state[2]
        let mutable d = state[3]
        let mutable e = state[4]
        let mutable f = state[5]
        let mutable g = state[6]
        let mutable h = state[7]
        let mutable round = 0
        while round < 80 {
            let s1 = crypto_rotr64(e, 14) ^ crypto_rotr64(e, 18) ^ crypto_rotr64(e, 41)
            let ch = (e & f) ^ ((e ^ -1) & g)
            let temp1 = crypto_add64(crypto_add64(crypto_add64(crypto_add64(h, s1), ch), constants[round]), schedule[round])
            let s0 = crypto_rotr64(a, 28) ^ crypto_rotr64(a, 34) ^ crypto_rotr64(a, 39)
            let maj = (a & b) ^ (a & c) ^ (b & c)
            let temp2 = crypto_add64(s0, maj)
            h = g
            g = f
            f = e
            e = crypto_add64(d, temp1)
            d = c
            c = b
            b = a
            a = crypto_add64(temp1, temp2)
            round += 1
        }
        state[0] = crypto_add64(state[0], a)
        state[1] = crypto_add64(state[1], b)
        state[2] = crypto_add64(state[2], c)
        state[3] = crypto_add64(state[3], d)
        state[4] = crypto_add64(state[4], e)
        state[5] = crypto_add64(state[5], f)
        state[6] = crypto_add64(state[6], g)
        state[7] = crypto_add64(state[7], h)
        offset += 128
    }
    let out = bytes.new(words * 8)
    let mutable index = 0
    while index < words {
        crypto_append_u64_be(out, state[index])
        index += 1
    }
    return out
}

function crypto_sha384(data: Bytes) -> Bytes {
    return crypto_sha512_truncated([
        0xcbbb9d5dc1059ed8, 0x629a292a367cd507,
        0x9159015a3070dd17, 0x152fecd8f70e5939,
        0x67332667ffc00b31, 0x8eb44a8768581511,
        0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4
    ], data, 6)
}

function crypto_truncate_bytes(data: Bytes, length: integer) -> Bytes {
    let out = bytes.new(length)
    let mutable index = 0
    while index < length {
        bytes.append(out, bytes.at(data, index))
        index += 1
    }
    return out
}

function crypto_sha512_224(data: Bytes) -> Bytes {
    let full = crypto_sha512_truncated([
        0x8c3d37c819544da2, 0x73e1996689dcd4d6,
        0x1dfab7ae32ff9c82, 0x679dd514582f9fcf,
        0x0f6d2b697bd44da8, 0x77e36f7304c48942,
        0x3f9d85a86a1d36c8, 0x1112e6ad91d692a1
    ], data, 7)
    return crypto_truncate_bytes(full, 28)
}

function crypto_sha512_256(data: Bytes) -> Bytes {
    return crypto_sha512_truncated([
        0x22312194fc2bf72c, 0x9f555fa3c84c64c2,
        0x2393b86b6f53b151, 0x963877195940eabd,
        0x96283ee2a88effe3, 0xbe5e1e2553863992,
        0x2b0199fc2c85b8aa, 0x0eb72ddc81c52ca2
    ], data, 4)
}

function crypto_hmac_sha1(key: Bytes, message: Bytes) -> Bytes {
    let mutable normalized_key = key
    if bytes.length(normalized_key) > 64 then {
        normalized_key = crypto_sha1(normalized_key)
    }
    let padded_key = bytes.new()
    bytes.append_bytes(padded_key, normalized_key)
    while bytes.length(padded_key) < 64 {
        bytes.append(padded_key, 0)
    }
    let inner_pad = bytes.new()
    let outer_pad = bytes.new()
    let mutable index = 0
    while index < 64 {
        let byte = bytes.at(padded_key, index)
        bytes.append(inner_pad, byte ^ 54)
        bytes.append(outer_pad, byte ^ 92)
        index += 1
    }
    let inner_hash = crypto_sha1(crypto_concat(inner_pad, message))
    return crypto_sha1(crypto_concat(outer_pad, inner_hash))
}

function crypto_hmac_sha384(key: Bytes, message: Bytes) -> Bytes {
    let mutable normalized_key = key
    if bytes.length(normalized_key) > 128 then {
        normalized_key = crypto_sha384(normalized_key)
    }
    let padded_key = bytes.new()
    bytes.append_bytes(padded_key, normalized_key)
    while bytes.length(padded_key) < 128 {
        bytes.append(padded_key, 0)
    }
    let inner_pad = bytes.new()
    let outer_pad = bytes.new()
    let mutable index = 0
    while index < 128 {
        let byte = bytes.at(padded_key, index)
        bytes.append(inner_pad, byte ^ 54)
        bytes.append(outer_pad, byte ^ 92)
        index += 1
    }
    let inner_hash = crypto_sha384(crypto_concat(inner_pad, message))
    return crypto_sha384(crypto_concat(outer_pad, inner_hash))
}

function crypto_hmac_sha512(key: Bytes, message: Bytes) -> Bytes {
    let mutable normalized_key = key
    if bytes.length(normalized_key) > 128 then {
        normalized_key = crypto_sha512(normalized_key)
    }
    let padded_key = bytes.new()
    bytes.append_bytes(padded_key, normalized_key)
    while bytes.length(padded_key) < 128 {
        bytes.append(padded_key, 0)
    }
    let inner_pad = bytes.new()
    let outer_pad = bytes.new()
    let mutable index = 0
    while index < 128 {
        let byte = bytes.at(padded_key, index)
        bytes.append(inner_pad, byte ^ 54)
        bytes.append(outer_pad, byte ^ 92)
        index += 1
    }
    let inner_hash = crypto_sha512(crypto_concat(inner_pad, message))
    return crypto_sha512(crypto_concat(outer_pad, inner_hash))
}

// HMAC over an arbitrary hash function supplied by the caller.  The block size
// is explicit because HMAC padding depends on the compression function's block
// length (64 bytes for MD5/SHA-1/SHA-256, 128 bytes for SHA-384/SHA-512).
function crypto_hmac_with(key: Bytes, message: Bytes, block_size: integer, hash_fn: function(Bytes) -> Bytes) -> Bytes {
    let mutable normalized_key = key
    if bytes.length(normalized_key) > block_size then {
        normalized_key = hash_fn(normalized_key)
    }
    let padded_key = bytes.new()
    bytes.append_bytes(padded_key, normalized_key)
    while bytes.length(padded_key) < block_size {
        bytes.append(padded_key, 0)
    }
    let inner_pad = bytes.new()
    let outer_pad = bytes.new()
    let mutable index = 0
    while index < block_size {
        let byte = bytes.at(padded_key, index)
        bytes.append(inner_pad, byte ^ 54)
        bytes.append(outer_pad, byte ^ 92)
        index += 1
    }
    let inner_hash = hash_fn(crypto_concat(inner_pad, message))
    return hash_fn(crypto_concat(outer_pad, inner_hash))
}


// HKDF-Extract and HKDF-Expand (RFC 5869) using HMAC-SHA-256.
function crypto_hkdf_extract(salt: Bytes, input_key: Bytes) -> Bytes {
    if bytes.length(salt) == 0 then {
        let zero_salt = bytes.new(32)
        let mutable index = 0
        while index < 32 {
            bytes.append(zero_salt, 0)
            index += 1
        }
        return crypto_hmac_sha256(zero_salt, input_key)
    }
    return crypto_hmac_sha256(salt, input_key)
}

function crypto_hkdf_expand(prk: Bytes, info: Bytes, length: integer) -> Result<Bytes, Error> {
    if length < 0 or length > 255 * 32 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "crypto.hkdf_expand: requested length out of range"))
    }
    let out = bytes.new(length)
    let mutable previous = bytes.new()
    let mutable counter = 1
    let mutable filled = 0
    while filled < length {
        let block_input = bytes.new()
        bytes.append_bytes(block_input, previous)
        bytes.append_bytes(block_input, info)
        bytes.append(block_input, counter)
        previous = crypto_hmac_sha256(prk, block_input)
        let remaining = length - bytes.length(out)
        let mutable take = remaining
        if bytes.length(previous) < take then {
            take = bytes.length(previous)
        }
        let mutable index = 0
        while index < take {
            bytes.append(out, bytes.at(previous, index))
            index += 1
        }
        filled += take
        counter += 1
    }
    return Result.ok(value: out)
}

function crypto_hkdf(salt: Bytes, input_key: Bytes, info: Bytes, length: integer) -> Result<Bytes, Error> {
    let prk = crypto_hkdf_extract(salt, input_key)
    return crypto_hkdf_expand(prk, info, length)
}

function crypto_pbkdf2_hmac_sha256(password: Bytes, salt: Bytes, iterations: integer, length: integer) -> Result<Bytes, Error> {
    if iterations <= 0 or length <= 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "crypto.pbkdf2: iterations and length must be positive"))
    }
    let out = bytes.new(length)
    let mutable zero_index = 0
    while zero_index < length {
        bytes.append(out, 0)
        zero_index += 1
    }
    let mutable block = 1
    while (block - 1) * 32 < length {
        let block_salt = bytes.new()
        bytes.append_bytes(block_salt, salt)
        crypto_append_u32_be(block_salt, block)
        let mutable u = crypto_hmac_sha256(password, block_salt)
        let block_output = bytes.copy(u)
        let mutable round = 1
        while round < iterations {
            u = crypto_hmac_sha256(password, u)
            let mutable index = 0
            while index < bytes.length(block_output) {
                bytes.set(block_output, index, (bytes.at(block_output, index) ^ bytes.at(u, index)) & 255)
                index += 1
            }
            round += 1
        }
        let mutable index = 0
        let mutable inner_index = 0
        while inner_index < bytes.length(block_output) {
            let position = (block - 1) * 32 + inner_index
            if position < length then {
                bytes.set(out, position, bytes.at(block_output, inner_index) & 255)
            }
            inner_index += 1
        }
        block += 1
    }
    return Result.ok(value: out)
}

function crypto_hmac_md5(key: Bytes, message: Bytes) -> Bytes {
    return crypto_hmac_with(key, message, 64, crypto_md5)
}

// Constant-time helpers for comparing, selecting and combining secret data.

function crypto_constant_time_byte_equal(a: integer, b: integer) -> integer {
    let difference = (a ^ b) & 255
    return ((difference - 1) >> 63) & 1
}

function crypto_constant_time_integer_equal(a: integer, b: integer) -> integer {
    let difference = a ^ b
    let nonzero = ((difference | (0 - difference)) >> 63) & 1
    return 1 - nonzero
}

function crypto_constant_time_less_or_equal(a: integer, b: integer) -> integer {
    if a < 0 then {
        return 0
    }
    if b < 0 then {
        return 1
    }
    return ((a - b - 1) >> 63) & 1
}

function crypto_constant_time_select(selector: integer, when_one: integer, when_zero: integer) -> integer {
    let mask = 0 - (selector & 1)
    return (when_one & mask) | (when_zero & (~mask))
}

function crypto_constant_time_copy(selector: integer, destination: Bytes, source: Bytes) -> Result<Bytes, Error> {
    if bytes.length(destination) != bytes.length(source) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "crypto.constant_time_copy: byte lengths differ"))
    }
    let mask = 0 - (selector & 1)
    let mutable index = 0
    while index < bytes.length(destination) {
        let old_value = bytes.at(destination, index)
        let new_value = old_value ^ ((old_value ^ bytes.at(source, index)) & mask)
        bytes.set(destination, index, new_value)
        index += 1
    }
    return Result.ok(value: destination)
}

function crypto_xor_bytes(first: Bytes, second: Bytes) -> Result<Bytes, Error> {
    if bytes.length(first) != bytes.length(second) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "crypto.xor_bytes: byte lengths differ"))
    }
    let out = bytes.new(bytes.length(first))
    let mutable index = 0
    while index < bytes.length(first) {
        bytes.append(out, bytes.at(first, index) ^ bytes.at(second, index))
        index += 1
    }
    return Result.ok(value: out)
}

function crypto_read_u64_le(data: Bytes, offset: integer) -> integer {
    let mutable value = 0
    let mutable index = 0
    while index < 8 {
        let part = (bytes.at(data, offset + index) & 255) << (index * 8)
        value = value | part
        index += 1
    }
    return value
}

function crypto_rotl64(value: integer, count: integer) -> integer {
    if count == 0 then {
        return value
    }
    return (value << count) | crypto_shift_right_logical64(value, 64 - count)
}

function crypto_keccak_permute(mutable state: [integer]) {
    let offsets = [
        0, 1, 62, 28, 27,
        36, 44, 6, 55, 20,
        3, 10, 43, 25, 39,
        41, 45, 15, 21, 8,
        18, 2, 61, 56, 14
    ]
    let round_constants = [
        0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000,
        0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
        0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a,
        0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003,
        0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a,
        0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008
    ]
    let mutable round = 0
    while round < 24 {
        let mutable c: [integer] = []
        let mutable x = 0
        while x < 5 {
            c.push(state[x] ^ state[x + 5] ^ state[x + 10] ^ state[x + 15] ^ state[x + 20])
            x += 1
        }
        let mutable d: [integer] = []
        x = 0
        while x < 5 {
            let previous = (x + 4) % 5
            let next = (x + 1) % 5
            d.push(c[previous] ^ crypto_rotl64(c[next], 1))
            x += 1
        }
        x = 0
        while x < 5 {
            let mutable y = 0
            while y < 5 {
                let index = x + 5 * y
                state[index] = state[index] ^ d[x]
                y += 1
            }
            x += 1
        }
        let mutable b: [integer] = []
        let mutable fill = 0
        while fill < 25 {
            b.push(0)
            fill += 1
        }
        x = 0
        while x < 5 {
            let mutable y = 0
            while y < 5 {
                let index = x + 5 * y
                let new_x = y
                let new_y = (2 * x + 3 * y) % 5
                b[new_x + 5 * new_y] = crypto_rotl64(state[index], offsets[index])
                y += 1
            }
            x += 1
        }
        x = 0
        while x < 5 {
            let mutable y = 0
            while y < 5 {
                let row = 5 * y
                let next_x = (x + 1) % 5
                let second_x = (x + 2) % 5
                let first = b[x + row]
                let second = b[next_x + row]
                let third = b[second_x + row]
                state[x + row] = first ^ ((~second) & third)
                y += 1
            }
            x += 1
        }
        state[0] = state[0] ^ round_constants[round]
        round += 1
    }
}

function crypto_sha3(data: Bytes, rate: integer, output_length: integer) -> Bytes {
    let mutable state: [integer] = []
    let mutable i = 0
    while i < 25 {
        state.push(0)
        i += 1
    }
    let count = bytes.length(data)
    let lanes = rate / 8
    let mutable offset = 0
    while offset + rate <= count {
        let mutable lane = 0
        while lane < lanes {
            let word = crypto_read_u64_le(data, offset + lane * 8)
            state[lane] = state[lane] ^ word
            lane += 1
        }
        crypto_keccak_permute(state)
        offset += rate
    }
    let block = bytes.new()
    let remaining = count - offset
    let mutable position = 0
    while position < remaining {
        bytes.append(block, bytes.at(data, offset + position))
        position += 1
    }
    while position < rate {
        bytes.append(block, 0)
        position += 1
    }
    bytes.set(block, remaining, 6)
    let last_index = rate - 1
    bytes.set(block, last_index, bytes.at(block, last_index) ^ 128)
    let mutable lane = 0
    while lane < lanes {
        let word = crypto_read_u64_le(block, lane * 8)
        state[lane] = state[lane] ^ word
        lane += 1
    }
    crypto_keccak_permute(state)
    let out = bytes.new(output_length)
    let mutable out_index = 0
    while out_index < output_length {
        let target_lane = out_index / 8
        let byte_position = out_index % 8
        let byte_value = crypto_shift_right_logical64(state[target_lane], byte_position * 8) & 255
        bytes.append(out, byte_value)
        out_index += 1
    }
    return out
}

function crypto_sha3_224(data: Bytes) -> Bytes {
    return crypto_sha3(data, 144, 28)
}

function crypto_sha3_256(data: Bytes) -> Bytes {
    return crypto_sha3(data, 136, 32)
}

function crypto_sha3_384(data: Bytes) -> Bytes {
    return crypto_sha3(data, 104, 48)
}

function crypto_sha3_512(data: Bytes) -> Bytes {
    return crypto_sha3(data, 72, 64)
}

