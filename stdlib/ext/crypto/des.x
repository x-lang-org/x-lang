// X standard library: DES and Triple DES block cipher (module des)
//
// Implements the Data Encryption Standard (FIPS 46-3) and Triple DES
// (EDE) using the standard bit permutations and S-boxes. Tested against
// the classic FIPS DES vector and a Triple DES reference vector.

module des

import bytes
import errors

constant DES_BLOCK_SIZE = 8

record DesCipher {
    keys: [integer],
}

record TripleDesCipher {
    k1: DesCipher,
    k2: DesCipher,
    k3: DesCipher,
}

record DesKeySizeError {
    length: integer,
}

function des_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function des_key_size_error_error(err: DesKeySizeError) -> string {
    return "crypto/des: invalid key size " + string(err.length)
}

function des_block_size() -> integer {
    return DES_BLOCK_SIZE
}

function des_ip_table() -> [integer] {
    return [57, 49, 41, 33, 25, 17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3, 61, 53, 45, 37, 29, 21, 13, 5, 63, 55, 47, 39, 31, 23, 15, 7, 56, 48, 40, 32, 24, 16, 8, 0, 58, 50, 42, 34, 26, 18, 10, 2, 60, 52, 44, 36, 28, 20, 12, 4, 62, 54, 46, 38, 30, 22, 14, 6]
}

function des_fp_table() -> [integer] {
    return [39, 7, 47, 15, 55, 23, 63, 31, 38, 6, 46, 14, 54, 22, 62, 30, 37, 5, 45, 13, 53, 21, 61, 29, 36, 4, 44, 12, 52, 20, 60, 28, 35, 3, 43, 11, 51, 19, 59, 27, 34, 2, 42, 10, 50, 18, 58, 26, 33, 1, 41, 9, 49, 17, 57, 25, 32, 0, 40, 8, 48, 16, 56, 24]
}

function des_expansion_table() -> [integer] {
    return [31, 0, 1, 2, 3, 4, 3, 4, 5, 6, 7, 8, 7, 8, 9, 10, 11, 12, 11, 12, 13, 14, 15, 16, 15, 16, 17, 18, 19, 20, 19, 20, 21, 22, 23, 24, 23, 24, 25, 26, 27, 28, 27, 28, 29, 30, 31, 0]
}

function des_p_table() -> [integer] {
    return [15, 6, 19, 20, 28, 11, 27, 16, 0, 14, 22, 25, 4, 17, 30, 9, 1, 7, 23, 13, 31, 26, 2, 8, 18, 12, 29, 5, 21, 10, 3, 24]
}

function des_pc1_table() -> [integer] {
    return [56, 48, 40, 32, 24, 16, 8, 0, 57, 49, 41, 33, 25, 17, 9, 1, 58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35, 62, 54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 60, 52, 44, 36, 28, 20, 12, 4, 27, 19, 11, 3]
}

function des_pc2_table() -> [integer] {
    return [13, 16, 10, 23, 0, 4, 2, 27, 14, 5, 20, 9, 22, 18, 11, 3, 25, 7, 15, 6, 26, 19, 12, 1, 40, 51, 30, 36, 46, 54, 29, 39, 50, 44, 32, 47, 43, 48, 38, 55, 33, 52, 45, 41, 49, 35, 28, 31]
}

