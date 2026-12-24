// X standard library: RSA PKCS#1 v1.5 encryption and signatures using bigint
// modular exponentiation (module rsa)
//
// Implements RSASSA-PKCS1-v1_5 and RSAES-PKCS1-v1_5 (RFC 8017) with SHA-1,
// SHA-224, SHA-256, SHA-384 and SHA-512 DigestInfo encodings.  Key parsing and
// ASN.1 encoding live in the x509 module; this module provides the raw
// operations and is tested against OpenSSL-generated signatures.

module rsa

import bigint
import bytes
import crand
import crypto
import errors
import hex

record RsaPublicKey {
    n: BigInt,
    e: BigInt,
}

record CRTValue {
    exp: BigInt,
    coeff: BigInt,
    r: BigInt,
}

record PrecomputedValues {
    dp: BigInt,
    dq: BigInt,
    qinv: BigInt,
    crt_values: [CRTValue],
}

record RsaPrivateKey {
    public_key: RsaPublicKey,
    d: BigInt,
    p: BigInt,
    q: BigInt,
    primes: [BigInt],
    precomputed: PrecomputedValues,
}

record PSSOptions {
    salt_length: integer,
    hash_kind: string,
}

record OAEPOptions {
    hash_kind: string,
    label: Bytes,
    mgf_hash_kind: string,
}

record PKCS1v15DecryptOptions {
    session_key_len: integer,
}

constant RSA_PSS_SALT_LENGTH_AUTO = 0
constant RSA_PSS_SALT_LENGTH_EQUALS_HASH = -1

function rsa_input_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function rsa_verification_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "crypto/rsa: verification error")
}

function rsa_from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { _runtime_fail("rsa: invalid hex constant") }
    }
    return bytes.new()
}

function rsa_digest_prefix(hash_kind: string) -> Bytes {
    if hash_kind == "SHA-1" or hash_kind == "SHA1" then {
        return rsa_from_hex("3021300906052b0e03021a05000414")
    }
    if hash_kind == "SHA-224" or hash_kind == "SHA224" then {
        return rsa_from_hex("302d300d06096086480165030402040500041c")
    }
    if hash_kind == "SHA-256" or hash_kind == "SHA256" then {
        return rsa_from_hex("3031300d060960864801650304020105000420")
    }
    if hash_kind == "SHA-384" or hash_kind == "SHA384" then {
        return rsa_from_hex("3041300d060960864801650304020205000430")
    }
    if hash_kind == "SHA-512" or hash_kind == "SHA512" then {
        return rsa_from_hex("3051300d060960864801650304020305000440")
    }
    return rsa_from_hex("3031300d060960864801650304020105000420")
}

function rsa_hash(hash_kind: string, message: Bytes) -> Bytes {
    if hash_kind == "SHA-1" or hash_kind == "SHA1" then {
        return crypto.sha1(message)
    }
    if hash_kind == "SHA-224" or hash_kind == "SHA224" then {
        return crypto.sha224(message)
    }
    if hash_kind == "SHA-384" or hash_kind == "SHA384" then {
        return crypto.sha384(message)
    }
    if hash_kind == "SHA-512" or hash_kind == "SHA512" then {
        return crypto.sha512(message)
    }
    return crypto.sha256(message)
}

function rsa_public_key(n: BigInt, e: BigInt) -> RsaPublicKey {
    return RsaPublicKey(n: bigint_copy(n), e: bigint_copy(e))
}

function rsa_private_key(public: RsaPublicKey, d: BigInt, p: BigInt, q: BigInt) -> RsaPrivateKey {
    let mutable primes: [BigInt] = []
    primes.push(bigint_copy(p))
    primes.push(bigint_copy(q))
    let mutable crt: [CRTValue] = []
    let zero = bigint_from_integer(0)
    return RsaPrivateKey(public_key: public, d: bigint_copy(d), p: bigint_copy(p), q: bigint_copy(q), primes: primes, precomputed: PrecomputedValues(dp: zero, dq: zero, qinv: zero, crt_values: crt))
}

