// X standard library: AES block cipher, modes of operation, and GCM AEAD
// (module aes)
//
// Self-contained implementation of FIPS 197 (AES-128/192/256), NIST SP 800-38A
// (CBC/CFB/OFB/CTR), NIST SP 800-38D (GCM), and RFC 7748 not here.  Verified
// against FIPS 197 and the GCM specification test vectors.

module aes

import bytes
import crypto
import errors

constant AES_BLOCK_SIZE = 16
constant AES_KEY_SIZE_128 = 16
constant AES_KEY_SIZE_192 = 24
constant AES_KEY_SIZE_256 = 32
constant AES_GCM_NONCE_SIZE = 12
constant AES_GCM_TAG_SIZE = 16

record Block {
    rounds: integer,
    round_keys: [integer],
    sbox: [integer],
    inv_sbox: [integer],
}

record Aead {
    cipher: Block,
    nonce_size: integer,
    tag_size: integer,
}

record AesKeySizeError {
    length: integer,
}

record AesU128 {
    hi: integer,
    lo: integer,
}

function aes_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function aes_gf_mul(a: integer, b: integer) -> integer {
    let mutable x = a & 255
    let mutable y = b & 255
    let mutable result = 0
    let mutable step = 0
    while step < 8 {
        if (y & 1) != 0 then {
            result = result ^ x
        }
        let hi = x & 128
        x = (x << 1) & 255
        if hi != 0 then {
            x = x ^ 27
        }
        y = y >> 1
        step += 1
    }
    return result
}

function aes_gf_inverse(a: integer) -> integer {
    let v = a & 255
    if v == 0 then {
        return 0
    }
    let mutable candidate = 1
    while candidate < 256 {
        if aes_gf_mul(v, candidate) == 1 then {
            return candidate
        }
        candidate += 1
    }
    return 0
}

function aes_rotl8(x: integer, n: integer) -> integer {
    let v = x & 255
    return ((v << n) | (v >> (8 - n))) & 255
}

function aes_build_sbox() -> [integer] {
    let mutable table: [integer] = []
    let mutable i = 0
    while i < 256 {
        let inv = aes_gf_inverse(i)
        let value = inv ^ aes_rotl8(inv, 1) ^ aes_rotl8(inv, 2) ^ aes_rotl8(inv, 3) ^ aes_rotl8(inv, 4) ^ 99
        table.push(value & 255)
        i += 1
    }
    return table
}

function aes_build_inv_sbox(sbox: [integer]) -> [integer] {
    let mutable table: [integer] = []
    let mutable i = 0
    while i < 256 {
        table.push(0)
        i += 1
    }
    i = 0
    while i < 256 {
        table[sbox[i]] = i
        i += 1
    }
    return table
}

function aes_xtime(x: integer) -> integer {
    let v = x & 255
    let mutable result = (v << 1) & 255
    if (v & 128) != 0 then {
        result = result ^ 27
    }
    return result
}

function aes_rcon() -> [integer] {
    return [1, 2, 4, 8, 16, 32, 64, 128, 27, 54]
}

function aes_key_size_error_error(err: AesKeySizeError) -> string {
    return "crypto/aes: invalid key size " + string(err.length)
}

