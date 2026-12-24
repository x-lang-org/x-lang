// X standard library: Elliptic Curve Diffie-Hellman (module ecdh)
//
// Implements the crypto/ecdh key agreement API over X25519 (RFC 7748) and
// NIST P-256 (SEC 1 uncompressed points).  Private keys are fixed-length
// big-endian scalars (32 bytes); X25519 public keys are 32 bytes and P-256
// public keys are 65-byte uncompressed points (0x04 || X || Y).

module ecdh

import bigint
import bytes
import crypto
import elliptic
import errors
import x25519

record EcdhCurve {
    id: integer,
}

record EcdhPublicKey {
    curve: EcdhCurve,
    raw: Bytes,
}

record EcdhPrivateKey {
    curve: EcdhCurve,
    scalar: Bytes,
    public_key: EcdhPublicKey,
}

function ecdh_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function ecdh_x25519() -> EcdhCurve {
    return EcdhCurve(id: 0)
}

function ecdh_p256() -> EcdhCurve {
    return EcdhCurve(id: 1)
}

function ecdh_p384() -> EcdhCurve {
    return EcdhCurve(id: 2)
}

function ecdh_p521() -> EcdhCurve {
    return EcdhCurve(id: 3)
}

function ecdh_nist_params(curve: EcdhCurve) -> EllipticCurveParams {
    if curve.id == 2 then { return elliptic.p384() }
    if curve.id == 3 then { return elliptic.p521() }
    return elliptic.p256()
}

function ecdh_nist_field_bytes(curve: EcdhCurve) -> integer {
    if curve.id == 2 then { return 48 }
    if curve.id == 3 then { return 66 }
    return 32
}

function ecdh_curve_scalar_valid(curve: EcdhCurve, scalar: BigInt) -> boolean {
    let params = ecdh_nist_params(curve)
    return (not bigint_is_zero(scalar)) and (not bigint_is_negative(scalar)) and bigint_compare(scalar, params.n) < 0
}

function ecdh_curve_valid(curve: EcdhCurve) -> boolean {
    return curve.id >= 0 and curve.id <= 3
}

function ecdh_curve_name(curve: EcdhCurve) -> string {
    if curve.id == 0 then { return "X25519" }
    if curve.id == 1 then { return "P-256" }
    if curve.id == 2 then { return "P-384" }
    if curve.id == 3 then { return "P-521" }
    return "unknown"
}

function ecdh_p256_scalar_valid(scalar: BigInt) -> boolean {
    let params = elliptic.p256()
    return (not bigint_is_zero(scalar)) and (not bigint_is_negative(scalar)) and bigint_compare(scalar, params.n) < 0
}

function ecdh_new_public_key(curve: EcdhCurve, key: Bytes) -> Result<EcdhPublicKey, Error> {
    if curve.id == 0 then {
        if bytes.length(key) != 32 then {
            return Result.error(problem: ecdh_error("ecdh: X25519 public key must be 32 bytes"))
        }
        return Result.ok(value: EcdhPublicKey(curve: curve, raw: bytes.copy(key)))
    }
    if curve.id == 1 or curve.id == 2 or curve.id == 3 then {
        let params = ecdh_nist_params(curve)
        let point_result = elliptic.unmarshal(params, key)
        when point_result is {
            Result.error(problem: e) => { return Result.error(problem: ecdh_error("ecdh: invalid " + ecdh_curve_name(curve) + " public key")) }
            Result.ok(value: point) => {
                let encoded = elliptic.marshal(params, point)
                return Result.ok(value: EcdhPublicKey(curve: curve, raw: encoded))
            }
        }
    }
    return Result.error(problem: ecdh_error("ecdh: unknown curve"))
}

function ecdh_new_private_key(curve: EcdhCurve, key: Bytes) -> Result<EcdhPrivateKey, Error> {
    if curve.id == 0 then {
        if bytes.length(key) != 32 then {
            return Result.error(problem: ecdh_error("ecdh: X25519 private key must be 32 bytes"))
        }
        let public_result = x25519.public_key(key)
        when public_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: public_raw) => {
                let public_key = EcdhPublicKey(curve: curve, raw: public_raw)
                return Result.ok(value: EcdhPrivateKey(curve: curve, scalar: bytes.copy(key), public_key: public_key))
            }
        }
    }
    if curve.id == 1 or curve.id == 2 or curve.id == 3 then {
        let field_bytes = ecdh_nist_field_bytes(curve)
        if bytes.length(key) != field_bytes then {
            return Result.error(problem: ecdh_error("ecdh: " + ecdh_curve_name(curve) + " private key must be " + string(field_bytes) + " bytes"))
        }
        let params = ecdh_nist_params(curve)
        let scalar = elliptic.to_big_be(key, 0, field_bytes)
        if not ecdh_curve_scalar_valid(curve, scalar) then {
            return Result.error(problem: ecdh_error("ecdh: " + ecdh_curve_name(curve) + " private key out of range"))
        }
        let point = elliptic.scalar_base_mult(params, scalar)
        let public_raw = elliptic.marshal(params, point)
        let public_key = EcdhPublicKey(curve: curve, raw: public_raw)
        return Result.ok(value: EcdhPrivateKey(curve: curve, scalar: bytes.copy(key), public_key: public_key))
    }
    return Result.error(problem: ecdh_error("ecdh: unknown curve"))
}