function rsa_size(public: RsaPublicKey) -> integer {
    return (bigint_bit_length(public.n) + 7) / 8
}

function rsa_private_key_size(private: RsaPrivateKey) -> integer {
    return rsa_size(private.public_key)
}

function rsa_i2osp(value: BigInt, length: integer) -> Result<Bytes, Error> {
    let raw = bigint_bytes(value)
    if bytes.length(raw) > length then {
        return Result.error(problem: rsa_input_error("rsa: integer too large"))
    }
    let out = bytes.new(length)
    let mutable pad = length - bytes.length(raw)
    while pad > 0 {
        bytes.append(out, 0)
        pad -= 1
    }
    bytes.append_bytes(out, raw)
    return Result.ok(value: out)
}

function rsa_pkcs1v15_signature_block(size: integer, hash_kind: string, digest: Bytes) -> Result<Bytes, Error> {
    let prefix = rsa_digest_prefix(hash_kind)
    let t_length = bytes.length(prefix) + bytes.length(digest)
    if size < t_length + 11 then {
        return Result.error(problem: rsa_input_error("rsa: message too long for RSA key size"))
    }
    let em = bytes.new(size)
    bytes.append(em, 0)
    bytes.append(em, 1)
    let mutable ps = size - t_length - 3
    while ps > 0 {
        bytes.append(em, 255)
        ps -= 1
    }
    bytes.append(em, 0)
    bytes.append_bytes(em, prefix)
    bytes.append_bytes(em, digest)
    return Result.ok(value: em)
}

function rsa_sign_pkcs1v15(private: RsaPrivateKey, hash_kind: string, digest: Bytes) -> Result<Bytes, Error> {
    let public = private.public_key
    let size = rsa_size(public)
    let block = rsa_pkcs1v15_signature_block(size, hash_kind, digest)
    when block is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: em) => {
            let m = bigint_set_bytes(em)
            let s = bigint_pow_mod(m, private.d, public.n)
            return rsa_i2osp(s, size)
        }
    }
    return Result.error(problem: rsa_input_error("rsa: signing failed"))
}

function rsa_verify_pkcs1v15(public: RsaPublicKey, hash_kind: string, digest: Bytes, signature: Bytes) -> Result<unit, Error> {
    let size = rsa_size(public)
    if bytes.length(signature) != size then {
        return Result.error(problem: rsa_verification_error())
    }
    let expected_result = rsa_pkcs1v15_signature_block(size, hash_kind, digest)
    when expected_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: expected) => {
            let s = bigint_set_bytes(signature)
            if bigint_compare(s, public.n) >= 0 then {
                return Result.error(problem: rsa_verification_error())
            }
            let m = bigint_pow_mod(s, public.e, public.n)
            let actual_result = rsa_i2osp(m, size)
            when actual_result is {
                Result.error(problem: e) => { return Result.error(problem: rsa_verification_error()) }
                Result.ok(value: actual) => {
                    if bytes.equal(actual, expected) then {
                        return Result.ok(value: ())
                    }
                    return Result.error(problem: rsa_verification_error())
                }
            }
        }
    }
    return Result.error(problem: rsa_verification_error())
}

function rsa_sign_hash(private: RsaPrivateKey, hash_kind: string, message: Bytes) -> Result<Bytes, Error> {
    let digest = rsa_hash(hash_kind, message)
    return rsa_sign_pkcs1v15(private, hash_kind, digest)
}

function rsa_verify_hash(public: RsaPublicKey, hash_kind: string, message: Bytes, signature: Bytes) -> Result<unit, Error> {
    let digest = rsa_hash(hash_kind, message)
    return rsa_verify_pkcs1v15(public, hash_kind, digest, signature)
}

