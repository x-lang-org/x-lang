// X standard library: HPKE (RFC 9180) base mode, module hpke
//
// Implements Go crypto/hpke for DHKEM over X25519, P-256, P-384 and P-521
// with HKDF-SHA256/384/512 and SHAKE128/256 KDFs, and AES-128-GCM,
// AES-256-GCM, ChaCha20-Poly1305 and export-only AEADs.  Key schedule,
// labeled KDF, DHKEM encap/decap and nonce derivation follow RFC 9180 and
// Go's implementation.  Also implements the draft-ietf-hpke-pq KEMs
// ML-KEM-768, ML-KEM-1024, MLKEM768-X25519 (X-Wing), MLKEM768-P256 and
// MLKEM1024-P384 on top of the mlkem module.

module hpke

import aes
import bytes
import chacha
import crypto
import ecdh
import errors
import mlkem
import sha3

record HpkeKEM {
    id: integer,
    curve: EcdhCurve,
    hash_kind: integer,
    kdf_id: integer,
    nsecret: integer,
    nsk: integer,
    nenc: integer,
}

record HpkeKDF {
    id: integer,
}

record HpkeAEAD {
    id: integer,
}

record HpkePublicKey {
    kem: HpkeKEM,
    raw: Bytes,
}

record HpkePrivateKey {
    kem: HpkeKEM,
    raw: Bytes,
    public: HpkePublicKey,
    pq_seed: Bytes,
    curve_raw: Bytes,
}

record HpkeContext {
    suite_id: Bytes,
    kem_id: integer,
    kdf_id: integer,
    aead_id: integer,
    key: Bytes,
    base_nonce: Bytes,
    exporter_secret: Bytes,
}

record HpkeSender {
    ctx: HpkeContext,
    seq: integer,
}

record HpkeRecipient {
    ctx: HpkeContext,
    seq: integer,
}

function hpke_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function hpke_zeros(count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function hpke_be16(value: integer) -> Bytes {
    let out = bytes.new()
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, value & 255)
    return out
}

function hpke_concat(parts: [Bytes]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < parts.length() {
        bytes.append_bytes(out, parts[i])
        i += 1
    }
    return out
}

function hpke_cat4(a: Bytes, b: Bytes, c: Bytes, d: Bytes) -> Bytes {
    let mutable parts: [Bytes] = []
    parts.push(a)
    parts.push(b)
    parts.push(c)
    parts.push(d)
    return hpke_concat(parts)
}

function hpke_cat5(a: Bytes, b: Bytes, c: Bytes, d: Bytes, e: Bytes) -> Bytes {
    let mutable parts: [Bytes] = []
    parts.push(a)
    parts.push(b)
    parts.push(c)
    parts.push(d)
    parts.push(e)
    return hpke_concat(parts)
}

// ------------------------------------------------------------- hash / HMAC

function hpke_sha256_fn(data: Bytes) -> Bytes { return crypto.sha256(data) }
function hpke_sha384_fn(data: Bytes) -> Bytes { return crypto.sha384(data) }
function hpke_sha512_fn(data: Bytes) -> Bytes { return crypto.sha512(data) }

function hpke_hash_size(kind: integer) -> integer {
    if kind == 1 then { return 32 }
    if kind == 2 then { return 48 }
    if kind == 3 then { return 64 }
    if kind == 16 then { return 32 }
    if kind == 17 then { return 64 }
    return 0
}

function hpke_hash_bytes(kind: integer, data: Bytes) -> Result<Bytes, Error> {
    if kind == 1 then { return Result.ok(value: crypto.sha256(data)) }
    if kind == 2 then { return Result.ok(value: crypto.sha384(data)) }
    if kind == 3 then { return Result.ok(value: crypto.sha512(data)) }
    if kind == 16 then { return sha3.shake128(data, 32) }
    if kind == 17 then { return sha3.shake256(data, 64) }
    return Result.error(problem: hpke_error("hpke: unsupported hash"))
}

function hpke_hmac(kind: integer, key: Bytes, message: Bytes) -> Result<Bytes, Error> {
    if kind == 1 then { return Result.ok(value: crypto.hmac_with(key, message, 64, hpke_sha256_fn)) }
    if kind == 2 then { return Result.ok(value: crypto.hmac_with(key, message, 128, hpke_sha384_fn)) }
    if kind == 3 then { return Result.ok(value: crypto.hmac_with(key, message, 128, hpke_sha512_fn)) }
    return Result.error(problem: hpke_error("hpke: unsupported HMAC hash"))
}

function hpke_hkdf_extract(kind: integer, salt: Bytes, ikm: Bytes) -> Result<Bytes, Error> {
    let mutable actual_salt = salt
    if bytes.length(actual_salt) == 0 then {
        actual_salt = hpke_zeros(hpke_hash_size(kind))
    }
    return hpke_hmac(kind, actual_salt, ikm)
}

function hpke_hkdf_expand(kind: integer, prk: Bytes, info: Bytes, length: integer) -> Result<Bytes, Error> {
    let hash_length = hpke_hash_size(kind)
    if length < 0 or length > 255 * hash_length then {
        return Result.error(problem: hpke_error("hpke: expand length out of range"))
    }
    let out = bytes.new()
    let mutable t = bytes.new()
    let mutable counter = 1
    while bytes.length(out) < length {
        let counter_bytes = bytes.new()
        bytes.append(counter_bytes, counter & 255)
        let mutable parts: [Bytes] = []
        parts.push(t)
        parts.push(info)
        parts.push(counter_bytes)
        let block_input = hpke_concat(parts)
        let mac_result = hpke_hmac(kind, prk, block_input)
        when mac_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: mac) => {
                t = mac
                bytes.append_bytes(out, mac)
            }
        }
        counter += 1
    }
    return Result.ok(value: bytes.slice(out, 0, length))
}

function hpke_kdf_size(kdf_id: integer) -> integer {
    if kdf_id == 0x0001 then { return 32 }
    if kdf_id == 0x0002 then { return 48 }
    if kdf_id == 0x0003 then { return 64 }
    if kdf_id == 0x0010 then { return 32 }
    if kdf_id == 0x0011 then { return 64 }
    return 0
}

