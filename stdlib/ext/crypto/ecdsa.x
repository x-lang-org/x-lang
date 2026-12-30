// X standard library: ECDSA over NIST curves P-256, P-384 and P-521 (module ecdsa)
//
// Deterministic nonce derivation (hash of private scalar, digest and counter)
// is used for signing; the implementation is intended for interoperability and
// verification, not for side-channel hardened production use.  Signatures are
// ASN.1 DER encoded.  The digest scalar follows FIPS 186-4: the leftmost
// min(N, outlen) bits of the hash are used, so SHA-384/SHA-512 digests are
// truncated to the curve order width for P-256 and P-384, while all 512 bits
// (well, the 521-bit order uses the full 512-bit hash) are used for P-521.

module ecdsa

import bigint
import bytes
import crypto
import ecdh
import elliptic
import errors

constant ECDSA_P256_SIGNATURE_MAX = 72

record EcdsaPublicKey {
    curve: EllipticCurveParams,
    point: EllipticPoint,
}

record EcdsaPrivateKey {
    public_key: EcdsaPublicKey,
    d: BigInt,
}

record EcdsaSignature {
    r: BigInt,
    s: BigInt,
}

function ecdsa_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function ecdsa_hash_digest(message: Bytes, hash_kind: string = "SHA-256") -> Bytes {
    if hash_kind == "SHA-256" or hash_kind == "SHA256" then {
        return crypto.sha256(message)
    }
    if hash_kind == "SHA-384" or hash_kind == "SHA384" then {
        return crypto.sha384(message)
    }
    if hash_kind == "SHA-512" or hash_kind == "SHA512" then {
        return crypto.sha512(message)
    }
    return crypto.sha256(message)
}

function ecdsa_digest_scalar(digest: Bytes, n: BigInt) -> BigInt {
    let length = bytes.length(digest)
    let n_bits = bigint_bit_length(n)
    let mutable take_bits = length * 8
    if take_bits > n_bits then {
        take_bits = n_bits
    }
    let value = elliptic.to_big_be(digest, 0, length)
    if take_bits >= length * 8 then {
        return value
    }
    return bigint_shift_right(value, length * 8 - take_bits)
}

function ecdsa_public_key_from_point(curve: EllipticCurveParams, point: EllipticPoint) -> EcdsaPublicKey {
    return EcdsaPublicKey(curve: curve, point: point)
}

function ecdsa_generate_key(curve: EllipticCurveParams) -> Result<EcdsaPrivateKey, Error> {
    let generated = elliptic.generate_key(curve)
    when generated is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (d, point) = pair
            let public = ecdsa_public_key_from_point(curve, point)
            return Result.ok(value: EcdsaPrivateKey(public_key: public, d: d))
        }
    }
    return Result.error(problem: ecdsa_error("ecdsa: key generation failed"))
}

function ecdsa_private_key_from_bytes(curve: EllipticCurveParams, data: Bytes) -> Result<EcdsaPrivateKey, Error> {
    let field_length = (curve.bits + 7) / 8
    if bytes.length(data) != field_length then {
        return Result.error(problem: ecdsa_error("ecdsa: private scalar must be " + string(field_length) + " bytes for " + curve.name))
    }
    let d = elliptic.to_big_be(data, 0, field_length)
    if bigint_is_zero(d) or bigint_compare(d, curve.n) >= 0 then {
        return Result.error(problem: ecdsa_error("ecdsa: private scalar out of range"))
    }
    let point = elliptic.scalar_base_mult(curve, d)
    return Result.ok(value: EcdsaPrivateKey(public_key: ecdsa_public_key_from_point(curve, point), d: d))
}

function ecdsa_private_key_bytes(private: EcdsaPrivateKey) -> Bytes {
    let field_length = (private.public_key.curve.bits + 7) / 8
    return elliptic.to_bytes_be(private.d, field_length)
}

function ecdsa_marshal_public_key(public: EcdsaPublicKey) -> Bytes {
    return elliptic.marshal(public.curve, public.point)
}