function rsa_encrypt_pkcs1v15(public: RsaPublicKey, message: Bytes) -> Result<Bytes, Error> {
    let size = rsa_size(public)
    if bytes.length(message) > size - 11 then {
        return Result.error(problem: rsa_input_error("rsa: message too long for RSA key size"))
    }
    let ps_length = size - bytes.length(message) - 3
    let em = bytes.new(size)
    bytes.append(em, 0)
    bytes.append(em, 2)
    let mutable remaining = ps_length
    while remaining > 0 {
        let random = crypto.random_bytes(remaining)
        when random is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: chunk) => {
                let mutable i = 0
                while i < bytes.length(chunk) and remaining > 0 {
                    let value = _runtime_bytes_get(chunk, i) & 255
                    if value != 0 then {
                        bytes.append(em, value)
                        remaining -= 1
                    }
                    i += 1
                }
            }
        }
    }
    bytes.append(em, 0)
    bytes.append_bytes(em, message)
    let m = bigint_set_bytes(em)
    let c = bigint_pow_mod(m, public.e, public.n)
    return rsa_i2osp(c, size)
}

function rsa_decrypt_pkcs1v15(private: RsaPrivateKey, ciphertext: Bytes) -> Result<Bytes, Error> {
    let public = private.public_key
    let size = rsa_size(public)
    if bytes.length(ciphertext) != size then {
        return Result.error(problem: rsa_verification_error())
    }
    let c = bigint_set_bytes(ciphertext)
    let m = bigint_pow_mod(c, private.d, public.n)
    let em_result = rsa_i2osp(m, size)
    when em_result is {
        Result.error(problem: e) => { return Result.error(problem: rsa_verification_error()) }
        Result.ok(value: em) => {
            if (_runtime_bytes_get(em, 0) & 255) != 0 or (_runtime_bytes_get(em, 1) & 255) != 2 then {
                return Result.error(problem: rsa_verification_error())
            }
            let mutable separator = -1
            let mutable i = 2
            while i < size {
                if (_runtime_bytes_get(em, i) & 255) == 0 then {
                    separator = i
                    i = size
                } else {
                    i += 1
                }
            }
            if separator < 10 then {
                return Result.error(problem: rsa_verification_error())
            }
            return Result.ok(value: bytes.slice(em, separator + 1, size))
        }
    }
    return Result.error(problem: rsa_verification_error())
}

function rsa_public_key_equal(first: RsaPublicKey, second: RsaPublicKey) -> boolean {
    return bigint_compare(first.n, second.n) == 0 and bigint_compare(first.e, second.e) == 0
}

function rsa_private_key_equal(first: RsaPrivateKey, second: RsaPrivateKey) -> boolean {
    return rsa_public_key_equal(first.public_key, second.public_key) and bigint_compare(first.d, second.d) == 0
}

function rsa_private_key_public(private: RsaPrivateKey) -> RsaPublicKey {
    return private.public_key
}


// ------------------------------------------------------------- errors, OAEP, PSS, key generation

function rsa_err_decryption() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "crypto/rsa: decryption error")
}

function rsa_err_message_too_long() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "crypto/rsa: message too long for RSA key size")
}

function rsa_err_verification() -> Error {
    return rsa_verification_error()
}

function rsa_hash_len(hash_kind: string) -> integer {
    if hash_kind == "SHA-1" or hash_kind == "SHA1" then { return 20 }
    if hash_kind == "SHA-224" or hash_kind == "SHA224" then { return 28 }
    if hash_kind == "SHA-384" or hash_kind == "SHA384" then { return 48 }
    if hash_kind == "SHA-512" or hash_kind == "SHA512" then { return 64 }
    return 32
}

function rsa_xor_bytes(first: Bytes, second: Bytes) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < bytes.length(first) and i < bytes.length(second) {
        bytes.append(out, ((_runtime_bytes_get(first, i) & 255) ^ (_runtime_bytes_get(second, i) & 255)))
        i += 1
    }
    return out
}