function hpke_kdf_hash_kind(kdf_id: integer) -> integer {
    if kdf_id == 0x0001 then { return 1 }
    if kdf_id == 0x0002 then { return 2 }
    if kdf_id == 0x0003 then { return 3 }
    if kdf_id == 0x0010 then { return 16 }
    if kdf_id == 0x0011 then { return 17 }
    return 0
}

function hpke_kdf_one_stage(kdf_id: integer) -> boolean {
    return kdf_id == 0x0010 or kdf_id == 0x0011
}

function hpke_kdf_id(kdf: HpkeKDF) -> integer {
    return kdf.id
}

function hpke_hkdfsha256() -> HpkeKDF { return HpkeKDF(id: 0x0001) }
function hpke_hkdfsha384() -> HpkeKDF { return HpkeKDF(id: 0x0002) }
function hpke_hkdfsha512() -> HpkeKDF { return HpkeKDF(id: 0x0003) }
function hpke_shake128() -> HpkeKDF { return HpkeKDF(id: 0x0010) }
function hpke_shake256() -> HpkeKDF { return HpkeKDF(id: 0x0011) }

function hpke_new_kdf(id: integer) -> Result<HpkeKDF, Error> {
    if id == 0x0001 or id == 0x0002 or id == 0x0003 or id == 0x0010 or id == 0x0011 then {
        return Result.ok(value: HpkeKDF(id: id))
    }
    return Result.error(problem: hpke_error("hpke: unsupported KDF"))
}

// --------------------------------------------------------------- labeled KDF

function hpke_labeled_extract(kdf_id: integer, suite_id: Bytes, salt: Bytes, label: string, ikm: Bytes) -> Result<Bytes, Error> {
    if hpke_kdf_one_stage(kdf_id) then {
        return Result.error(problem: hpke_error("hpke: internal error: labeledExtract called on one-stage KDF"))
    }
    let kind = hpke_kdf_hash_kind(kdf_id)
    let labeled_ikm = hpke_cat4(bytes.from_string("HPKE-v1"), suite_id, bytes.from_string(label), ikm)
    return hpke_hkdf_extract(kind, salt, labeled_ikm)
}

function hpke_labeled_expand(kdf_id: integer, suite_id: Bytes, prk: Bytes, label: string, info: Bytes, length: integer) -> Result<Bytes, Error> {
    if hpke_kdf_one_stage(kdf_id) then {
        return Result.error(problem: hpke_error("hpke: internal error: labeledExpand called on one-stage KDF"))
    }
    let kind = hpke_kdf_hash_kind(kdf_id)
    let labeled_info = hpke_cat5(hpke_be16(length), bytes.from_string("HPKE-v1"), suite_id, bytes.from_string(label), info)
    return hpke_hkdf_expand(kind, prk, labeled_info, length)
}

function hpke_labeled_derive(kdf_id: integer, suite_id: Bytes, input_key: Bytes, label: string, context: Bytes, length: integer) -> Result<Bytes, Error> {
    if not hpke_kdf_one_stage(kdf_id) then {
        return Result.error(problem: hpke_error("hpke: internal error: labeledDerive called on two-stage KDF"))
    }
    let label_bytes = bytes.from_string(label)
    let label_length = hpke_be16(bytes.length(label_bytes))
    let data = hpke_cat5(input_key, bytes.from_string("HPKE-v1"), suite_id, hpke_concat([label_length, label_bytes]), hpke_concat([hpke_be16(length), context]))
    if kdf_id == 0x0010 then { return sha3.shake128(data, length) }
    return sha3.shake256(data, length)
}

// --------------------------------------------------------------------- AEAD

function hpke_aead_id(aead: HpkeAEAD) -> integer {
    return aead.id
}

function hpke_aead_key_size(id: integer) -> integer {
    if id == 0x0001 then { return 16 }
    if id == 0x0002 then { return 32 }
    if id == 0x0003 then { return 32 }
    return 0
}

function hpke_aead_nonce_size(id: integer) -> integer {
    if id == 0x0001 or id == 0x0002 or id == 0x0003 then { return 12 }
    return 0
}

function hpke_aes128gcm() -> HpkeAEAD { return HpkeAEAD(id: 0x0001) }
function hpke_aes256gcm() -> HpkeAEAD { return HpkeAEAD(id: 0x0002) }
function hpke_chacha20poly1305() -> HpkeAEAD { return HpkeAEAD(id: 0x0003) }
function hpke_export_only() -> HpkeAEAD { return HpkeAEAD(id: 0xFFFF) }

function hpke_new_aead(id: integer) -> Result<HpkeAEAD, Error> {
    if id == 0x0001 or id == 0x0002 or id == 0x0003 or id == 0xFFFF then {
        return Result.ok(value: HpkeAEAD(id: id))
    }
    return Result.error(problem: hpke_error("hpke: unsupported AEAD"))
}

function hpke_aead_seal(aead_id: integer, key: Bytes, nonce: Bytes, aad: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    if aead_id == 0xFFFF then {
        return Result.error(problem: hpke_error("export-only instantiation"))
    }
    if aead_id == 0x0001 or aead_id == 0x0002 then {
        let cipher_result = aes.new_cipher(key)
        when cipher_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: cipher) => {
                let gcm = aes.new_gcm(cipher, 12, 16)
                return aes.aead_seal(gcm, nonce, plaintext, aad)
            }
        }
    }
    if aead_id == 0x0003 then {
        return chacha.aead_seal(key, nonce, plaintext, aad)
    }
    return Result.error(problem: hpke_error("hpke: unsupported AEAD"))
}

function hpke_aead_open(aead_id: integer, key: Bytes, nonce: Bytes, aad: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    if aead_id == 0xFFFF then {
        return Result.error(problem: hpke_error("export-only instantiation"))
    }
    if aead_id == 0x0001 or aead_id == 0x0002 then {
        let cipher_result = aes.new_cipher(key)
        when cipher_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: cipher) => {
                let gcm = aes.new_gcm(cipher, 12, 16)
                return aes.aead_open(gcm, nonce, ciphertext, aad)
            }
        }
    }
    if aead_id == 0x0003 then {
        return chacha.aead_open(key, nonce, ciphertext, aad)
    }
    return Result.error(problem: hpke_error("hpke: unsupported AEAD"))
}