function des_sboxes() -> [integer] {
    return [14, 4, 13, 1, 2, 15, 11, 8, 3, 10, 6, 12, 5, 9, 0, 7, 0, 15, 7, 4, 14, 2, 13, 1, 10, 6, 12, 11, 9, 5, 3, 8, 4, 1, 14, 8, 13, 6, 2, 11, 15, 12, 9, 7, 3, 10, 5, 0, 15, 12, 8, 2, 4, 9, 1, 7, 5, 11, 3, 14, 10, 0, 6, 13, 15, 1, 8, 14, 6, 11, 3, 4, 9, 7, 2, 13, 12, 0, 5, 10, 3, 13, 4, 7, 15, 2, 8, 14, 12, 0, 1, 10, 6, 9, 11, 5, 0, 14, 7, 11, 10, 4, 13, 1, 5, 8, 12, 6, 9, 3, 2, 15, 13, 8, 10, 1, 3, 15, 4, 2, 11, 6, 7, 12, 0, 5, 14, 9, 10, 0, 9, 14, 6, 3, 15, 5, 1, 13, 12, 7, 11, 4, 2, 8, 13, 7, 0, 9, 3, 4, 6, 10, 2, 8, 5, 14, 12, 11, 15, 1, 13, 6, 4, 9, 8, 15, 3, 0, 11, 1, 2, 12, 5, 10, 14, 7, 1, 10, 13, 0, 6, 9, 8, 7, 4, 15, 14, 3, 11, 5, 2, 12, 7, 13, 14, 3, 0, 6, 9, 10, 1, 2, 8, 5, 11, 12, 4, 15, 13, 8, 11, 5, 6, 15, 0, 3, 4, 7, 2, 12, 1, 10, 14, 9, 10, 6, 9, 0, 12, 11, 7, 13, 15, 1, 3, 14, 5, 2, 8, 4, 3, 15, 0, 6, 10, 1, 13, 8, 9, 4, 5, 11, 12, 7, 2, 14, 2, 12, 4, 1, 7, 10, 11, 6, 8, 5, 3, 15, 13, 0, 14, 9, 14, 11, 2, 12, 4, 7, 13, 1, 5, 0, 15, 10, 3, 9, 8, 6, 4, 2, 1, 11, 10, 13, 7, 8, 15, 9, 12, 5, 6, 3, 0, 14, 11, 8, 12, 7, 1, 14, 2, 13, 6, 15, 0, 9, 10, 4, 5, 3, 12, 1, 10, 15, 9, 2, 6, 8, 0, 13, 3, 4, 14, 7, 5, 11, 10, 15, 4, 2, 7, 12, 9, 5, 6, 1, 13, 14, 0, 11, 3, 8, 9, 14, 15, 5, 2, 8, 12, 3, 7, 0, 4, 10, 1, 13, 11, 6, 4, 3, 2, 12, 9, 5, 15, 10, 11, 14, 1, 7, 6, 0, 8, 13, 4, 11, 2, 14, 15, 0, 8, 13, 3, 12, 9, 7, 5, 10, 6, 1, 13, 0, 11, 7, 4, 9, 1, 10, 14, 3, 5, 12, 2, 15, 8, 6, 1, 4, 11, 13, 12, 3, 7, 14, 10, 15, 6, 8, 0, 5, 9, 2, 6, 11, 13, 8, 1, 4, 10, 7, 9, 5, 0, 15, 14, 2, 3, 12, 13, 2, 8, 4, 6, 15, 11, 1, 10, 9, 3, 14, 5, 0, 12, 7, 1, 15, 13, 8, 10, 3, 7, 4, 12, 5, 6, 11, 0, 14, 9, 2, 7, 11, 4, 1, 9, 12, 14, 2, 0, 6, 10, 13, 15, 3, 5, 8, 2, 1, 14, 7, 4, 10, 8, 13, 15, 12, 9, 0, 3, 5, 6, 11]
}

function des_shifts() -> [integer] {
    return [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1]
}

function des_bytes_to_bits(data: Bytes) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < bytes.length(data) {
        let b = _runtime_bytes_get(data, i) & 255
        let mutable k = 7
        while k >= 0 {
            out.push((b >> k) & 1)
            k -= 1
        }
        i += 1
    }
    return out
}

function des_bits_to_bytes(bits: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i * 8 < bits.length() {
        let mutable b = 0
        let mutable k = 0
        while k < 8 {
            b = (b << 1) | (bits[i * 8 + k] & 1)
            k += 1
        }
        bytes.append(out, b)
        i += 1
    }
    return out
}

function des_permute_bits(bits: [integer], table: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < table.length() {
        out.push(bits[table[i]] & 1)
        i += 1
    }
    return out
}

function des_rotate_left(bits: [integer], count: integer) -> [integer] {
    let n = bits.length()
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        out.push(bits[(i + count) % n])
        i += 1
    }
    return out
}