function rsa_mgf1(seed: Bytes, mask_len: integer, hash_kind: string) -> Bytes {
    let out = bytes.new()
    let mutable counter = 0
    while bytes.length(out) < mask_len {
        let input = bytes.new()
        bytes.append_bytes(input, seed)
        bytes.append(input, (counter >> 24) & 255)
        bytes.append(input, (counter >> 16) & 255)
        bytes.append(input, (counter >> 8) & 255)
        bytes.append(input, counter & 255)
        let digest = rsa_hash(hash_kind, input)
        let mutable j = 0
        while j < bytes.length(digest) and bytes.length(out) < mask_len {
            bytes.append(out, _runtime_bytes_get(digest, j) & 255)
            j += 1
        }
        counter += 1
    }
    return out
}

function rsa_encrypt_oaep_with_options(public: RsaPublicKey, message: Bytes, options: OAEPOptions) -> Result<Bytes, Error> {
    let size = rsa_size(public)
    let h_len = rsa_hash_len(options.hash_kind)
    let mutable mut_hash = options.hash_kind
    if options.mgf_hash_kind != "" then { mut_hash = options.mgf_hash_kind }
    if bytes.length(message) > size - 2 * h_len - 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: message too long for RSA key size"))
    }
    let l_hash = rsa_hash(options.hash_kind, options.label)
    let db = bytes.new()
    bytes.append_bytes(db, l_hash)
    let ps_len = size - bytes.length(message) - 2 * h_len - 2
    let mutable i = 0
    while i < ps_len {
        bytes.append(db, 0)
        i += 1
    }
    bytes.append(db, 1)
    bytes.append_bytes(db, message)
    let seed_result = crypto.random_bytes(h_len)
    let mutable seed = bytes.new()
    when seed_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: raw_seed) => { seed = raw_seed }
    }
    let db_mask = rsa_mgf1(seed, size - h_len - 1, mut_hash)
    let masked_db = rsa_xor_bytes(db, db_mask)
    let seed_mask = rsa_mgf1(masked_db, h_len, mut_hash)
    let masked_seed = rsa_xor_bytes(seed, seed_mask)
    let em = bytes.new()
    bytes.append(em, 0)
    bytes.append_bytes(em, masked_seed)
    bytes.append_bytes(em, masked_db)
    let m = bigint_set_bytes(em)
    let c = bigint_pow_mod(m, public.e, public.n)
    return rsa_i2osp(c, size)
}

function rsa_encrypt_oaep(public: RsaPublicKey, hash_kind: string, message: Bytes, label: Bytes) -> Result<Bytes, Error> {
    return rsa_encrypt_oaep_with_options(public, message, OAEPOptions(hash_kind: hash_kind, label: label, mgf_hash_kind: hash_kind))
}

function rsa_decrypt_oaep_with_options(private: RsaPrivateKey, ciphertext: Bytes, options: OAEPOptions) -> Result<Bytes, Error> {
    let public = private.public_key
    let size = rsa_size(public)
    if bytes.length(ciphertext) != size then {
        return Result.error(problem: rsa_err_decryption())
    }
    let c = bigint_set_bytes(ciphertext)
    let m = bigint_pow_mod(c, private.d, public.n)
    let em_result = rsa_i2osp(m, size)
    let mutable em = bytes.new()
    when em_result is {
        Result.error(problem: e) => { return Result.error(problem: rsa_err_decryption()) }
        Result.ok(value: raw) => { em = raw }
    }
    let h_len = rsa_hash_len(options.hash_kind)
    let mutable mut_hash = options.hash_kind
    if options.mgf_hash_kind != "" then { mut_hash = options.mgf_hash_kind }
    if size < 2 * h_len + 2 then {
        return Result.error(problem: rsa_err_decryption())
    }
    if (_runtime_bytes_get(em, 0) & 255) != 0 then {
        return Result.error(problem: rsa_err_decryption())
    }
    let masked_seed = bytes.slice(em, 1, 1 + h_len)
    let masked_db = bytes.slice(em, 1 + h_len, size)
    let seed_mask = rsa_mgf1(masked_db, h_len, mut_hash)
    let seed = rsa_xor_bytes(masked_seed, seed_mask)
    let db_mask = rsa_mgf1(seed, size - h_len - 1, mut_hash)
    let db = rsa_xor_bytes(masked_db, db_mask)
    let l_hash = rsa_hash(options.hash_kind, options.label)
    let mutable i = 0
    let mutable mismatch = 0
    while i < h_len {
        mismatch = mismatch | ((_runtime_bytes_get(db, i) & 255) ^ (_runtime_bytes_get(l_hash, i) & 255))
        i += 1
    }
    if mismatch != 0 then {
        return Result.error(problem: rsa_err_decryption())
    }
    let mutable separator = -1
    i = h_len
    while i < bytes.length(db) {
        let value = _runtime_bytes_get(db, i) & 255
        if value == 1 and separator < 0 then {
            separator = i
        } else {
            if value != 0 and separator < 0 then {
                return Result.error(problem: rsa_err_decryption())
            }
        }
        i += 1
    }
    if separator < 0 then {
        return Result.error(problem: rsa_err_decryption())
    }
    return Result.ok(value: bytes.slice(db, separator + 1, bytes.length(db)))
}