function ecdh_generate_key(curve: EcdhCurve) -> Result<EcdhPrivateKey, Error> {
    if curve.id == 0 then {
        let random = crypto.random_bytes(32)
        when random is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => { return ecdh_new_private_key(curve, data) }
        }
    }
    if curve.id == 1 or curve.id == 2 or curve.id == 3 then {
        let field_bytes = ecdh_nist_field_bytes(curve)
        let params = ecdh_nist_params(curve)
        let excess_bits = field_bytes * 8 - params.bits
        let top_mask = (1 << (8 - excess_bits)) - 1
        let mutable attempt = 0
        while attempt < 32 {
            let random = crypto.random_bytes(field_bytes)
            when random is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: data) => {
                    let candidate = bytes.copy(data)
                    let first = (_runtime_bytes_get(candidate, 0) & 255) & top_mask
                    _runtime_bytes_set(candidate, 0, first)
                    let scalar = elliptic.to_big_be(candidate, 0, field_bytes)
                    if ecdh_curve_scalar_valid(curve, scalar) then {
                        return ecdh_new_private_key(curve, candidate)
                    }
                }
            }
            attempt += 1
        }
        return Result.error(problem: ecdh_error("ecdh: key generation failed"))
    }
    return Result.error(problem: ecdh_error("ecdh: unknown curve"))
}

function ecdh_private_key_public(key: EcdhPrivateKey) -> EcdhPublicKey {
    return key.public_key
}

function ecdh_private_key_bytes(key: EcdhPrivateKey) -> Bytes {
    return bytes.copy(key.scalar)
}

function ecdh_private_key_curve(key: EcdhPrivateKey) -> EcdhCurve {
    return key.curve
}

function ecdh_private_key_equal(first: EcdhPrivateKey, second: EcdhPrivateKey) -> boolean {
    if first.curve.id != second.curve.id then { return false }
    return bytes.equal(first.scalar, second.scalar)
}

function ecdh_public_key_bytes(key: EcdhPublicKey) -> Bytes {
    return bytes.copy(key.raw)
}

function ecdh_public_key_curve(key: EcdhPublicKey) -> EcdhCurve {
    return key.curve
}

function ecdh_public_key_equal(first: EcdhPublicKey, second: EcdhPublicKey) -> boolean {
    if first.curve.id != second.curve.id then { return false }
    return bytes.equal(first.raw, second.raw)
}

function ecdh_all_zero(data: Bytes) -> boolean {
    let mutable i = 0
    while i < bytes.length(data) {
        if (_runtime_bytes_get(data, i) & 255) != 0 then { return false }
        i += 1
    }
    return true
}

function ecdh_ecdh(private_key: EcdhPrivateKey, peer_public: EcdhPublicKey) -> Result<Bytes, Error> {
    if private_key.curve.id != peer_public.curve.id then {
        return Result.error(problem: ecdh_error("ecdh: mismatched curves"))
    }
    if private_key.curve.id == 0 then {
        let shared = x25519.shared_secret(private_key.scalar, peer_public.raw)
        when shared is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: secret) => {
                if ecdh_all_zero(secret) then {
                    return Result.error(problem: ecdh_error("ecdh: low order X25519 point"))
                }
                return Result.ok(value: secret)
            }
        }
    }
    if private_key.curve.id == 1 or private_key.curve.id == 2 or private_key.curve.id == 3 then {
        let params = ecdh_nist_params(private_key.curve)
        let field_bytes = ecdh_nist_field_bytes(private_key.curve)
        let point_result = elliptic.unmarshal(params, peer_public.raw)
        when point_result is {
            Result.error(problem: e) => { return Result.error(problem: ecdh_error("ecdh: invalid " + ecdh_curve_name(private_key.curve) + " public key")) }
            Result.ok(value: peer_point) => {
                let scalar = elliptic.to_big_be(private_key.scalar, 0, field_bytes)
                let result = elliptic.scalar_mult(params, scalar, peer_point)
                if elliptic.is_identity(params, result) then {
                    return Result.error(problem: ecdh_error("ecdh: " + ecdh_curve_name(private_key.curve) + " point at infinity"))
                }
                return Result.ok(value: elliptic.to_bytes_be(result.x, field_bytes))
            }
        }
    }
    return Result.error(problem: ecdh_error("ecdh: unknown curve"))
}
