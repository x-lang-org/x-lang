// X standard library: ChaCha20 stream cipher, Poly1305 MAC, and the
// ChaCha20-Poly1305 AEAD construction (RFC 8439).  (module chacha)

module chacha

import bigint
import bytes
import crypto
import errors

constant CHACHA_KEY_SIZE = 32
constant CHACHA_NONCE_SIZE = 12
constant CHACHA_BLOCK_SIZE = 64
constant POLY1305_TAG_SIZE = 16

function chacha_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function chacha_quarter_round(mutable s: [integer], a: integer, b: integer, c: integer, d: integer) {
    s[a] = (s[a] + s[b]) & 4294967295
    s[d] = crypto.rotl32(s[d] ^ s[a], 16)
    s[c] = (s[c] + s[d]) & 4294967295
    s[b] = crypto.rotl32(s[b] ^ s[c], 12)
    s[a] = (s[a] + s[b]) & 4294967295
    s[d] = crypto.rotl32(s[d] ^ s[a], 8)
    s[c] = (s[c] + s[d]) & 4294967295
    s[b] = crypto.rotl32(s[b] ^ s[c], 7)
}

function chacha_block(key: Bytes, counter: integer, nonce: Bytes) -> Result<Bytes, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: chacha_error("chacha: key must be 32 bytes"))
    }
    if bytes.length(nonce) != 12 then {
        return Result.error(problem: chacha_error("chacha: nonce must be 12 bytes"))
    }
    let mutable initial: [integer] = [
        0x61707865, 0x3320646e, 0x79622d32, 0x6b206574
    ]
    let mutable i = 0
    while i < 8 {
        initial.push(crypto.read_u32_le(key, i * 4))
        i += 1
    }
    initial.push(counter & 4294967295)
    i = 0
    while i < 3 {
        initial.push(crypto.read_u32_le(nonce, i * 4))
        i += 1
    }
    let mutable state: [integer] = []
    i = 0
    while i < 16 {
        state.push(initial[i])
        i += 1
    }
    let mutable round = 0
    while round < 10 {
        chacha_quarter_round(state, 0, 4, 8, 12)
        chacha_quarter_round(state, 1, 5, 9, 13)
        chacha_quarter_round(state, 2, 6, 10, 14)
        chacha_quarter_round(state, 3, 7, 11, 15)
        chacha_quarter_round(state, 0, 5, 10, 15)
        chacha_quarter_round(state, 1, 6, 11, 12)
        chacha_quarter_round(state, 2, 7, 8, 13)
        chacha_quarter_round(state, 3, 4, 9, 14)
        round += 1
    }
    let out = bytes.new(64)
    i = 0
    while i < 16 {
        crypto.append_u32_le(out, (state[i] + initial[i]) & 4294967295)
        i += 1
    }
    return Result.ok(value: out)
}

function chacha_xor(key: Bytes, counter: integer, nonce: Bytes, input: Bytes) -> Result<Bytes, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: chacha_error("chacha: key must be 32 bytes"))
    }
    if bytes.length(nonce) != 12 then {
        return Result.error(problem: chacha_error("chacha: nonce must be 12 bytes"))
    }
    let out = bytes.new(bytes.length(input))
    let mutable offset = 0
    let mutable block_counter = counter
    while offset < bytes.length(input) {
        when chacha_block(key, block_counter, nonce) is {
            Result.ok(value: keystream) => {
                let mutable i = 0
                while i < 64 and offset + i < bytes.length(input) {
                    let b = (_runtime_bytes_get(input, offset + i) ^ _runtime_bytes_get(keystream, i)) & 255
                    bytes.append(out, b)
                    i += 1
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        block_counter = (block_counter + 1) & 4294967295
        offset += 64
    }
    return Result.ok(value: out)
}

function chacha_le_to_big(data: Bytes, offset: integer, length: integer) -> BigInt {
    let mutable value = bigint_from_integer(0)
    let factor = bigint_from_integer(256)
    let mutable i = length - 1
    while i >= 0 {
        let b = _runtime_bytes_get(data, offset + i) & 255
        value = bigint_add(bigint_mul(value, factor), bigint_from_integer(b))
        i -= 1
    }
    return value
}

function chacha_big_to_le16(value: BigInt) -> Bytes {
    let out = bytes.new(16)
    let base = bigint_from_integer(256)
    let mutable current = bigint_copy(value)
    let mutable i = 0
    while i < 16 {
        let digit = bigint_mod(current, base)
        bytes.append(out, bigint_to_integer(digit) & 255)
        current = bigint_div(current, base)
        i += 1
    }
    return out
}

function chacha_poly1305(key: Bytes, message: Bytes) -> Result<Bytes, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: chacha_error("poly1305: key must be 32 bytes"))
    }
    let r_bytes = bytes.copy(bytes.slice(key, 0, 16))
    bytes.set(r_bytes, 3, (_runtime_bytes_get(r_bytes, 3) & 255) & 15)
    bytes.set(r_bytes, 7, (_runtime_bytes_get(r_bytes, 7) & 255) & 15)
    bytes.set(r_bytes, 11, (_runtime_bytes_get(r_bytes, 11) & 255) & 15)
    bytes.set(r_bytes, 15, (_runtime_bytes_get(r_bytes, 15) & 255) & 15)
    bytes.set(r_bytes, 4, (_runtime_bytes_get(r_bytes, 4) & 255) & 252)
    bytes.set(r_bytes, 8, (_runtime_bytes_get(r_bytes, 8) & 255) & 252)
    bytes.set(r_bytes, 12, (_runtime_bytes_get(r_bytes, 12) & 255) & 252)
    let r = chacha_le_to_big(r_bytes, 0, 16)
    let s = chacha_le_to_big(key, 16, 16)
    let two = bigint_from_integer(2)
    let modulus = bigint_sub(bigint_pow(two, 130), bigint_from_integer(5))
    let mutable acc = bigint_from_integer(0)
    let mutable offset = 0
    while offset < bytes.length(message) {
        let block_len = 16
        let mutable remaining = bytes.length(message) - offset
        if remaining > 16 then {
            remaining = 16
        }
        let mut_n = chacha_le_to_big(message, offset, remaining)
        let n = bigint_add(mut_n, bigint_pow(two, remaining * 8))
        acc = bigint_mod(bigint_mul(bigint_add(acc, n), r), modulus)
        offset += 16
    }
    let limit = bigint_pow(two, 128)
    let tag_value = bigint_nonnegative_remainder(bigint_add(acc, s), limit)
    return Result.ok(value: chacha_big_to_le16(tag_value))
}