// ---------------------------------------------------------------------- KEM

function hpke_dhkem(curve: EcdhCurve) -> Result<HpkeKEM, Error> {
    if curve.id == 0 then {
        return Result.ok(value: HpkeKEM(id: 0x0020, curve: ecdh.x25519(), hash_kind: 1, kdf_id: 0x0001, nsecret: 32, nsk: 32, nenc: 32))
    }
    if curve.id == 1 then {
        return Result.ok(value: HpkeKEM(id: 0x0010, curve: ecdh.p256(), hash_kind: 1, kdf_id: 0x0001, nsecret: 32, nsk: 32, nenc: 65))
    }
    if curve.id == 2 then {
        return Result.ok(value: HpkeKEM(id: 0x0011, curve: ecdh.p384(), hash_kind: 2, kdf_id: 0x0002, nsecret: 48, nsk: 48, nenc: 97))
    }
    if curve.id == 3 then {
        return Result.ok(value: HpkeKEM(id: 0x0012, curve: ecdh.p521(), hash_kind: 3, kdf_id: 0x0003, nsecret: 64, nsk: 66, nenc: 133))
    }
    return Result.error(problem: hpke_error("hpke: unsupported curve"))
}

// ------------------------------------------------------- post-quantum KEMs

function hpke_kem_kind(kem: HpkeKEM) -> integer {
    if kem.id == 0x0041 then { return 1 }
    if kem.id == 0x0042 then { return 2 }
    if kem.id == 0x647a then { return 3 }
    if kem.id == 0x0050 then { return 4 }
    if kem.id == 0x0051 then { return 5 }
    return 0
}

function hpke_mlkem768() -> HpkeKEM {
    return HpkeKEM(id: 0x0041, curve: ecdh.x25519(), hash_kind: 0, kdf_id: 0x0011, nsecret: 32, nsk: 64, nenc: 1088)
}

function hpke_mlkem1024() -> HpkeKEM {
    return HpkeKEM(id: 0x0042, curve: ecdh.x25519(), hash_kind: 0, kdf_id: 0x0011, nsecret: 32, nsk: 64, nenc: 1568)
}

function hpke_mlkem768x25519() -> HpkeKEM {
    return HpkeKEM(id: 0x647a, curve: ecdh.x25519(), hash_kind: 0, kdf_id: 0x0011, nsecret: 32, nsk: 32, nenc: 1120)
}

function hpke_mlkem768p256() -> HpkeKEM {
    return HpkeKEM(id: 0x0050, curve: ecdh.p256(), hash_kind: 0, kdf_id: 0x0011, nsecret: 32, nsk: 32, nenc: 1153)
}

function hpke_mlkem1024p384() -> HpkeKEM {
    return HpkeKEM(id: 0x0051, curve: ecdh.p384(), hash_kind: 0, kdf_id: 0x0011, nsecret: 32, nsk: 32, nenc: 1665)
}

function hpke_pq_is_1024(kem: HpkeKEM) -> boolean {
    return kem.id == 0x0042 or kem.id == 0x0051
}

function hpke_kem_pq_public_size(kem: HpkeKEM) -> integer {
    if hpke_pq_is_1024(kem) then { return 1568 }
    return 1184
}

function hpke_kem_pq_ciphertext_size(kem: HpkeKEM) -> integer {
    if hpke_pq_is_1024(kem) then { return 1568 }
    return 1088
}

function hpke_kem_curve_point_size(kem: HpkeKEM) -> integer {
    if kem.id == 0x647a then { return 32 }
    if kem.id == 0x0050 then { return 65 }
    if kem.id == 0x0051 then { return 97 }
    return 0
}

function hpke_kem_curve_seed_size(kem: HpkeKEM) -> integer {
    if kem.id == 0x0051 then { return 48 }
    return 32
}

function hpke_kem_hybrid_label(kem: HpkeKEM) -> string {
    if kem.id == 0x647a then { return "\\.//^\\" }
    if kem.id == 0x0050 then { return "MLKEM768-P256" }
    if kem.id == 0x0051 then { return "MLKEM1024-P384" }
    return ""
}