function rsa_decrypt_oaep(private: RsaPrivateKey, hash_kind: string, ciphertext: Bytes, label: Bytes) -> Result<Bytes, Error> {
    return rsa_decrypt_oaep_with_options(private, ciphertext, OAEPOptions(hash_kind: hash_kind, label: label, mgf_hash_kind: hash_kind))
}

function rsa_decrypt_pkcs1v15_session_key(private: RsaPrivateKey, ciphertext: Bytes, key_len: integer, fallback: Bytes) -> Result<Bytes, Error> {
    let decrypted = rsa_decrypt_pkcs1v15(private, ciphertext)
    when decrypted is {
        Result.error(problem: e) => { return Result.ok(value: fallback) }
        Result.ok(value: plain) => {
            if bytes.length(plain) == key_len then {
                return Result.ok(value: plain)
            }
            return Result.ok(value: fallback)
        }
    }
    return Result.ok(value: fallback)
}

function rsa_pss_clear_top_bits(mutable data: Bytes, unused: integer) {
    if unused > 0 and bytes.length(data) > 0 then {
        let mask = 255 >> unused
        let first = (_runtime_bytes_get(data, 0) & 255) & mask
        bytes.set(data, 0, first)
    }
}

function rsa_sign_pss(private: RsaPrivateKey, hash_kind: string, digest: Bytes, salt_length: integer = 0) -> Result<Bytes, Error> {
    let public = private.public_key
    let k = rsa_size(public)
    let mod_bits = bigint_bit_length(public.n)
    let em_bits = mod_bits - 1
    let em_len = (em_bits + 7) / 8
    let h_len = rsa_hash_len(hash_kind)
    if em_len < h_len + 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: key too small"))
    }
    let mutable s_len = salt_length
    if s_len == RSA_PSS_SALT_LENGTH_AUTO then {
        s_len = em_len - h_len - 2
    } else if s_len == RSA_PSS_SALT_LENGTH_EQUALS_HASH then {
        s_len = h_len
    }
    if s_len < 0 or s_len > em_len - h_len - 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: salt length too long"))
    }
    let mutable salt = bytes.new()
    if s_len > 0 then {
        let salt_result = crypto.random_bytes(s_len)
        when salt_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: raw) => { salt = raw }
        }
    }
    let m_prime = bytes.new()
    let mutable i = 0
    while i < 8 {
        bytes.append(m_prime, 0)
        i += 1
    }
    bytes.append_bytes(m_prime, digest)
    bytes.append_bytes(m_prime, salt)
    let h = rsa_hash(hash_kind, m_prime)
    let db = bytes.new()
    let ps_len = em_len - s_len - h_len - 2
    i = 0
    while i < ps_len {
        bytes.append(db, 0)
        i += 1
    }
    bytes.append(db, 1)
    bytes.append_bytes(db, salt)
    let db_mask = rsa_mgf1(h, em_len - h_len - 1, hash_kind)
    let mutable masked_db = rsa_xor_bytes(db, db_mask)
    let unused = 8 * em_len - em_bits
    rsa_pss_clear_top_bits(masked_db, unused)
    let em = bytes.new()
    bytes.append_bytes(em, masked_db)
    bytes.append_bytes(em, h)
    bytes.append(em, 188)
    let m = bigint_set_bytes(em)
    let s = bigint_pow_mod(m, private.d, public.n)
    return rsa_i2osp(s, k)
}