function ecdsa_unmarshal_public_key(curve: EllipticCurveParams, data: Bytes) -> Result<EcdsaPublicKey, Error> {
    let point = elliptic.unmarshal(curve, data)
    when point is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: p) => { return Result.ok(value: ecdsa_public_key_from_point(curve, p)) }
    }
    return Result.error(problem: ecdsa_error("ecdsa: invalid public key"))
}

function ecdsa_curves_equal(first: EllipticCurveParams, second: EllipticCurveParams) -> boolean {
    if first.name != second.name or first.bits != second.bits then {
        return false
    }
    if bigint_compare(first.p, second.p) != 0 then {
        return false
    }
    if bigint_compare(first.n, second.n) != 0 then {
        return false
    }
    if bigint_compare(first.b, second.b) != 0 then {
        return false
    }
    if bigint_compare(first.gx, second.gx) != 0 then {
        return false
    }
    if bigint_compare(first.gy, second.gy) != 0 then {
        return false
    }
    return true
}

function ecdsa_public_key_equal(first: EcdsaPublicKey, second: EcdsaPublicKey) -> boolean {
    if not ecdsa_curves_equal(first.curve, second.curve) then {
        return false
    }
    if first.point.infinity or second.point.infinity then {
        return first.point.infinity and second.point.infinity
    }
    return bigint_compare(first.point.x, second.point.x) == 0 and bigint_compare(first.point.y, second.point.y) == 0
}

function ecdsa_private_key_public(private: EcdsaPrivateKey) -> EcdsaPublicKey {
    return private.public_key
}

function ecdsa_private_key_equal(first: EcdsaPrivateKey, second: EcdsaPrivateKey) -> boolean {
    return bigint_compare(first.d, second.d) == 0 and ecdsa_public_key_equal(first.public_key, second.public_key)
}

function ecdsa_sign_digest(private: EcdsaPrivateKey, digest: Bytes) -> Result<EcdsaSignature, Error> {
    let curve = private.public_key.curve
    let n = curve.n
    let z = ecdsa_digest_scalar(digest, n)
    let field_length = (curve.bits + 7) / 8
    let d_bytes = elliptic.to_bytes_be(private.d, field_length)
    let one = bigint_from_integer(1)
    let mutable counter = 0
    while counter < 256 {
        let input = bytes.new()
        bytes.append_bytes(input, d_bytes)
        bytes.append_bytes(input, digest)
        bytes.append(input, counter & 255)
        let nonce_hash = crypto.sha512(input)
        let k = elliptic.mod(elliptic.to_big_be(nonce_hash, 0, 64), n)
        counter += 1
        if not bigint_is_zero(k) then {
            let r_point = elliptic.scalar_base_mult(curve, k)
            if not r_point.infinity then {
                let r = elliptic.mod(r_point.x, n)
                if not bigint_is_zero(r) then {
                    let kinv_result = bigint_mod_inverse(k, n)
                    when kinv_result is {
                        Result.ok(value: k_inv) => {
                            let rd = elliptic.mod(bigint_mul(r, private.d), n)
                            let sum = elliptic.mod(bigint_add(z, rd), n)
                            let s = elliptic.mod(bigint_mul(k_inv, sum), n)
                            if not bigint_is_zero(s) then {
                                return Result.ok(value: EcdsaSignature(r: r, s: s))
                            }
                        }
                        Result.error(problem: e) => { }
                    }
                }
            }
        }
    }
    return Result.error(problem: ecdsa_error("ecdsa: unable to derive signature nonce"))
}