function hpke_pq_parse_public(kem: HpkeKEM, raw: Bytes) -> Result<unit, Error> {
    if hpke_pq_is_1024(kem) then {
        let parsed = mlkem.new_encapsulation_key1024(raw)
        when parsed is {
            Result.ok(value: key) => { return Result.ok(value: ()) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let parsed = mlkem.new_encapsulation_key768(raw)
        when parsed is {
            Result.ok(value: key) => { return Result.ok(value: ()) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: hpke_error("hpke: invalid public key"))
}

function hpke_pq_public_from_seed(kem: HpkeKEM, seed: Bytes) -> Result<Bytes, Error> {
    if hpke_pq_is_1024(kem) then {
        let dk_result = mlkem.new_decapsulation_key1024(seed)
        when dk_result is {
            Result.ok(value: dk) => {
                let ek = mlkem.decapsulation_key1024_encapsulation_key(dk)
                return Result.ok(value: mlkem.encapsulation_key1024_bytes(ek))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let dk_result = mlkem.new_decapsulation_key768(seed)
        when dk_result is {
            Result.ok(value: dk) => {
                let ek = mlkem.decapsulation_key768_encapsulation_key(dk)
                return Result.ok(value: mlkem.encapsulation_key768_bytes(ek))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: hpke_error("hpke: invalid private key"))
}

function hpke_pq_encap(kem: HpkeKEM, public_raw: Bytes) -> Result<(Bytes, Bytes), Error> {
    if hpke_pq_is_1024(kem) then {
        let pk_result = mlkem.new_encapsulation_key1024(public_raw)
        when pk_result is {
            Result.ok(value: pk) => { return mlkem.encapsulation_key1024_encapsulate(pk) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let pk_result = mlkem.new_encapsulation_key768(public_raw)
        when pk_result is {
            Result.ok(value: pk) => { return mlkem.encapsulation_key768_encapsulate(pk) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: hpke_error("hpke: encap failed"))
}

function hpke_pq_decap(kem: HpkeKEM, seed: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    if hpke_pq_is_1024(kem) then {
        let dk_result = mlkem.new_decapsulation_key1024(seed)
        when dk_result is {
            Result.ok(value: dk) => { return mlkem.decapsulation_key1024_decapsulate(dk, ciphertext) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        let dk_result = mlkem.new_decapsulation_key768(seed)
        when dk_result is {
            Result.ok(value: dk) => { return mlkem.decapsulation_key768_decapsulate(dk, ciphertext) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: hpke_error("hpke: decap failed"))
}

function hpke_hybrid_derive(kem: HpkeKEM, seed: Bytes) -> Result<(Bytes, Bytes, Bytes), Error> {
    if bytes.length(seed) != 32 then {
        return Result.error(problem: hpke_error("hpke: invalid hybrid KEM secret length"))
    }
    let curve_seed_size = hpke_kem_curve_seed_size(kem)
    let mutable pq_seed = bytes.new()
    let mutable curve_priv_raw = bytes.new()
    let mutable curve_pub_raw = bytes.new()
    let mutable found = false
    let mutable attempt = 0
    while attempt < 256 and not found {
        let needed = 64 + curve_seed_size * (attempt + 1)
        let stream_result = sha3.shake256(seed, needed)
        when stream_result is {
            Result.ok(value: stream) => {
                if attempt == 0 then { pq_seed = bytes.slice(stream, 0, 64) }
                let start = 64 + curve_seed_size * attempt
                let candidate = bytes.slice(stream, start, needed)
                let parsed = ecdh.new_private_key(kem.curve, candidate)
                when parsed is {
                    Result.ok(value: curve_priv) => {
                        curve_priv_raw = ecdh.private_key_bytes(curve_priv)
                        curve_pub_raw = ecdh.public_key_bytes(ecdh.private_key_public(curve_priv))
                        found = true
                    }
                    Result.error(problem: _) => { }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        attempt += 1
    }
    if not found then {
        return Result.error(problem: hpke_error("hpke: DeriveKeyPair failed"))
    }
    let pq_pub_result = hpke_pq_public_from_seed(kem, pq_seed)
    let mutable pq_pub = bytes.new()
    when pq_pub_result is {
        Result.ok(value: value) => { pq_pub = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let public_raw = hpke_concat([pq_pub, curve_pub_raw])
    return Result.ok(value: (pq_seed, curve_priv_raw, public_raw))
}

function hpke_new_kem(id: integer) -> Result<HpkeKEM, Error> {
    if id == 0x0020 then { return hpke_dhkem(ecdh.x25519()) }
    if id == 0x0010 then { return hpke_dhkem(ecdh.p256()) }
    if id == 0x0011 then { return hpke_dhkem(ecdh.p384()) }
    if id == 0x0012 then { return hpke_dhkem(ecdh.p521()) }
    if id == 0x0041 then { return Result.ok(value: hpke_mlkem768()) }
    if id == 0x0042 then { return Result.ok(value: hpke_mlkem1024()) }
    if id == 0x647a then { return Result.ok(value: hpke_mlkem768x25519()) }
    if id == 0x0050 then { return Result.ok(value: hpke_mlkem768p256()) }
    if id == 0x0051 then { return Result.ok(value: hpke_mlkem1024p384()) }
    return Result.error(problem: hpke_error("hpke: unsupported KEM"))
}

function hpke_kem_id(kem: HpkeKEM) -> integer {
    return kem.id
}

function hpke_kem_new_public_key(kem: HpkeKEM, raw: Bytes) -> Result<HpkePublicKey, Error> {
    let kind = hpke_kem_kind(kem)
    if kind != 0 then {
        if kind <= 2 then {
            let parsed_pq = hpke_pq_parse_public(kem, raw)
            when parsed_pq is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        } else {
            let pq_size = hpke_kem_pq_public_size(kem)
            let point_size = hpke_kem_curve_point_size(kem)
            if bytes.length(raw) != pq_size + point_size then {
                return Result.error(problem: hpke_error("hpke: invalid public key size"))
            }
            let pq_part = bytes.slice(raw, 0, pq_size)
            let point_part = bytes.slice(raw, pq_size, pq_size + point_size)
            let parsed_pq = hpke_pq_parse_public(kem, pq_part)
            when parsed_pq is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
            let parsed_curve = ecdh.new_public_key(kem.curve, point_part)
            when parsed_curve is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: _) => { }
            }
        }
        return Result.ok(value: HpkePublicKey(kem: kem, raw: bytes.copy(raw)))
    }
    let parsed = ecdh.new_public_key(kem.curve, raw)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: key_value) => {
            return Result.ok(value: HpkePublicKey(kem: kem, raw: bytes.copy(raw)))
        }
    }
    return Result.error(problem: hpke_error("hpke: invalid public key"))
}

function hpke_kem_new_private_key(kem: HpkeKEM, raw: Bytes) -> Result<HpkePrivateKey, Error> {
    let kind = hpke_kem_kind(kem)
    if kind == 1 or kind == 2 then {
        let pub_result = hpke_pq_public_from_seed(kem, raw)
        let mutable public_raw = bytes.new()
        when pub_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { public_raw = value }
        }
        let public_key = HpkePublicKey(kem: kem, raw: public_raw)
        return Result.ok(value: HpkePrivateKey(kem: kem, raw: bytes.copy(raw), public: public_key, pq_seed: bytes.copy(raw), curve_raw: bytes.new()))
    }
    if kind >= 3 then {
        let derived = hpke_hybrid_derive(kem, raw)
        let mutable pq_seed = bytes.new()
        let mutable curve_raw = bytes.new()
        let mutable public_raw = bytes.new()
        when derived is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: triple) => {
                let (pq_part, curve_part, public_part) = triple
                pq_seed = pq_part
                curve_raw = curve_part
                public_raw = public_part
            }
        }
        let public_key = HpkePublicKey(kem: kem, raw: public_raw)
        return Result.ok(value: HpkePrivateKey(kem: kem, raw: bytes.copy(raw), public: public_key, pq_seed: pq_seed, curve_raw: curve_raw))
    }
    let parsed = ecdh.new_private_key(kem.curve, raw)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ecdh_private) => {
            let public_raw = ecdh.public_key_bytes(ecdh.private_key_public(ecdh_private))
            let public_key = HpkePublicKey(kem: kem, raw: public_raw)
            return Result.ok(value: HpkePrivateKey(kem: kem, raw: bytes.copy(raw), public: public_key, pq_seed: bytes.new(), curve_raw: bytes.new()))
        }
    }
    return Result.error(problem: hpke_error("hpke: invalid private key"))
}

function hpke_kem_generate_key(kem: HpkeKEM) -> Result<HpkePrivateKey, Error> {
    let kind = hpke_kem_kind(kem)
    if kind != 0 then {
        let mutable seed_size = 64
        if kind >= 3 then { seed_size = 32 }
        let random = crypto.random_bytes(seed_size)
        when random is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: seed) => { return hpke_kem_new_private_key(kem, seed) }
        }
    }
    let generated = ecdh.generate_key(kem.curve)
    when generated is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ecdh_private) => {
            let raw = ecdh.private_key_bytes(ecdh_private)
            let public_raw = ecdh.public_key_bytes(ecdh.private_key_public(ecdh_private))
            let public_key = HpkePublicKey(kem: kem, raw: public_raw)
            return Result.ok(value: HpkePrivateKey(kem: kem, raw: raw, public: public_key, pq_seed: bytes.new(), curve_raw: bytes.new()))
        }
    }
    return Result.error(problem: hpke_error("hpke: key generation failed"))
}

function hpke_kem_derive_key_pair(kem: HpkeKEM, ikm: Bytes) -> Result<HpkePrivateKey, Error> {
    let kind = hpke_kem_kind(kem)
    if kind != 0 then {
        let suite_id = hpke_concat([bytes.from_string("KEM"), hpke_be16(kem.id)])
        let mutable output_size = 64
        if kind >= 3 then { output_size = 32 }
        let dk_result = hpke_labeled_derive(0x0011, suite_id, ikm, "DeriveKeyPair", bytes.new(), output_size)
        when dk_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: derived) => { return hpke_kem_new_private_key(kem, derived) }
        }
    }
    let suite_id = hpke_concat([bytes.from_string("KEM"), hpke_be16(kem.id)])
    let prk_result = hpke_labeled_extract(kem.kdf_id, suite_id, bytes.new(), "dkp_prk", ikm)
    let mutable prk = bytes.new()
    when prk_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { prk = value }
    }
    if kem.id == 0x0020 then {
        let sk_result = hpke_labeled_expand(kem.kdf_id, suite_id, prk, "sk", bytes.new(), kem.nsk)
        when sk_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: sk) => { return hpke_kem_new_private_key(kem, sk) }
        }
    }
    let mutable counter = 0
    while counter < 4 {
        let counter_bytes = bytes.new()
        bytes.append(counter_bytes, counter)
        let cand_result = hpke_labeled_expand(kem.kdf_id, suite_id, prk, "candidate", counter_bytes, kem.nsk)
        when cand_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: candidate) => {
                let mutable sk = bytes.copy(candidate)
                if kem.id == 0x0012 then {
                    let first = (_runtime_bytes_get(sk, 0) & 255) & 1
                    _runtime_bytes_set(sk, 0, first)
                }
                let parsed = hpke_kem_new_private_key(kem, sk)
                when parsed is {
                    Result.ok(value: key_value) => { return Result.ok(value: key_value) }
                    Result.error(problem: _) => { }
                }
            }
        }
        counter += 1
    }
    return Result.error(problem: hpke_error("hpke: DeriveKeyPair failed"))
}

function hpke_public_key_bytes(key: HpkePublicKey) -> Bytes {
    return bytes.copy(key.raw)
}

function hpke_public_key_kem(key: HpkePublicKey) -> HpkeKEM {
    return key.kem
}

function hpke_private_key_kem(key: HpkePrivateKey) -> HpkeKEM {
    return key.kem
}

function hpke_private_key_public_key(key: HpkePrivateKey) -> HpkePublicKey {
    return key.public
}

function hpke_private_key_bytes(key: HpkePrivateKey) -> Bytes {
    let out = bytes.copy(key.raw)
    if key.kem.id == 0x0020 then {
        _runtime_bytes_set(out, 0, (_runtime_bytes_get(out, 0) & 255) & 248)
        _runtime_bytes_set(out, 31, ((_runtime_bytes_get(out, 31) & 255) & 127) | 64)
    }
    return out
}

function hpke_new_dhkem_public_key(pub: EcdhPublicKey) -> Result<HpkePublicKey, Error> {
    let kem_result = hpke_dhkem(pub.curve)
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: kem) => {
            let raw = ecdh.public_key_bytes(pub)
            return hpke_kem_new_public_key(kem, raw)
        }
    }
    return Result.error(problem: hpke_error("hpke: unsupported curve"))
}