function rsa_verify_pss(public: RsaPublicKey, hash_kind: string, digest: Bytes, signature: Bytes, salt_length: integer = 0) -> Result<unit, Error> {
    let k = rsa_size(public)
    if bytes.length(signature) != k then {
        return Result.error(problem: rsa_verification_error())
    }
    let mod_bits = bigint_bit_length(public.n)
    let em_bits = mod_bits - 1
    let em_len = (em_bits + 7) / 8
    let h_len = rsa_hash_len(hash_kind)
    if em_len < h_len + 2 then {
        return Result.error(problem: rsa_verification_error())
    }
    let s = bigint_set_bytes(signature)
    if bigint_compare(s, public.n) >= 0 then {
        return Result.error(problem: rsa_verification_error())
    }
    let m = bigint_pow_mod(s, public.e, public.n)
    let em_result = rsa_i2osp(m, k)
    let mutable em_full = bytes.new()
    when em_result is {
        Result.error(problem: e) => { return Result.error(problem: rsa_verification_error()) }
        Result.ok(value: raw) => { em_full = raw }
    }
    let mutable em = em_full
    if k > em_len then {
        let mutable leading_zero = true
        let mutable idx = 0
        while idx < k - em_len {
            if (_runtime_bytes_get(em_full, idx) & 255) != 0 then { leading_zero = false }
            idx += 1
        }
        if not leading_zero then {
            return Result.error(problem: rsa_verification_error())
        }
        em = bytes.slice(em_full, k - em_len, k)
    } else if k < em_len then {
        return Result.error(problem: rsa_verification_error())
    }
    if (_runtime_bytes_get(em, em_len - 1) & 255) != 188 then {
        return Result.error(problem: rsa_verification_error())
    }
    let db_len = em_len - h_len - 1
    let masked_db = bytes.slice(em, 0, db_len)
    let h = bytes.slice(em, db_len, db_len + h_len)
    let unused = 8 * em_len - em_bits
    if unused > 0 then {
        let top_mask = 255 << (8 - unused)
        if ((_runtime_bytes_get(masked_db, 0) & 255) & top_mask) != 0 then {
            return Result.error(problem: rsa_verification_error())
        }
    }
    let db_mask = rsa_mgf1(h, db_len, hash_kind)
    let mutable db = rsa_xor_bytes(masked_db, db_mask)
    rsa_pss_clear_top_bits(db, unused)
    let mutable separator = -1
    let mutable i = 0
    while i < bytes.length(db) {
        let value = _runtime_bytes_get(db, i) & 255
        if separator < 0 then {
            if value == 1 then {
                separator = i
            } else if value != 0 then {
                return Result.error(problem: rsa_verification_error())
            }
        }
        i += 1
    }
    if separator < 0 then {
        return Result.error(problem: rsa_verification_error())
    }
    let salt_len = bytes.length(db) - separator - 1
    let mutable expected_salt = salt_length
    if expected_salt == RSA_PSS_SALT_LENGTH_EQUALS_HASH then { expected_salt = h_len }
    if expected_salt > 0 and salt_len != expected_salt then {
        return Result.error(problem: rsa_verification_error())
    }
    let salt = bytes.slice(db, separator + 1, bytes.length(db))
    let m_prime = bytes.new()
    i = 0
    while i < 8 {
        bytes.append(m_prime, 0)
        i += 1
    }
    bytes.append_bytes(m_prime, digest)
    bytes.append_bytes(m_prime, salt)
    let expected_h = rsa_hash(hash_kind, m_prime)
    let mutable difference = 0
    i = 0
    while i < h_len {
        difference = difference | ((_runtime_bytes_get(h, i) & 255) ^ (_runtime_bytes_get(expected_h, i) & 255))
        i += 1
    }
    if difference != 0 then {
        return Result.error(problem: rsa_verification_error())
    }
    return Result.ok(value: ())
}

