// X standard library: RC4 stream cipher (module rc4)
//
// Implements the classic RC4 keystream generator (KSA + PRGA) as specified by
// the cipher's original description.  RC4 is provided for compatibility with
// legacy protocols; it is not suitable for new designs.  Verified against the
// standard published test vectors.

module rc4

import bytes
import errors

record Rc4KeySizeError {
    length: integer,
}

record Cipher {
    key: Bytes,
    s: [integer],
    i: integer,
    j: integer,
}

function rc4_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function rc4_init_state(mutable cipher: Cipher) {
    let mutable index = 0
    while index < 256 {
        cipher.s[index] = index
        index += 1
    }
    let key_len = bytes.length(cipher.key)
    let mutable j = 0
    index = 0
    while index < 256 {
        j = (j + cipher.s[index] + (_runtime_bytes_get(cipher.key, index % key_len) & 255)) & 255
        let temp = cipher.s[index]
        cipher.s[index] = cipher.s[j]
        cipher.s[j] = temp
        index += 1
    }
    cipher.i = 0
    cipher.j = 0
}

function rc4_key_size_error_error(err: Rc4KeySizeError) -> string {
    return "crypto/rc4: invalid key size " + string(err.length)
}

function rc4_new_cipher(key: Bytes) -> Result<Cipher, Error> {
    if bytes.length(key) == 0 then {
        return Result.error(problem: rc4_error("crypto/rc4: invalid key size 0"))
    }
    let mutable s: [integer] = []
    let mutable index = 0
    while index < 256 {
        s.push(index)
        index += 1
    }
    let mutable cipher = Cipher(key: bytes.copy(key), s: s, i: 0, j: 0)
    rc4_init_state(cipher)
    return Result.ok(value: cipher)
}

function rc4_reset(mutable cipher: Cipher) {
    rc4_init_state(cipher)
}

function rc4_xor_key_stream(mutable cipher: Cipher, input: Bytes) -> Bytes {
    let out = bytes.new(bytes.length(input))
    let mutable i = cipher.i
    let mutable j = cipher.j
    let mutable offset = 0
    while offset < bytes.length(input) {
        i = (i + 1) & 255
        j = (j + cipher.s[i]) & 255
        let temp = cipher.s[i]
        cipher.s[i] = cipher.s[j]
        cipher.s[j] = temp
        let k = cipher.s[(cipher.s[i] + cipher.s[j]) & 255]
        bytes.append(out, ((_runtime_bytes_get(input, offset) & 255) ^ k) & 255)
        offset += 1
    }
    cipher.i = i
    cipher.j = j
    return out
}