function hpke_new_dhkem_private_key(priv: EcdhPrivateKey) -> Result<HpkePrivateKey, Error> {
    let kem_result = hpke_dhkem(ecdh.private_key_curve(priv))
    when kem_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: kem) => {
            let raw = ecdh.private_key_bytes(priv)
            return hpke_kem_new_private_key(kem, raw)
        }
    }
    return Result.error(problem: hpke_error("hpke: unsupported curve"))
}

function hpke_extract_and_expand(kem: HpkeKEM, dh: Bytes, kem_context: Bytes) -> Result<Bytes, Error> {
    let suite_id = hpke_concat([bytes.from_string("KEM"), hpke_be16(kem.id)])
    let prk_result = hpke_labeled_extract(kem.kdf_id, suite_id, bytes.new(), "eae_prk", dh)
    let mutable prk = bytes.new()
    when prk_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { prk = value }
    }
    return hpke_labeled_expand(kem.kdf_id, suite_id, prk, "shared_secret", kem_context, kem.nsecret)
}

function hpke_new_mlkem_public_key(key: Bytes) -> Result<HpkePublicKey, Error> {
    let mutable kem = hpke_mlkem768()
    if bytes.length(key) == 1568 then {
        kem = hpke_mlkem1024()
    } else if bytes.length(key) != 1184 then {
        return Result.error(problem: hpke_error("hpke: unsupported public key type"))
    }
    let parsed = hpke_pq_parse_public(kem, key)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: HpkePublicKey(kem: kem, raw: bytes.copy(key)))
}