function rsa_should_retry_prime(prime: BigInt, e: BigInt) -> boolean {
    let one = bigint_from_integer(1)
    let p_minus = bigint_sub(prime, one)
    return bigint_is_zero(bigint_mod(p_minus, e)) == false and bigint_is_zero(bigint_mod(e, p_minus)) == false
}

function rsa_generate_key(bits: integer) -> Result<RsaPrivateKey, Error> {
    if bits < 128 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: too few bits"))
    }
    let e = bigint_from_integer(65537)
    let p_bits = (bits + 1) / 2
    let q_bits = bits - p_bits
    let mutable keep_going = true
    let mutable result = rsa_private_key(RsaPublicKey(n: bigint_from_integer(1), e: e), bigint_from_integer(0), bigint_from_integer(0), bigint_from_integer(0))
    while keep_going {
        let p_result = crand.prime(p_bits)
        let q_result = crand.prime(q_bits)
        when p_result is {
            Result.error(problem: err) => { return Result.error(problem: err) }
            Result.ok(value: p) => {
                when q_result is {
                    Result.error(problem: err) => { return Result.error(problem: err) }
                    Result.ok(value: q) => {
                        if bigint_compare(p, q) != 0 and rsa_should_retry_prime(p, e) and rsa_should_retry_prime(q, e) then {
                            let n = bigint_mul(p, q)
                            if bigint_bit_length(n) == bits then {
                                let p1 = bigint_sub(p, bigint_from_integer(1))
                                let q1 = bigint_sub(q, bigint_from_integer(1))
                                let phi = bigint_mul(p1, q1)
                                let d_result = bigint_mod_inverse(e, phi)
                                when d_result is {
                                    Result.ok(value: d) => {
                                        let public = rsa_public_key(n, e)
                                        result = rsa_private_key(public, d, p, q)
                                        keep_going = false
                                    }
                                    Result.error(problem: err) => { }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.ok(value: result)
}

function rsa_private_key_precompute(mutable private: RsaPrivateKey) {
    let p = private.p
    let q = private.q
    let one = bigint_from_integer(1)
    let p1 = bigint_sub(p, one)
    let q1 = bigint_sub(q, one)
    let dp = bigint_nonnegative_remainder(private.d, p1)
    let dq = bigint_nonnegative_remainder(private.d, q1)
    let qinv_result = bigint_mod_inverse(q, p)
    let mutable qinv = bigint_from_integer(0)
    when qinv_result is {
        Result.ok(value: v) => { qinv = v }
        Result.error(problem: e) => { }
    }
    let mutable crt: [CRTValue] = []
    private.precomputed = PrecomputedValues(dp: dp, dq: dq, qinv: qinv, crt_values: crt)
}

function rsa_precomputed_values(private: RsaPrivateKey) -> PrecomputedValues {
    let p = private.p
    let q = private.q
    let one = bigint_from_integer(1)
    let dp = bigint_nonnegative_remainder(private.d, bigint_sub(p, one))
    let dq = bigint_nonnegative_remainder(private.d, bigint_sub(q, one))
    let qinv_result = bigint_mod_inverse(q, p)
    let mutable qinv = bigint_from_integer(0)
    when qinv_result is {
        Result.ok(value: v) => { qinv = v }
        Result.error(problem: e) => { }
    }
    let mutable crt: [CRTValue] = []
    return PrecomputedValues(dp: dp, dq: dq, qinv: qinv, crt_values: crt)
}

function rsa_private_key_validate(private: RsaPrivateKey) -> Result<unit, Error> {
    let one = bigint_from_integer(1)
    let primes = private.primes
    if primes.length() < 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid prime value"))
    }
    if bigint_compare(private.p, primes[0]) != 0 or bigint_compare(private.q, primes[1]) != 0 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid prime value"))
    }
    let mutable n = bigint_from_integer(1)
    let mutable phi = bigint_from_integer(1)
    let mutable i = 0
    while i < primes.length() {
        let prime = primes[i]
        if bigint_compare(prime, one) <= 0 then {
            return Result.error(problem: rsa_input_error("crypto/rsa: invalid prime value"))
        }
        if not crand.is_probable_prime(prime, 20) then {
            return Result.error(problem: rsa_input_error("crypto/rsa: invalid prime value"))
        }
        n = bigint_mul(n, prime)
        phi = bigint_mul(phi, bigint_sub(prime, one))
        let mutable j = 0
        while j < i {
            if bigint_compare(prime, primes[j]) == 0 then {
                return Result.error(problem: rsa_input_error("crypto/rsa: invalid prime value"))
            }
            j += 1
        }
        i += 1
    }
    if bigint_compare(n, private.public_key.n) != 0 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid modulus"))
    }
    if bigint_compare(private.public_key.e, one) <= 0 or bigint_is_even(private.public_key.e) then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid public exponent"))
    }
    if bigint_compare(private.d, one) <= 0 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid private exponent"))
    }
    let product = bigint_mod(bigint_mul(private.public_key.e, private.d), phi)
    if bigint_compare(product, one) != 0 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: invalid private exponent"))
    }
    return Result.ok(value: ())
}

function rsa_generate_multi_prime_key(nprimes: integer, bits: integer) -> Result<RsaPrivateKey, Error> {
    if nprimes == 2 then {
        return rsa_generate_key(bits)
    }
    if nprimes < 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: GenerateMultiPrimeKey: nprimes must be >= 2"))
    }
    if bits < 64 and bits / nprimes < 2 then {
        return Result.error(problem: rsa_input_error("crypto/rsa: too few primes of given length to generate an RSA key"))
    }
    let e = bigint_from_integer(65537)
    let one = bigint_from_integer(1)
    let zero = bigint_from_integer(0)
    let mutable keep_going = true
    let mutable result = rsa_private_key(RsaPublicKey(n: one, e: e), zero, zero, zero)
    while keep_going {
        let mutable todo = bits
        if nprimes >= 7 then {
            todo = todo + (nprimes - 2) / 5
        }
        let mutable primes: [BigInt] = []
        let mutable ok = true
        let mutable i = 0
        while i < nprimes and ok {
            let pbits = todo / (nprimes - i)
            if pbits < 2 then {
                ok = false
            } else {
                let prime_result = crand.prime(pbits)
                when prime_result is {
                    Result.error(problem: err) => { return Result.error(problem: err) }
                    Result.ok(value: prime) => {
                        let mutable j = 0
                        while j < primes.length() {
                            if bigint_compare(prime, primes[j]) == 0 then { ok = false }
                            j += 1
                        }
                        if ok then {
                            primes.push(prime)
                            todo = todo - bigint_bit_length(prime)
                        }
                    }
                }
            }
            i += 1
        }
        if ok and primes.length() == nprimes then {
            let mutable n = bigint_from_integer(1)
            let mutable totient = bigint_from_integer(1)
            let mutable k = 0
            while k < primes.length() {
                n = bigint_mul(n, primes[k])
                totient = bigint_mul(totient, bigint_sub(primes[k], one))
                k += 1
            }
            if bigint_bit_length(n) == bits then {
                let d_result = bigint_mod_inverse(e, totient)
                when d_result is {
                    Result.ok(value: d) => {
                        result = RsaPrivateKey(
                            public_key: rsa_public_key(n, e),
                            d: d,
                            p: primes[0],
                            q: primes[1],
                            primes: primes,
                            precomputed: PrecomputedValues(dp: zero, dq: zero, qinv: zero, crt_values: []))
                        keep_going = false
                    }
                    Result.error(problem: err) => { }
                }
            }
        }
    }
    return Result.ok(value: result)
}

function rsa_pss_options_hash_func(options: PSSOptions) -> string {
    return options.hash_kind
}