function aes_new_cipher(key: Bytes) -> Result<Block, Error> {
    let key_len = bytes.length(key)
    if key_len != 16 and key_len != 24 and key_len != 32 then {
        return Result.error(problem: aes_error("crypto/aes: invalid key size " + string(key_len)))
    }
    let nk = key_len / 4
    let nr = nk + 6
    let total_words = 4 * (nr + 1)
    let sbox = aes_build_sbox()
    let inv_sbox = aes_build_inv_sbox(sbox)
    let rcon = aes_rcon()
    let mutable w: [integer] = []
    let mutable i = 0
    while i < key_len {
        w.push(_runtime_bytes_get(key, i) & 255)
        i += 1
    }
    let mutable word = nk
    while word < total_words {
        let mutable t0 = w[word * 4 - 4]
        let mutable t1 = w[word * 4 - 3]
        let mutable t2 = w[word * 4 - 2]
        let mutable t3 = w[word * 4 - 1]
        if word % nk == 0 then {
            let first = t0
            t0 = sbox[t1] ^ rcon[word / nk - 1]
            t1 = sbox[t2]
            t2 = sbox[t3]
            t3 = sbox[first]
        } else {
            if nk > 6 and word % nk == 4 then {
                t0 = sbox[t0]
                t1 = sbox[t1]
                t2 = sbox[t2]
                t3 = sbox[t3]
            }
        }
        w.push(w[word * 4 - nk * 4] ^ t0)
        w.push(w[word * 4 - nk * 4 + 1] ^ t1)
        w.push(w[word * 4 - nk * 4 + 2] ^ t2)
        w.push(w[word * 4 - nk * 4 + 3] ^ t3)
        word += 1
    }
    return Result.ok(value: Block(rounds: nr, round_keys: w, sbox: sbox, inv_sbox: inv_sbox))
}

function aes_add_round_key(mutable state: [integer], cipher: Block, round: integer) {
    let offset = round * 16
    let mutable i = 0
    while i < 16 {
        state[i] = state[i] ^ cipher.round_keys[offset + i]
        i += 1
    }
}

function aes_sub_bytes(mutable state: [integer], sbox: [integer]) {
    let mutable i = 0
    while i < 16 {
        state[i] = sbox[state[i]]
        i += 1
    }
}

function aes_shift_rows(mutable state: [integer]) {
    let mutable row = 1
    while row < 4 {
        let a0 = state[row]
        let a1 = state[row + 4]
        let a2 = state[row + 8]
        let a3 = state[row + 12]
        if row == 1 then {
            state[row] = a1
            state[row + 4] = a2
            state[row + 8] = a3
            state[row + 12] = a0
        } else {
            if row == 2 then {
                state[row] = a2
                state[row + 4] = a3
                state[row + 8] = a0
                state[row + 12] = a1
            } else {
                state[row] = a3
                state[row + 4] = a0
                state[row + 8] = a1
                state[row + 12] = a2
            }
        }
        row += 1
    }
}

function aes_inv_shift_rows(mutable state: [integer]) {
    let mutable row = 1
    while row < 4 {
        let a0 = state[row]
        let a1 = state[row + 4]
        let a2 = state[row + 8]
        let a3 = state[row + 12]
        if row == 1 then {
            state[row] = a3
            state[row + 4] = a0
            state[row + 8] = a1
            state[row + 12] = a2
        } else {
            if row == 2 then {
                state[row] = a2
                state[row + 4] = a3
                state[row + 8] = a0
                state[row + 12] = a1
            } else {
                state[row] = a1
                state[row + 4] = a2
                state[row + 8] = a3
                state[row + 12] = a0
            }
        }
        row += 1
    }
}

function aes_mix_columns(mutable state: [integer]) {
    let mutable col = 0
    while col < 4 {
        let base = col * 4
        let a0 = state[base]
        let a1 = state[base + 1]
        let a2 = state[base + 2]
        let a3 = state[base + 3]
        let t = a0 ^ a1 ^ a2 ^ a3
        state[base] = a0 ^ t ^ aes_xtime(a0 ^ a1)
        state[base + 1] = a1 ^ t ^ aes_xtime(a1 ^ a2)
        state[base + 2] = a2 ^ t ^ aes_xtime(a2 ^ a3)
        state[base + 3] = a3 ^ t ^ aes_xtime(a3 ^ a0)
        col += 1
    }
}