function hpke_new_mlkem_private_key(kind: integer, seed: Bytes) -> Result<HpkePrivateKey, Error> {
    if kind == 768 then { return hpke_kem_new_private_key(hpke_mlkem768(), seed) }
    if kind == 1024 then { return hpke_kem_new_private_key(hpke_mlkem1024(), seed) }
    return Result.error(problem: hpke_error("hpke: unsupported public key type"))
}

function hpke_new_hybrid_public_key(pq_raw: Bytes, t: EcdhPublicKey) -> Result<HpkePublicKey, Error> {
    let curve = ecdh.public_key_curve(t)
    let mutable kem = hpke_mlkem768x25519()
    if curve.id == 1 then {
        kem = hpke_mlkem768p256()
    } else if curve.id == 2 then {
        kem = hpke_mlkem1024p384()
    } else if curve.id != 0 then {
        return Result.error(problem: hpke_error("hpke: unsupported curve"))
    }
    let parsed = hpke_pq_parse_public(kem, pq_raw)
    when parsed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let public_raw = hpke_concat([bytes.copy(pq_raw), ecdh.public_key_bytes(t)])
    return Result.ok(value: HpkePublicKey(kem: kem, raw: public_raw))
}

function hpke_new_hybrid_private_key(pq_seed: Bytes, t: EcdhPrivateKey) -> Result<HpkePrivateKey, Error> {
    let curve = ecdh.private_key_curve(t)
    let mutable kem = hpke_mlkem768x25519()
    if curve.id == 1 then {
        kem = hpke_mlkem768p256()
    } else if curve.id == 2 then {
        kem = hpke_mlkem1024p384()
    } else if curve.id != 0 then {
        return Result.error(problem: hpke_error("hpke: unsupported curve"))
    }
    let pq_pub_result = hpke_pq_public_from_seed(kem, pq_seed)
    let mutable pq_pub = bytes.new()
    when pq_pub_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { pq_pub = value }
    }
    let curve_pub = ecdh.public_key_bytes(ecdh.private_key_public(t))
    let public_key = HpkePublicKey(kem: kem, raw: hpke_concat([pq_pub, curve_pub]))
    return Result.ok(value: HpkePrivateKey(kem: kem, raw: bytes.new(), public: public_key, pq_seed: bytes.copy(pq_seed), curve_raw: ecdh.private_key_bytes(t)))
}

function hpke_hybrid_encap(kem: HpkeKEM, raw: Bytes) -> Result<(Bytes, Bytes), Error> {
    let pq_size = hpke_kem_pq_public_size(kem)
    let point_size = hpke_kem_curve_point_size(kem)
    if bytes.length(raw) != pq_size + point_size then {
        return Result.error(problem: hpke_error("hpke: invalid public key size"))
    }
    let pq_part = bytes.slice(raw, 0, pq_size)
    let point_part = bytes.slice(raw, pq_size, pq_size + point_size)
    let pk_curve_result = ecdh.new_public_key(kem.curve, point_part)
    let mutable pk_curve = EcdhPublicKey(curve: kem.curve, raw: point_part)
    when pk_curve_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { pk_curve = value }
    }
    let eph_result = ecdh.generate_key(kem.curve)
    let mutable eph = EcdhPrivateKey(curve: kem.curve, scalar: bytes.new(), public_key: EcdhPublicKey(curve: kem.curve, raw: bytes.new()))
    when eph_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { eph = value }
    }
    let dh_result = ecdh.ecdh(eph, pk_curve)
    let mutable dh = bytes.new()
    when dh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { dh = value }
    }
    let pq_result = hpke_pq_encap(kem, pq_part)
    let mutable ss_pq = bytes.new()
    let mutable ct_pq = bytes.new()
    when pq_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (ss_value, ct_value) = pair
            ss_pq = ss_value
            ct_pq = ct_value
        }
    }
    let ct_t = ecdh.public_key_bytes(ecdh.private_key_public(eph))
    let pk_t = ecdh.public_key_bytes(pk_curve)
    let label = bytes.from_string(hpke_kem_hybrid_label(kem))
    let shared = crypto.sha3_256(hpke_concat([ss_pq, dh, ct_t, pk_t, label]))
    let enc = hpke_concat([ct_pq, ct_t])
    return Result.ok(value: (shared, enc))
}

function hpke_hybrid_decap(kem: HpkeKEM, pq_seed: Bytes, curve_raw: Bytes, enc: Bytes) -> Result<Bytes, Error> {
    let pq_ct_size = hpke_kem_pq_ciphertext_size(kem)
    let point_size = hpke_kem_curve_point_size(kem)
    if bytes.length(enc) != pq_ct_size + point_size then {
        return Result.error(problem: hpke_error("hpke: invalid encapsulated key size"))
    }
    let ct_pq = bytes.slice(enc, 0, pq_ct_size)
    let ct_t = bytes.slice(enc, pq_ct_size, pq_ct_size + point_size)
    let ss_pq_result = hpke_pq_decap(kem, pq_seed, ct_pq)
    let mutable ss_pq = bytes.new()
    when ss_pq_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { ss_pq = value }
    }
    let curve_priv_result = ecdh.new_private_key(kem.curve, curve_raw)
    let mutable curve_priv = EcdhPrivateKey(curve: kem.curve, scalar: bytes.new(), public_key: EcdhPublicKey(curve: kem.curve, raw: bytes.new()))
    when curve_priv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { curve_priv = value }
    }
    let ct_pub_result = ecdh.new_public_key(kem.curve, ct_t)
    let mutable ct_pub = EcdhPublicKey(curve: kem.curve, raw: ct_t)
    when ct_pub_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { ct_pub = value }
    }
    let dh_result = ecdh.ecdh(curve_priv, ct_pub)
    let mutable dh = bytes.new()
    when dh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { dh = value }
    }
    let ek_t = ecdh.public_key_bytes(ecdh.private_key_public(curve_priv))
    let label = bytes.from_string(hpke_kem_hybrid_label(kem))
    let shared = crypto.sha3_256(hpke_concat([ss_pq, dh, ct_t, ek_t, label]))
    return Result.ok(value: shared)
}