function des_make_keys(key: Bytes) -> [integer] {
    let key_bits = des_bytes_to_bits(key)
    let selected = des_permute_bits(key_bits, des_pc1_table())
    let shifts = des_shifts()
    let pc2 = des_pc2_table()
    let mutable c: [integer] = []
    let mutable d: [integer] = []
    let mutable i = 0
    while i < 28 {
        c.push(selected[i])
        d.push(selected[28 + i])
        i += 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < 16 {
        let shift = shifts[i]
        c = des_rotate_left(c, shift)
        d = des_rotate_left(d, shift)
        let mutable combined: [integer] = []
        let mutable j = 0
        while j < 28 {
            combined.push(c[j])
            j += 1
        }
        j = 0
        while j < 28 {
            combined.push(d[j])
            j += 1
        }
        let subkey = des_permute_bits(combined, pc2)
        j = 0
        while j < 48 {
            out.push(subkey[j])
            j += 1
        }
        i += 1
    }
    return out
}

function des_new_cipher(key: Bytes) -> Result<DesCipher, Error> {
    if bytes.length(key) != 8 then {
        return Result.error(problem: des_error("crypto/des: invalid key size " + string(bytes.length(key))))
    }
    return Result.ok(value: DesCipher(keys: des_make_keys(key)))
}

function des_new_triple_des_cipher(key: Bytes) -> Result<TripleDesCipher, Error> {
    let n = bytes.length(key)
    if n != 24 then {
        return Result.error(problem: des_error("crypto/des: invalid key size " + string(n)))
    }
    let k1 = DesCipher(keys: des_make_keys(bytes.slice(key, 0, 8)))
    let k2 = DesCipher(keys: des_make_keys(bytes.slice(key, 8, 16)))
    let k3 = DesCipher(keys: des_make_keys(bytes.slice(key, 16, 24)))
    return Result.ok(value: TripleDesCipher(k1: k1, k2: k2, k3: k3))
}

function des_subkey(keys: [integer], round: integer) -> [integer] {
    let mutable out: [integer] = []
    let offset = round * 48
    let mutable i = 0
    while i < 48 {
        out.push(keys[offset + i])
        i += 1
    }
    return out
}

function des_xor_bits(first: [integer], second: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < first.length() {
        out.push(first[i] ^ second[i])
        i += 1
    }
    return out
}

function des_f(right: [integer], subkey: [integer]) -> [integer] {
    let expanded = des_permute_bits(right, des_expansion_table())
    let mixed = des_xor_bits(expanded, subkey)
    let sboxes = des_sboxes()
    let mutable substituted: [integer] = []
    let mutable box = 0
    while box < 8 {
        let offset = box * 6
        let row = mixed[offset] * 2 + mixed[offset + 5]
        let col = mixed[offset + 1] * 8 + mixed[offset + 2] * 4 + mixed[offset + 3] * 2 + mixed[offset + 4]
        let value = sboxes[box * 64 + row * 16 + col]
        let mutable bit = 3
        while bit >= 0 {
            substituted.push((value >> bit) & 1)
            bit -= 1
        }
        box += 1
    }
    return des_permute_bits(substituted, des_p_table())
}

function des_crypt_bits(cipher: DesCipher, block: Bytes, decrypt: boolean) -> Bytes {
    let input = des_bytes_to_bits(block)
    let permuted = des_permute_bits(input, des_ip_table())
    let mutable left: [integer] = []
    let mutable right: [integer] = []
    let mutable i = 0
    while i < 32 {
        left.push(permuted[i])
        right.push(permuted[32 + i])
        i += 1
    }
    let mutable round = 0
    while round < 16 {
        let mutable key_round = round
        if decrypt then { key_round = 15 - round }
        let subkey = des_subkey(cipher.keys, key_round)
        let f = des_f(right, subkey)
        let next_right = des_xor_bits(left, f)
        left = right
        right = next_right
        round += 1
    }
    let mutable preoutput: [integer] = []
    i = 0
    while i < 32 {
        preoutput.push(right[i])
        i += 1
    }
    i = 0
    while i < 32 {
        preoutput.push(left[i])
        i += 1
    }
    let final_bits = des_permute_bits(preoutput, des_fp_table())
    return des_bits_to_bytes(final_bits)
}

function des_encrypt_block(cipher: DesCipher, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 8 then {
        return Result.error(problem: des_error("crypto/des: input not full block"))
    }
    return Result.ok(value: des_crypt_bits(cipher, block, false))
}

function des_decrypt_block(cipher: DesCipher, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 8 then {
        return Result.error(problem: des_error("crypto/des: input not full block"))
    }
    return Result.ok(value: des_crypt_bits(cipher, block, true))
}

function des_triple_encrypt_block(cipher: TripleDesCipher, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 8 then {
        return Result.error(problem: des_error("crypto/des: input not full block"))
    }
    let first = des_crypt_bits(cipher.k1, block, false)
    let second = des_crypt_bits(cipher.k2, first, true)
    let third = des_crypt_bits(cipher.k3, second, false)
    return Result.ok(value: third)
}

function des_triple_decrypt_block(cipher: TripleDesCipher, block: Bytes) -> Result<Bytes, Error> {
    if bytes.length(block) != 8 then {
        return Result.error(problem: des_error("crypto/des: input not full block"))
    }
    let first = des_crypt_bits(cipher.k3, block, true)
    let second = des_crypt_bits(cipher.k2, first, false)
    let third = des_crypt_bits(cipher.k1, second, true)
    return Result.ok(value: third)
}