function aes_inv_mix_columns(mutable state: [integer]) {
    let mutable col = 0
    while col < 4 {
        let base = col * 4
        let a0 = state[base]
        let a1 = state[base + 1]
        let a2 = state[base + 2]
        let a3 = state[base + 3]
        state[base] = aes_gf_mul(a0, 14) ^ aes_gf_mul(a1, 11) ^ aes_gf_mul(a2, 13) ^ aes_gf_mul(a3, 9)
        state[base + 1] = aes_gf_mul(a0, 9) ^ aes_gf_mul(a1, 14) ^ aes_gf_mul(a2, 11) ^ aes_gf_mul(a3, 13)
        state[base + 2] = aes_gf_mul(a0, 13) ^ aes_gf_mul(a1, 9) ^ aes_gf_mul(a2, 14) ^ aes_gf_mul(a3, 11)
        state[base + 3] = aes_gf_mul(a0, 11) ^ aes_gf_mul(a1, 13) ^ aes_gf_mul(a2, 9) ^ aes_gf_mul(a3, 14)
        col += 1
    }
}

function aes_encrypt_block(cipher: Block, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 16 then {
        return Result.error(problem: aes_error("aes: block must be 16 bytes"))
    }
    let mutable state: [integer] = []
    let mutable i = 0
    while i < 16 {
        state.push(_runtime_bytes_get(block, i) & 255)
        i += 1
    }
    aes_add_round_key(state, cipher, 0)
    let mutable round = 1
    while round < cipher.rounds {
        aes_sub_bytes(state, cipher.sbox)
        aes_shift_rows(state)
        aes_mix_columns(state)
        aes_add_round_key(state, cipher, round)
        round += 1
    }
    aes_sub_bytes(state, cipher.sbox)
    aes_shift_rows(state)
    aes_add_round_key(state, cipher, cipher.rounds)
    let out = bytes.new(16)
    i = 0
    while i < 16 {
        bytes.append(out, state[i])
        i += 1
    }
    return Result.ok(value: out)
}

function aes_decrypt_block(cipher: Block, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 16 then {
        return Result.error(problem: aes_error("aes: block must be 16 bytes"))
    }
    let mutable state: [integer] = []
    let mutable i = 0
    while i < 16 {
        state.push(_runtime_bytes_get(block, i) & 255)
        i += 1
    }
    aes_add_round_key(state, cipher, cipher.rounds)
    let mutable round = cipher.rounds - 1
    while round >= 1 {
        aes_inv_shift_rows(state)
        aes_sub_bytes(state, cipher.inv_sbox)
        aes_add_round_key(state, cipher, round)
        aes_inv_mix_columns(state)
        round -= 1
    }
    aes_inv_shift_rows(state)
    aes_sub_bytes(state, cipher.inv_sbox)
    aes_add_round_key(state, cipher, 0)
    let out = bytes.new(16)
    i = 0
    while i < 16 {
        bytes.append(out, state[i])
        i += 1
    }
    return Result.ok(value: out)
}

function aes_xor_block(a: Bytes, b: Bytes) -> Bytes {
    let out = bytes.new(16)
    let mutable i = 0
    while i < 16 {
        bytes.append(out, (_runtime_bytes_get(a, i) ^ _runtime_bytes_get(b, i)) & 255)
        i += 1
    }
    return out
}