function hpke_public_key_encap(pk: HpkePublicKey) -> Result<(Bytes, Bytes), Error> {
    let kind = hpke_kem_kind(pk.kem)
    if kind == 1 or kind == 2 then {
        return hpke_pq_encap(pk.kem, pk.raw)
    }
    if kind >= 3 then {
        return hpke_hybrid_encap(pk.kem, pk.raw)
    }
    let eph_result = hpke_kem_generate_key(pk.kem)
    let mutable eph = HpkePrivateKey(kem: pk.kem, raw: bytes.new(), public: pk, pq_seed: bytes.new(), curve_raw: bytes.new())
    when eph_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: key_value) => { eph = key_value }
    }
    let enc = hpke_public_key_bytes(eph.public)
    let priv_ecdh_result = ecdh.new_private_key(pk.kem.curve, eph.raw)
    let mutable priv_ecdh = ecdh.generate_key(pk.kem.curve)
    when priv_ecdh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { priv_ecdh = value }
    }
    let pk_ecdh_result = ecdh.new_public_key(pk.kem.curve, pk.raw)
    let mutable pk_ecdh = ecdh.new_public_key(pk.kem.curve, enc)
    when pk_ecdh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { pk_ecdh = value }
    }
    let dh_result = ecdh.ecdh(priv_ecdh, pk_ecdh)
    let mutable dh = bytes.new()
    when dh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { dh = value }
    }
    let kem_context = hpke_concat([enc, pk.raw])
    let shared_result = hpke_extract_and_expand(pk.kem, dh, kem_context)
    when shared_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: shared) => { return Result.ok(value: (shared, enc)) }
    }
    return Result.error(problem: hpke_error("hpke: encap failed"))
}

function hpke_private_key_decap(priv: HpkePrivateKey, enc: Bytes) -> Result<Bytes, Error> {
    let kind = hpke_kem_kind(priv.kem)
    if kind == 1 or kind == 2 then {
        return hpke_pq_decap(priv.kem, priv.pq_seed, enc)
    }
    if kind >= 3 then {
        return hpke_hybrid_decap(priv.kem, priv.pq_seed, priv.curve_raw, enc)
    }
    let pk_e_result = hpke_kem_new_public_key(priv.kem, enc)
    let mutable pk_e = HpkePublicKey(kem: priv.kem, raw: enc)
    when pk_e_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { pk_e = value }
    }
    let priv_ecdh_result = ecdh.new_private_key(priv.kem.curve, priv.raw)
    let mutable priv_ecdh = ecdh.generate_key(priv.kem.curve)
    when priv_ecdh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { priv_ecdh = value }
    }
    let pk_e_ecdh_result = ecdh.new_public_key(priv.kem.curve, pk_e.raw)
    let mutable pk_e_ecdh = ecdh.new_public_key(priv.kem.curve, enc)
    when pk_e_ecdh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { pk_e_ecdh = value }
    }
    let dh_result = ecdh.ecdh(priv_ecdh, pk_e_ecdh)
    let mutable dh = bytes.new()
    when dh_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { dh = value }
    }
    let pk_r_bytes = hpke_public_key_bytes(priv.public)
    let kem_context = hpke_concat([enc, pk_r_bytes])
    return hpke_extract_and_expand(priv.kem, dh, kem_context)
}

// ------------------------------------------------------------ key schedule

function hpke_suite_id(kem_id: integer, kdf_id: integer, aead_id: integer) -> Bytes {
    return hpke_concat([bytes.from_string("HPKE"), hpke_be16(kem_id), hpke_be16(kdf_id), hpke_be16(aead_id)])
}

function hpke_build_context(shared_secret: Bytes, kem_id: integer, kdf: HpkeKDF, aead: HpkeAEAD, info: Bytes) -> Result<HpkeContext, Error> {
    let suite_id = hpke_suite_id(kem_id, kdf.id, aead.id)
    let key_size = hpke_aead_key_size(aead.id)
    let nonce_size = hpke_aead_nonce_size(aead.id)
    let nh = hpke_kdf_size(kdf.id)
    let mutable key = bytes.new()
    let mutable base_nonce = bytes.new()
    let mutable exporter_secret = bytes.new()
    if hpke_kdf_one_stage(kdf.id) then {
        let secrets = hpke_concat([hpke_be16(0), hpke_be16(bytes.length(shared_secret)), shared_secret])
        let ks_context = hpke_concat([bytes.from_string("\x00"), hpke_be16(0), hpke_be16(bytes.length(info)), info])
        let secret_result = hpke_labeled_derive(kdf.id, suite_id, secrets, "secret", ks_context, key_size + nonce_size + nh)
        when secret_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: secret) => {
                key = bytes.slice(secret, 0, key_size)
                base_nonce = bytes.slice(secret, key_size, key_size + nonce_size)
                exporter_secret = bytes.slice(secret, key_size + nonce_size, bytes.length(secret))
            }
        }
    } else {
        let psk_id_hash_result = hpke_labeled_extract(kdf.id, suite_id, bytes.new(), "psk_id_hash", bytes.new())
        let info_hash_result = hpke_labeled_extract(kdf.id, suite_id, bytes.new(), "info_hash", info)
        let mutable psk_id_hash = bytes.new()
        let mutable info_hash = bytes.new()
        when psk_id_hash_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { psk_id_hash = value }
        }
        when info_hash_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { info_hash = value }
        }
        let ks_context = hpke_concat([bytes.from_string("\x00"), psk_id_hash, info_hash])
        let secret_result = hpke_labeled_extract(kdf.id, suite_id, shared_secret, "secret", bytes.new())
        let mutable secret = bytes.new()
        when secret_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { secret = value }
        }
        let key_result = hpke_labeled_expand(kdf.id, suite_id, secret, "key", ks_context, key_size)
        let nonce_result = hpke_labeled_expand(kdf.id, suite_id, secret, "base_nonce", ks_context, nonce_size)
        let exp_result = hpke_labeled_expand(kdf.id, suite_id, secret, "exp", ks_context, nh)
        when key_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { key = value }
        }
        when nonce_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { base_nonce = value }
        }
        when exp_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: value) => { exporter_secret = value }
        }
    }
    return Result.ok(value: HpkeContext(
        suite_id: suite_id,
        kem_id: kem_id,
        kdf_id: kdf.id,
        aead_id: aead.id,
        key: key,
        base_nonce: base_nonce,
        exporter_secret: exporter_secret))
}