function ecdsa_verify_digest(public: EcdsaPublicKey, digest: Bytes, signature: EcdsaSignature) -> boolean {
    let curve = public.curve
    let n = curve.n
    let one = bigint_from_integer(1)
    if bigint_compare(signature.r, one) < 0 or bigint_compare(signature.r, n) >= 0 then {
        return false
    }
    if bigint_compare(signature.s, one) < 0 or bigint_compare(signature.s, n) >= 0 then {
        return false
    }
    if public.point.infinity then {
        return false
    }
    let z = ecdsa_digest_scalar(digest, n)
    let w_result = bigint_mod_inverse(signature.s, n)
    when w_result is {
        Result.error(problem: e) => { return false }
        Result.ok(value: w) => {
            let u1 = elliptic.mod(bigint_mul(z, w), n)
            let u2 = elliptic.mod(bigint_mul(signature.r, w), n)
            let p1 = elliptic.scalar_base_mult(curve, u1)
            let p2 = elliptic.scalar_mult(curve, u2, public.point)
            let sum = elliptic.add(curve, p1, p2)
            if sum.infinity then {
                return false
            }
            return bigint_compare(elliptic.mod(sum.x, n), signature.r) == 0
        }
    }
    return false
}

function ecdsa_sign(private: EcdsaPrivateKey, message: Bytes, hash_kind: string = "SHA-256") -> Result<EcdsaSignature, Error> {
    let digest = ecdsa_hash_digest(message, hash_kind)
    return ecdsa_sign_digest(private, digest)
}

function ecdsa_verify(public: EcdsaPublicKey, message: Bytes, signature: EcdsaSignature, hash_kind: string = "SHA-256") -> boolean {
    let digest = ecdsa_hash_digest(message, hash_kind)
    return ecdsa_verify_digest(public, digest, signature)
}

function ecdsa_der_length(length: integer) -> Bytes {
    let out = bytes.new()
    if length < 128 then {
        bytes.append(out, length)
    } else {
        if length < 256 then {
            bytes.append(out, 129)
            bytes.append(out, length)
        } else {
            bytes.append(out, 130)
            bytes.append(out, (length >> 8) & 255)
            bytes.append(out, length & 255)
        }
    }
    return out
}

function ecdsa_der_integer(value: BigInt) -> Bytes {
    let raw = bigint_bytes(value)
    let out = bytes.new()
    bytes.append(out, 2)
    let start = bigint_is_zero(value)
    if start then {
        bytes.append_bytes(out, ecdsa_der_length(1))
        bytes.append(out, 0)
        return out
    }
    let need_pad = ((bytes.at(raw, 0) & 255) & 128) != 0
    let mutable prefix = 0
    if need_pad then {
        prefix = 1
    }
    bytes.append_bytes(out, ecdsa_der_length(bytes.length(raw) + prefix))
    if need_pad then {
        bytes.append(out, 0)
    }
    bytes.append_bytes(out, raw)
    return out
}

function ecdsa_marshal_signature(signature: EcdsaSignature) -> Bytes {
    let body = bytes.new()
    bytes.append_bytes(body, ecdsa_der_integer(signature.r))
    bytes.append_bytes(body, ecdsa_der_integer(signature.s))
    let out = bytes.new()
    bytes.append(out, 48)
    bytes.append_bytes(out, ecdsa_der_length(bytes.length(body)))
    bytes.append_bytes(out, body)
    return out
}