function aes_cbc_encrypt(cipher: Block, iv: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: CBC IV must be 16 bytes"))
    }
    if bytes.length(plaintext) % 16 != 0 then {
        return Result.error(problem: aes_error("aes: CBC plaintext must be a multiple of 16 bytes"))
    }
    let out = bytes.new(bytes.length(plaintext))
    let mutable previous = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(plaintext) {
        let block = bytes.slice(plaintext, offset, offset + 16)
        let xored = aes_xor_block(block, previous)
        when aes_encrypt_block(cipher, xored) is {
            Result.ok(value: encrypted) => {
                bytes.append_bytes(out, encrypted)
                previous = encrypted
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_cbc_decrypt(cipher: Block, iv: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: CBC IV must be 16 bytes"))
    }
    if bytes.length(ciphertext) % 16 != 0 then {
        return Result.error(problem: aes_error("aes: CBC ciphertext must be a multiple of 16 bytes"))
    }
    let out = bytes.new(bytes.length(ciphertext))
    let mutable previous = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(ciphertext) {
        let block = bytes.slice(ciphertext, offset, offset + 16)
        when aes_decrypt_block(cipher, block) is {
            Result.ok(value: decrypted) => {
                bytes.append_bytes(out, aes_xor_block(decrypted, previous))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        previous = block
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_inc128(counter: Bytes) {
    let mutable index = 15
    let mutable carry = 1
    while index >= 0 and carry != 0 {
        let value = (_runtime_bytes_get(counter, index) & 255) + carry
        bytes.set(counter, index, value & 255)
        carry = value >> 8
        index -= 1
    }
}

function aes_ctr_xor(cipher: Block, iv: Bytes, data: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: CTR IV must be 16 bytes"))
    }
    let out = bytes.new(bytes.length(data))
    let mutable counter = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(data) {
        let encrypted = aes_encrypt_block(cipher, counter)
        when encrypted is {
            Result.ok(value: keystream) => {
                let mutable i = 0
                while i < 16 and offset + i < bytes.length(data) {
                    let b = (_runtime_bytes_get(data, offset + i) ^ _runtime_bytes_get(keystream, i)) & 255
                    bytes.append(out, b)
                    i += 1
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        aes_inc128(counter)
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_ofb_xor(cipher: Block, iv: Bytes, data: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: OFB IV must be 16 bytes"))
    }
    let out = bytes.new(bytes.length(data))
    let mutable feedback = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(data) {
        when aes_encrypt_block(cipher, feedback) is {
            Result.ok(value: keystream) => {
                feedback = keystream
                let mutable i = 0
                while i < 16 and offset + i < bytes.length(data) {
                    let b = (_runtime_bytes_get(data, offset + i) ^ _runtime_bytes_get(keystream, i)) & 255
                    bytes.append(out, b)
                    i += 1
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_cfb_encrypt(cipher: Block, iv: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: CFB IV must be 16 bytes"))
    }
    let out = bytes.new(bytes.length(plaintext))
    let mutable feedback = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(plaintext) {
        when aes_encrypt_block(cipher, feedback) is {
            Result.ok(value: keystream) => {
                let block = bytes.new()
                let mutable i = 0
                while i < 16 and offset + i < bytes.length(plaintext) {
                    let b = (_runtime_bytes_get(plaintext, offset + i) ^ _runtime_bytes_get(keystream, i)) & 255
                    bytes.append(out, b)
                    bytes.append(block, b)
                    i += 1
                }
                let new_feedback = bytes.new(16)
                let written = bytes.length(block)
                let shift = 16 - written
                i = 0
                while i < 16 {
                    if i < shift then {
                        bytes.append(new_feedback, _runtime_bytes_get(feedback, i + written))
                    } else {
                        bytes.append(new_feedback, _runtime_bytes_get(block, i - shift))
                    }
                    i += 1
                }
                feedback = new_feedback
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_cfb_decrypt(cipher: Block, iv: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    if bytes.length(iv) != 16 then {
        return Result.error(problem: aes_error("aes: CFB IV must be 16 bytes"))
    }
    let out = bytes.new(bytes.length(ciphertext))
    let mutable feedback = bytes.copy(iv)
    let mutable offset = 0
    while offset < bytes.length(ciphertext) {
        when aes_encrypt_block(cipher, feedback) is {
            Result.ok(value: keystream) => {
                let block = bytes.new()
                let mutable i = 0
                while i < 16 and offset + i < bytes.length(ciphertext) {
                    let c = _runtime_bytes_get(ciphertext, offset + i) & 255
                    bytes.append(block, c)
                    bytes.append(out, (c ^ _runtime_bytes_get(keystream, i)) & 255)
                    i += 1
                }
                let new_feedback = bytes.new(16)
                let written = bytes.length(block)
                let shift = 16 - written
                i = 0
                while i < 16 {
                    if i < shift then {
                        bytes.append(new_feedback, _runtime_bytes_get(feedback, i + written))
                    } else {
                        bytes.append(new_feedback, _runtime_bytes_get(block, i - shift))
                    }
                    i += 1
                }
                feedback = new_feedback
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

// ---- GCM authenticated encryption (NIST SP 800-38D) ----

function aes_shr64(value: integer, count: integer) -> integer {
    if count <= 0 then {
        return value
    }
    return (value >> count) & (9223372036854775807 >> (count - 1))
}

function aes_gf128_mul(x: AesU128, y: AesU128) -> AesU128 {
    let mutable z0 = 0
    let mutable z1 = 0
    let mutable v0 = y.hi
    let mutable v1 = y.lo
    let mutable i = 0
    while i < 128 {
        let mutable bit = 0
        if i < 64 then {
            bit = (x.hi >> (63 - i)) & 1
        } else {
            bit = (x.lo >> (127 - i)) & 1
        }
        if bit != 0 then {
            z0 = z0 ^ v0
            z1 = z1 ^ v1
        }
        let lsb = v1 & 1
        v1 = aes_shr64(v1, 1) | ((v0 & 1) << 63)
        v0 = aes_shr64(v0, 1)
        if lsb != 0 then {
            v0 = v0 ^ 0xE100000000000000
        }
        i += 1
    }
    return AesU128(hi: z0, lo: z1)
}

function aes_u128_zero() -> AesU128 {
    return AesU128(hi: 0, lo: 0)
}

function aes_u128_equal(a: AesU128, b: AesU128) -> boolean {
    return a.hi == b.hi and a.lo == b.lo
}

function aes_ghash(h: AesU128, data: Bytes, length: integer) -> AesU128 {
    let mutable y = aes_u128_zero()
    let mutable offset = 0
    while offset < length {
        let mutable hi = 0
        let mutable lo = 0
        let mutable i = 0
        while i < 8 {
            let mutable byte_value = 0
            if offset + i < length then {
                byte_value = _runtime_bytes_get(data, offset + i) & 255
            }
            hi = (hi << 8) | byte_value
            byte_value = 0
            if offset + 8 + i < length then {
                byte_value = _runtime_bytes_get(data, offset + 8 + i) & 255
            }
            lo = (lo << 8) | byte_value
            i += 1
        }
        let block = AesU128(hi: hi, lo: lo)
        y = aes_gf128_mul(AesU128(hi: y.hi ^ block.hi, lo: y.lo ^ block.lo), h)
        offset += 16
    }
    return y
}

function aes_gcm_h(cipher: Block) -> AesU128 {
    let zero = bytes.new(16)
    let mutable i = 0
    while i < 16 {
        bytes.append(zero, 0)
        i += 1
    }
    when aes_encrypt_block(cipher, zero) is {
        Result.ok(value: encrypted) => {
            let hi = crypto.read_u64_be(encrypted, 0)
            let lo = crypto.read_u64_be(encrypted, 8)
            return AesU128(hi: hi, lo: lo)
        }
        Result.error(problem: e) => { }
    }
    return aes_u128_zero()
}

function aes_gcm_j0(h: AesU128, nonce: Bytes) -> Bytes {
    let nonce_len = bytes.length(nonce)
    let j0 = bytes.new(16)
    if nonce_len == 12 then {
        bytes.append_bytes(j0, nonce)
        bytes.append(j0, 0)
        bytes.append(j0, 0)
        bytes.append(j0, 0)
        bytes.append(j0, 1)
        return j0
    }
    let data = bytes.new()
    bytes.append_bytes(data, nonce)
    let remainder = nonce_len % 16
    if remainder != 0 then {
        let mutable pad = 16 - remainder
        while pad > 0 {
            bytes.append(data, 0)
            pad -= 1
        }
    }
    let mutable zero = 0
    while zero < 8 {
        bytes.append(data, 0)
        zero += 1
    }
    let bit_length = nonce_len * 8
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(data, (bit_length >> shift) & 255)
        shift -= 8
    }
    let gh = aes_ghash(h, data, bytes.length(data))
    let full = bytes.new(16)
    crypto.append_u64_be(full, gh.hi)
    crypto.append_u64_be(full, gh.lo)
    return full
}

function aes_gcm_inc32(counter: Bytes) {
    let value = crypto.read_u32_be(counter, 12) + 1
    let v = value & 4294967295
    bytes.set(counter, 12, (v >> 24) & 255)
    bytes.set(counter, 13, (v >> 16) & 255)
    bytes.set(counter, 14, (v >> 8) & 255)
    bytes.set(counter, 15, v & 255)
}

function aes_gcm_ctr_xor(cipher: Block, j0: Bytes, data: Bytes) -> Result<Bytes, Error> {
    let out = bytes.new(bytes.length(data))
    let mutable counter = bytes.copy(j0)
    let mutable offset = 0
    while offset < bytes.length(data) {
        aes_gcm_inc32(counter)
        when aes_encrypt_block(cipher, counter) is {
            Result.ok(value: keystream) => {
                let mutable i = 0
                while i < 16 and offset + i < bytes.length(data) {
                    let b = (_runtime_bytes_get(data, offset + i) ^ _runtime_bytes_get(keystream, i)) & 255
                    bytes.append(out, b)
                    i += 1
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        offset += 16
    }
    return Result.ok(value: out)
}

function aes_gcm_tag(cipher: Block, h: AesU128, j0: Bytes, aad: Bytes, ciphertext: Bytes) -> Bytes {
    let aad_len = bytes.length(aad)
    let ct_len = bytes.length(ciphertext)
    let mutable total = aad_len + 15 - ((aad_len + 15) % 16)
    let padded_ct = ct_len + 15 - ((ct_len + 15) % 16)
    total = total + padded_ct + 16
    let data = bytes.new()
    bytes.append_bytes(data, aad)
    let mutable pad = (16 - (aad_len % 16)) % 16
    while pad > 0 {
        bytes.append(data, 0)
        pad -= 1
    }
    bytes.append_bytes(data, ciphertext)
    pad = (16 - (ct_len % 16)) % 16
    while pad > 0 {
        bytes.append(data, 0)
        pad -= 1
    }
    let aad_bits = aad_len * 8
    let ct_bits = ct_len * 8
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(data, (aad_bits >> shift) & 255)
        shift -= 8
    }
    shift = 56
    while shift >= 0 {
        bytes.append(data, (ct_bits >> shift) & 255)
        shift -= 8
    }
    let s = aes_ghash(h, data, bytes.length(data))
    when aes_encrypt_block(cipher, j0) is {
        Result.ok(value: ej0) => {
            let tag = bytes.new(16)
            let mutable i = 0
            while i < 16 {
                let ek = _runtime_bytes_get(ej0, i) & 255
                let mutable s_byte = 0
                if i < 8 then {
                    s_byte = (aes_shr64(s.hi, (7 - i) * 8)) & 255
                } else {
                    s_byte = (aes_shr64(s.lo, (15 - i) * 8)) & 255
                }
                bytes.append(tag, (ek ^ s_byte) & 255)
                i += 1
            }
            return tag
        }
        Result.error(problem: e) => { }
    }
    return bytes.new()
}

function aes_new_gcm(cipher: Block, nonce_size: integer = 12, tag_size: integer = 16) -> Aead {
    return Aead(cipher: cipher, nonce_size: nonce_size, tag_size: tag_size)
}

function aes_aead_nonce_size(aead: Aead) -> integer {
    return aead.nonce_size
}

function aes_aead_overhead(aead: Aead) -> integer {
    return aead.tag_size
}

function aes_aead_seal(aead: Aead, nonce: Bytes, plaintext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if bytes.length(nonce) != aead.nonce_size then {
        return Result.error(problem: aes_error("aes: incorrect nonce length"))
    }
    if aead.tag_size < 12 or aead.tag_size > 16 then {
        return Result.error(problem: aes_error("aes: invalid tag size"))
    }
    let h = aes_gcm_h(aead.cipher)
    let j0 = aes_gcm_j0(h, nonce)
    when aes_gcm_ctr_xor(aead.cipher, j0, plaintext) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ciphertext) => {
            let tag = aes_gcm_tag(aead.cipher, h, j0, aad, ciphertext)
            let out = bytes.new()
            bytes.append_bytes(out, ciphertext)
            let mutable i = 0
            while i < aead.tag_size {
                bytes.append(out, _runtime_bytes_get(tag, i) & 255)
                i += 1
            }
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: aes_error("aes: seal failed"))
}

function aes_aead_open(aead: Aead, nonce: Bytes, sealed: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if bytes.length(nonce) != aead.nonce_size then {
        return Result.error(problem: aes_error("aes: incorrect nonce length"))
    }
    if aead.tag_size < 12 or aead.tag_size > 16 then {
        return Result.error(problem: aes_error("aes: invalid tag size"))
    }
    if bytes.length(sealed) < aead.tag_size then {
        return Result.error(problem: aes_error("aes: ciphertext too short"))
    }
    let ct_len = bytes.length(sealed) - aead.tag_size
    let ciphertext = bytes.slice(sealed, 0, ct_len)
    let tag = bytes.slice(sealed, ct_len, bytes.length(sealed))
    let h = aes_gcm_h(aead.cipher)
    let j0 = aes_gcm_j0(h, nonce)
    let expected = aes_gcm_tag(aead.cipher, h, j0, aad, ciphertext)
    let mutable difference = 0
    let mutable i = 0
    while i < aead.tag_size {
        difference = difference | ((_runtime_bytes_get(tag, i) ^ _runtime_bytes_get(expected, i)) & 255)
        i += 1
    }
    if difference != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "aes: message authentication failed"))
    }
    return aes_gcm_ctr_xor(aead.cipher, j0, ciphertext)
}

function aes_gcm_seal(cipher: Block, nonce: Bytes, plaintext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    return aes_aead_seal(aes_new_gcm(cipher), nonce, plaintext, aad)
}

function aes_gcm_open(cipher: Block, nonce: Bytes, sealed: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    return aes_aead_open(aes_new_gcm(cipher), nonce, sealed, aad)
}


// ------------------------------------------------------------- random-nonce GCM

record RandomNonceAead {
    inner: Aead,
}

function aes_new_gcm_with_random_nonce(cipher: Block) -> Result<RandomNonceAead, Error> {
    return Result.ok(value: RandomNonceAead(inner: aes_new_gcm(cipher)))
}

function aes_random_nonce_aead_nonce_size(aead: RandomNonceAead) -> integer {
    return 0
}

function aes_random_nonce_aead_overhead(aead: RandomNonceAead) -> integer {
    return 12 + 16
}

function aes_random_nonce_aead_seal(aead: RandomNonceAead, plaintext: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    let nonce_result = crypto.random_bytes(12)
    when nonce_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: nonce) => {
            let sealed = aes_aead_seal(aead.inner, nonce, plaintext, aad)
            when sealed is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: body) => {
                    let out = bytes.new()
                    bytes.append_bytes(out, nonce)
                    bytes.append_bytes(out, body)
                    return Result.ok(value: out)
                }
            }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "aes: random nonce seal failed"))
}

function aes_random_nonce_aead_open(aead: RandomNonceAead, sealed: Bytes, aad: Bytes) -> Result<Bytes, Error> {
    if bytes.length(sealed) < 12 + 16 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "aes: ciphertext too short"))
    }
    let nonce = bytes.slice(sealed, 0, 12)
    let body = bytes.slice(sealed, 12, bytes.length(sealed))
    return aes_aead_open(aead.inner, nonce, body, aad)
}