function hpke_new_sender(pk: HpkePublicKey, kdf: HpkeKDF, aead: HpkeAEAD, info: Bytes) -> Result<(Bytes, HpkeSender), Error> {
    let shared_result = hpke_public_key_encap(pk)
    let mutable shared = bytes.new()
    let mutable enc = bytes.new()
    when shared_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (shared_value, enc_value) = pair
            shared = shared_value
            enc = enc_value
        }
    }
    let ctx_result = hpke_build_context(shared, pk.kem.id, kdf, aead, info)
    when ctx_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ctx) => { return Result.ok(value: (enc, HpkeSender(ctx: ctx, seq: 0))) }
    }
    return Result.error(problem: hpke_error("hpke: context creation failed"))
}

function hpke_new_recipient(enc: Bytes, priv: HpkePrivateKey, kdf: HpkeKDF, aead: HpkeAEAD, info: Bytes) -> Result<HpkeRecipient, Error> {
    let shared_result = hpke_private_key_decap(priv, enc)
    let mutable shared = bytes.new()
    when shared_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { shared = value }
    }
    let ctx_result = hpke_build_context(shared, priv.kem.id, kdf, aead, info)
    when ctx_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ctx) => { return Result.ok(value: HpkeRecipient(ctx: ctx, seq: 0)) }
    }
    return Result.error(problem: hpke_error("hpke: context creation failed"))
}

function hpke_next_nonce(base_nonce: Bytes, seq: integer) -> Bytes {
    let out = bytes.copy(base_nonce)
    let n = bytes.length(out)
    let mutable start = 0
    if n >= 8 then {
        start = n - 8
    }
    let mutable i = 0
    while i < 8 and i < n {
        let shift = (7 - i) * 8
        let counter_byte = (seq >> shift) & 255
        let idx = start + i
        let old = _runtime_bytes_get(out, idx) & 255
        _runtime_bytes_set(out, idx, old ^ counter_byte)
        i += 1
    }
    return out
}

function hpke_sender_seal(mutable sender: HpkeSender, aad: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    if sender.ctx.aead_id == 0xFFFF then {
        return Result.error(problem: hpke_error("export-only instantiation"))
    }
    let nonce = hpke_next_nonce(sender.ctx.base_nonce, sender.seq)
    let sealed = hpke_aead_seal(sender.ctx.aead_id, sender.ctx.key, nonce, aad, plaintext)
    when sealed is {
        Result.ok(value: _) => { sender.seq = sender.seq + 1 }
        Result.error(problem: _) => { }
    }
    return sealed
}

function hpke_recipient_open(mutable recipient: HpkeRecipient, aad: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    if recipient.ctx.aead_id == 0xFFFF then {
        return Result.error(problem: hpke_error("export-only instantiation"))
    }
    let nonce = hpke_next_nonce(recipient.ctx.base_nonce, recipient.seq)
    let opened = hpke_aead_open(recipient.ctx.aead_id, recipient.ctx.key, nonce, aad, ciphertext)
    when opened is {
        Result.ok(value: _) => { recipient.seq = recipient.seq + 1 }
        Result.error(problem: _) => { }
    }
    return opened
}

function hpke_context_export(ctx: HpkeContext, exporter_context: string, length: integer) -> Result<Bytes, Error> {
    if length < 0 or length > 65535 then {
        return Result.error(problem: hpke_error("invalid length"))
    }
    let context_bytes = bytes.from_string(exporter_context)
    if hpke_kdf_one_stage(ctx.kdf_id) then {
        return hpke_labeled_derive(ctx.kdf_id, ctx.suite_id, ctx.exporter_secret, "sec", context_bytes, length)
    }
    return hpke_labeled_expand(ctx.kdf_id, ctx.suite_id, ctx.exporter_secret, "sec", context_bytes, length)
}

function hpke_sender_export(sender: HpkeSender, exporter_context: string, length: integer) -> Result<Bytes, Error> {
    return hpke_context_export(sender.ctx, exporter_context, length)
}

function hpke_recipient_export(recipient: HpkeRecipient, exporter_context: string, length: integer) -> Result<Bytes, Error> {
    return hpke_context_export(recipient.ctx, exporter_context, length)
}

function hpke_seal(pk: HpkePublicKey, kdf: HpkeKDF, aead: HpkeAEAD, info: Bytes, plaintext: Bytes) -> Result<Bytes, Error> {
    let sender_result = hpke_new_sender(pk, kdf, aead, info)
    let mutable enc = bytes.new()
    let mutable sender = HpkeSender(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when sender_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (enc_value, sender_value) = pair
            enc = enc_value
            sender = sender_value
        }
    }
    let sealer = hpke_sender_seal(sender, bytes.new(), plaintext)
    when sealer is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ciphertext) => { return Result.ok(value: hpke_concat([enc, ciphertext])) }
    }
    return Result.error(problem: hpke_error("hpke: seal failed"))
}

function hpke_open(priv: HpkePrivateKey, kdf: HpkeKDF, aead: HpkeAEAD, info: Bytes, ciphertext: Bytes) -> Result<Bytes, Error> {
    let enc_size = priv.kem.nenc
    if bytes.length(ciphertext) < enc_size then {
        return Result.error(problem: hpke_error("ciphertext too short"))
    }
    let enc = bytes.slice(ciphertext, 0, enc_size)
    let ct = bytes.slice(ciphertext, enc_size, bytes.length(ciphertext))
    let recipient_result = hpke_new_recipient(enc, priv, kdf, aead, info)
    let mutable recipient = HpkeRecipient(ctx: HpkeContext(suite_id: bytes.new(), kem_id: 0, kdf_id: 0, aead_id: 0, key: bytes.new(), base_nonce: bytes.new(), exporter_secret: bytes.new()), seq: 0)
    when recipient_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { recipient = value }
    }
    return hpke_recipient_open(recipient, bytes.new(), ct)
}