function ecdsa_unmarshal_signature(data: Bytes) -> Result<EcdsaSignature, Error> {
    let count = bytes.length(data)
    if count < 8 or (bytes.at(data, 0) & 255) != 48 then {
        return Result.error(problem: ecdsa_error("ecdsa: invalid ASN.1 signature"))
    }
    let mutable offset = 1
    let len_byte = bytes.at(data, offset) & 255
    offset += 1
    let mutable seq_len = 0
    if (len_byte & 128) == 0 then {
        seq_len = len_byte
    } else {
        let nbytes = len_byte & 127
        if nbytes == 0 or nbytes > 2 or offset + nbytes > count then {
            return Result.error(problem: ecdsa_error("ecdsa: unsupported ASN.1 length"))
        }
        let mutable k = 0
        while k < nbytes {
            seq_len = (seq_len << 8) | (bytes.at(data, offset + k) & 255)
            k += 1
        }
        offset += nbytes
        if seq_len < 128 or (nbytes > 1 and (bytes.at(data, offset - nbytes) & 255) == 0) then {
            return Result.error(problem: ecdsa_error("ecdsa: non-minimal ASN.1 length"))
        }
    }
    if offset + seq_len != count then {
        return Result.error(problem: ecdsa_error("ecdsa: ASN.1 signature length mismatch"))
    }
    let mutable got_r = bigint_from_integer(0)
    let mutable got_s = bigint_from_integer(0)
    let mutable component = 0
    while component < 2 {
        if offset + 2 > count then {
            return Result.error(problem: ecdsa_error("ecdsa: truncated ASN.1 signature"))
        }
        if (bytes.at(data, offset) & 255) != 2 then {
            return Result.error(problem: ecdsa_error("ecdsa: expected INTEGER in signature"))
        }
        let ilen_byte = bytes.at(data, offset + 1) & 255
        offset += 2
        let mutable length = 0
        if (ilen_byte & 128) == 0 then {
            length = ilen_byte
        } else {
            let nbytes = ilen_byte & 127
            if nbytes == 0 or nbytes > 2 or offset + nbytes > count then {
                return Result.error(problem: ecdsa_error("ecdsa: unsupported INTEGER length"))
            }
            let mutable m = 0
            while m < nbytes {
                length = (length << 8) | (bytes.at(data, offset + m) & 255)
                m += 1
            }
            offset += nbytes
            if length < 128 or (nbytes > 1 and (bytes.at(data, offset - nbytes) & 255) == 0) then {
                return Result.error(problem: ecdsa_error("ecdsa: non-minimal INTEGER length in signature"))
            }
        }
        if length == 0 or offset + length > count then {
            return Result.error(problem: ecdsa_error("ecdsa: invalid INTEGER length in signature"))
        }
        // DER INTEGER values in ECDSA signatures are non-negative and
        // minimally encoded: the first content byte must not have its sign
        // bit set, and a leading 0x00 is allowed only to keep the next byte's
        // sign bit clear.
        let first_byte = bytes.at(data, offset) & 255
        if (first_byte & 128) != 0 then {
            return Result.error(problem: ecdsa_error("ecdsa: negative INTEGER in signature"))
        }
        if length > 1 and first_byte == 0 and ((bytes.at(data, offset + 1) & 255) & 128) == 0 then {
            return Result.error(problem: ecdsa_error("ecdsa: non-minimal INTEGER encoding in signature"))
        }
        let value = elliptic.to_big_be(data, offset, length)
        if component == 0 then {
            got_r = value
        } else {
            got_s = value
        }
        offset += length
        component += 1
    }
    if offset != count then {
        return Result.error(problem: ecdsa_error("ecdsa: trailing data in ASN.1 signature"))
    }
    return Result.ok(value: EcdsaSignature(r: got_r, s: got_s))
}

function ecdsa_sign_asn1(private: EcdsaPrivateKey, message: Bytes, hash_kind: string = "SHA-256") -> Result<Bytes, Error> {
    let signed = ecdsa_sign(private, message, hash_kind)
    when signed is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: sig) => { return Result.ok(value: ecdsa_marshal_signature(sig)) }
    }
    return Result.error(problem: ecdsa_error("ecdsa: signing failed"))
}

function ecdsa_verify_asn1(public: EcdsaPublicKey, message: Bytes, der_signature: Bytes, hash_kind: string = "SHA-256") -> boolean {
    let parsed = ecdsa_unmarshal_signature(der_signature)
    when parsed is {
        Result.error(problem: e) => { return false }
        Result.ok(value: sig) => { return ecdsa_verify(public, message, sig, hash_kind) }
    }
    return false
}

function ecdsa_verify_digest_asn1(public: EcdsaPublicKey, digest: Bytes, der_signature: Bytes) -> boolean {
    let parsed = ecdsa_unmarshal_signature(der_signature)
    when parsed is {
        Result.error(problem: e) => { return false }
        Result.ok(value: sig) => { return ecdsa_verify_digest(public, digest, sig) }
    }
    return false
}