function chacha_append_u64_le(out: Bytes, value: integer) {
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.append(out, v & 255)
        v = v >> 8
        i += 1
    }
}

function chacha_pad16(out: Bytes, length: integer) {
    let mutable pad = (16 - (length % 16)) % 16
    while pad > 0 {
        bytes.append(out, 0)
        pad -= 1
    }
}

function chacha_aead_seal(key: Bytes, nonce: Bytes, plaintext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: chacha_error("chacha20poly1305: key must be 32 bytes"))
    }
    if bytes.length(nonce) != 12 then {
        return Result.error(problem: chacha_error("chacha20poly1305: nonce must be 12 bytes"))
    }
    let block0 = chacha_block(key, 0, nonce)
    when block0 is {
        Result.ok(value: otk_block) => {
            let otk = bytes.slice(otk_block, 0, 32)
            when chacha_xor(key, 1, nonce, plaintext) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ciphertext) => {
                    let mac_data = bytes.new()
                    bytes.append_bytes(mac_data, aad)
                    chacha_pad16(mac_data, bytes.length(aad))
                    bytes.append_bytes(mac_data, ciphertext)
                    chacha_pad16(mac_data, bytes.length(ciphertext))
                    chacha_append_u64_le(mac_data, bytes.length(aad))
                    chacha_append_u64_le(mac_data, bytes.length(ciphertext))
                    when chacha_poly1305(otk, mac_data) is {
                        Result.ok(value: tag) => {
                            let out = bytes.new()
                            bytes.append_bytes(out, ciphertext)
                            bytes.append_bytes(out, tag)
                            return Result.ok(value: out)
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: chacha_error("chacha20poly1305: seal failed"))
}

function chacha_aead_open(key: Bytes, nonce: Bytes, sealed: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if bytes.length(key) != 32 then {
        return Result.error(problem: chacha_error("chacha20poly1305: key must be 32 bytes"))
    }
    if bytes.length(nonce) != 12 then {
        return Result.error(problem: chacha_error("chacha20poly1305: nonce must be 12 bytes"))
    }
    if bytes.length(sealed) < 16 then {
        return Result.error(problem: chacha_error("chacha20poly1305: ciphertext too short"))
    }
    let ct_len = bytes.length(sealed) - 16
    let ciphertext = bytes.slice(sealed, 0, ct_len)
    let tag = bytes.slice(sealed, ct_len, bytes.length(sealed))
    let block0 = chacha_block(key, 0, nonce)
    when block0 is {
        Result.ok(value: otk_block) => {
            let otk = bytes.slice(otk_block, 0, 32)
            let mac_data = bytes.new()
            bytes.append_bytes(mac_data, aad)
            chacha_pad16(mac_data, bytes.length(aad))
            bytes.append_bytes(mac_data, ciphertext)
            chacha_pad16(mac_data, bytes.length(ciphertext))
            chacha_append_u64_le(mac_data, bytes.length(aad))
            chacha_append_u64_le(mac_data, bytes.length(ciphertext))
            when chacha_poly1305(otk, mac_data) is {
                Result.ok(value: expected) => {
                    if not crypto.constant_time_equal(tag, expected) then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "chacha20poly1305: message authentication failed"))
                    }
                    return chacha_xor(key, 1, nonce, ciphertext)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: chacha_error("chacha20poly1305: open failed"))
}