// ------------------------------------------------------------- legacy curve methods and ECDH conversion

function ecdsa_public_key_params(public: EcdsaPublicKey) -> EllipticCurveParams {
    return public.curve
}

function ecdsa_private_key_params(private: EcdsaPrivateKey) -> EllipticCurveParams {
    return private.public_key.curve
}

function ecdsa_public_key_is_on_curve(public: EcdsaPublicKey) -> boolean {
    return elliptic.is_on_curve(public.curve, public.point)
}

function ecdsa_private_key_is_on_curve(private: EcdsaPrivateKey) -> boolean {
    return ecdsa_public_key_is_on_curve(private.public_key)
}

function ecdsa_public_key_add(public: EcdsaPublicKey, x: BigInt, y: BigInt) -> (BigInt, BigInt) {
    let point = elliptic.point(x, y)
    let sum = elliptic.add(public.curve, public.point, point)
    return (sum.x, sum.y)
}

function ecdsa_private_key_add(private: EcdsaPrivateKey, x: BigInt, y: BigInt) -> (BigInt, BigInt) {
    return ecdsa_public_key_add(private.public_key, x, y)
}

function ecdsa_public_key_double(public: EcdsaPublicKey) -> (BigInt, BigInt) {
    let doubled = elliptic.double(public.curve, public.point)
    return (doubled.x, doubled.y)
}

function ecdsa_private_key_double(private: EcdsaPrivateKey) -> (BigInt, BigInt) {
    return ecdsa_public_key_double(private.public_key)
}

function ecdsa_public_key_scalar_mult(public: EcdsaPublicKey, k: BigInt) -> (BigInt, BigInt) {
    let result = elliptic.scalar_mult(public.curve, k, public.point)
    return (result.x, result.y)
}

function ecdsa_private_key_scalar_mult(private: EcdsaPrivateKey, k: BigInt) -> (BigInt, BigInt) {
    return ecdsa_public_key_scalar_mult(private.public_key, k)
}

function ecdsa_public_key_scalar_base_mult(public: EcdsaPublicKey, k: BigInt) -> (BigInt, BigInt) {
    let result = elliptic.scalar_base_mult(public.curve, k)
    return (result.x, result.y)
}

function ecdsa_private_key_scalar_base_mult(private: EcdsaPrivateKey, k: BigInt) -> (BigInt, BigInt) {
    let result = elliptic.scalar_base_mult(private.public_key.curve, k)
    return (result.x, result.y)
}

function ecdsa_curve_to_ecdh(curve: EllipticCurveParams) -> Result<EcdhCurve, Error> {
    if curve.name == "P-256" then { return Result.ok(value: ecdh.p256()) }
    if curve.name == "P-384" then { return Result.ok(value: ecdh.p384()) }
    if curve.name == "P-521" then { return Result.ok(value: ecdh.p521()) }
    return Result.error(problem: ecdsa_error("ecdsa: unsupported curve for ECDH"))
}

function ecdsa_public_key_ecdh(public: EcdsaPublicKey) -> Result<EcdhPublicKey, Error> {
    let converted = ecdsa_curve_to_ecdh(public.curve)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: curve) => {
            return ecdh.new_public_key(curve, ecdsa_marshal_public_key(public))
        }
    }
    return Result.error(problem: ecdsa_error("ecdsa: unsupported curve for ECDH"))
}

function ecdsa_private_key_ecdh(private: EcdsaPrivateKey) -> Result<EcdhPrivateKey, Error> {
    let converted = ecdsa_curve_to_ecdh(private.public_key.curve)
    when converted is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: curve) => {
            let scalar = ecdsa_private_key_bytes(private)
            return ecdh.new_private_key(curve, scalar)
        }
    }
    return Result.error(problem: ecdsa_error("ecdsa: unsupported curve for ECDH"))
}
