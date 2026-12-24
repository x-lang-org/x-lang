// X standard library: Ed25519 signatures (RFC 8032) (module ed25519)
//
// Twisted Edwards curve arithmetic over GF(2^255 - 19) in extended
// coordinates using the bigint module, plus SHA-512 from the crypto module.
// Verified against the RFC 8032 test vectors.

module ed25519

import bigint
import bytes
import crypto
import errors

constant ED25519_SEED_SIZE = 32
constant ED25519_PUBLIC_KEY_SIZE = 32
constant ED25519_SIGNATURE_SIZE = 64
constant ED25519_PRIVATE_KEY_SIZE = 64
constant ED25519_HASH_NONE = 0
constant ED25519_HASH_SHA512 = 7

record EdPoint {
    x: BigInt,
    y: BigInt,
    z: BigInt,
    t: BigInt,
}

record EdParams {
    p: BigInt,
    l: BigInt,
    d: BigInt,
    d2: BigInt,
    bx: BigInt,
    by: BigInt,
    sqrt_m1: BigInt,
    base: EdPoint,
}

record EdExpanded {
    scalar: BigInt,
    prefix: Bytes,
}

function ed25519_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function ed25519_modp(value: BigInt, p: BigInt) -> BigInt {
    return bigint_nonnegative_remainder(value, p)
}

function ed25519_le_to_big(data: Bytes, offset: integer, length: integer) -> BigInt {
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

function ed25519_big_to_le(value: BigInt, length: integer) -> Bytes {
    let out = bytes.new(length)
    let base = bigint_from_integer(256)
    let mutable current = bigint_copy(value)
    let mutable i = 0
    while i < length {
        let digit = bigint_mod(current, base)
        bytes.append(out, bigint_to_integer(digit) & 255)
        current = bigint_div(current, base)
        i += 1
    }
    return out
}

function ed25519_mod_inverse(value: BigInt, modulus: BigInt) -> Result<BigInt, Error> {
    let result = bigint_mod_inverse(value, modulus)
    when result is {
        Result.ok(value: v) => { return Result.ok(value: v) }
        Result.error(problem: e) => { return Result.error(problem: ed25519_error("ed25519: modular inverse does not exist")) }
    }
    return Result.error(problem: ed25519_error("ed25519: modular inverse failed"))
}

function ed25519_recover_x(y: BigInt, sign: integer, p: BigInt, d: BigInt, sqrt_m1: BigInt) -> Result<BigInt, Error> {
    let y2 = ed25519_modp(bigint_mul(y, y), p)
    let u = ed25519_modp(bigint_sub(y2, bigint_from_integer(1)), p)
    let v = ed25519_modp(bigint_add(bigint_mul(d, y2), bigint_from_integer(1)), p)
    let inv_result = ed25519_mod_inverse(v, p)
    when inv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: v_inv) => {
            let xcand = ed25519_modp(bigint_mul(u, v_inv), p)
            let exponent = bigint_div(bigint_add(p, bigint_from_integer(3)), bigint_from_integer(8))
            let mutable x = bigint_pow_mod(xcand, exponent, p)
            let check1 = ed25519_modp(bigint_sub(bigint_mul(x, x), xcand), p)
            if not bigint_is_zero(check1) then {
                x = ed25519_modp(bigint_mul(x, sqrt_m1), p)
            }
            let check2 = ed25519_modp(bigint_sub(bigint_mul(x, x), xcand), p)
            if not bigint_is_zero(check2) then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "ed25519: point is not on the curve"))
            }
            let want_odd = sign != 0
            if bigint_is_zero(x) and want_odd then {
                return Result.error(problem: ed25519_error("ed25519: invalid point"))
            }
            if bigint_is_odd(x) != want_odd then {
                x = ed25519_modp(bigint_sub(p, x), p)
            }
            return Result.ok(value: x)
        }
    }
    return Result.error(problem: ed25519_error("ed25519: invalid point"))
}

function ed25519_make_params() -> Result<EdParams, Error> {
    let two = bigint_from_integer(2)
    let p = bigint_sub(bigint_pow(two, 255), bigint_from_integer(19))
    let l = bigint_parse("7237005577332262213973186563042994240857116359379907606001950938285454250989")
    let inv5_result = ed25519_mod_inverse(bigint_from_integer(5), p)
    when inv5_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: inv5) => {
            let by = ed25519_modp(bigint_mul(bigint_from_integer(4), inv5), p)
            let inv_d_result = ed25519_mod_inverse(bigint_from_integer(121666), p)
            when inv_d_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: inv_d) => {
                    let d = ed25519_modp(bigint_mul(bigint_from_integer(-121665), inv_d), p)
                    let d2 = ed25519_modp(bigint_mul(d, bigint_from_integer(2)), p)
                    let exponent = bigint_div(bigint_sub(p, bigint_from_integer(1)), bigint_from_integer(4))
                    let sqrt_m1 = bigint_pow_mod(two, exponent, p)
                    let bx_result = ed25519_recover_x(by, 0, p, d, sqrt_m1)
                    when bx_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: bx) => {
                            let t = ed25519_modp(bigint_mul(bx, by), p)
                            let base = EdPoint(x: bx, y: by, z: bigint_from_integer(1), t: t)
                            return Result.ok(value: EdParams(p: p, l: l, d: d, d2: d2, bx: bx, by: by, sqrt_m1: sqrt_m1, base: base))
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: ed25519_error("ed25519: parameter setup failed"))
}

function ed25519_point_add(first: EdPoint, second: EdPoint, params: EdParams) -> EdPoint {
    let p = params.p
    let a = ed25519_modp(bigint_mul(bigint_sub(first.y, first.x), bigint_sub(second.y, second.x)), p)
    let b = ed25519_modp(bigint_mul(bigint_add(first.y, first.x), bigint_add(second.y, second.x)), p)
    let c = ed25519_modp(bigint_mul(bigint_mul(first.t, params.d2), second.t), p)
    let d = ed25519_modp(bigint_mul(bigint_from_integer(2), bigint_mul(first.z, second.z)), p)
    let e = ed25519_modp(bigint_sub(b, a), p)
    let f = ed25519_modp(bigint_sub(d, c), p)
    let g = ed25519_modp(bigint_add(d, c), p)
    let h = ed25519_modp(bigint_add(b, a), p)
    return EdPoint(
        x: ed25519_modp(bigint_mul(e, f), p),
        y: ed25519_modp(bigint_mul(g, h), p),
        t: ed25519_modp(bigint_mul(e, h), p),
        z: ed25519_modp(bigint_mul(f, g), p))
}

function ed25519_point_mult(scalar: BigInt, point: EdPoint, params: EdParams) -> EdPoint {
    let identity = EdPoint(x: bigint_from_integer(0), y: bigint_from_integer(1), z: bigint_from_integer(1), t: bigint_from_integer(0))
    let mutable result = identity
    let scalar_bytes = bigint_bytes(scalar)
    let count = bytes.length(scalar_bytes)
    let mutable index = 0
    while index < count {
        let byte_value = _runtime_bytes_get(scalar_bytes, index) & 255
        let mutable bit = 7
        while bit >= 0 {
            result = ed25519_point_add(result, result, params)
            if ((byte_value >> bit) & 1) != 0 then {
                result = ed25519_point_add(result, point, params)
            }
            bit -= 1
        }
        index += 1
    }
    return result
}

function ed25519_encode_point(point: EdPoint, params: EdParams) -> Result<Bytes, Error> {
    let inv_result = ed25519_mod_inverse(point.z, params.p)
    when inv_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: z_inv) => {
            let x = ed25519_modp(bigint_mul(point.x, z_inv), params.p)
            let y = ed25519_modp(bigint_mul(point.y, z_inv), params.p)
            let encoded = ed25519_big_to_le(y, 32)
            if bigint_is_odd(x) then {
                bytes.set(encoded, 31, (_runtime_bytes_get(encoded, 31) & 255) | 128)
            }
            return Result.ok(value: encoded)
        }
    }
    return Result.error(problem: ed25519_error("ed25519: point encoding failed"))
}

function ed25519_decode_point(data: Bytes, offset: integer, params: EdParams) -> Result<EdPoint, Error> {
    if offset + 32 > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "ed25519: point encoding too short"))
    }
    let encoded = bytes.copy(bytes.slice(data, offset, offset + 32))
    let sign = (_runtime_bytes_get(encoded, 31) >> 7) & 1
    bytes.set(encoded, 31, (_runtime_bytes_get(encoded, 31) & 255) & 127)
    let y = ed25519_le_to_big(encoded, 0, 32)
    if bigint_compare(y, params.p) >= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "ed25519: invalid point encoding"))
    }
    let x_result = ed25519_recover_x(y, sign, params.p, params.d, params.sqrt_m1)
    when x_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: x) => {
            let t = ed25519_modp(bigint_mul(x, y), params.p)
            return Result.ok(value: EdPoint(x: x, y: y, z: bigint_from_integer(1), t: t))
        }
    }
    return Result.error(problem: ed25519_error("ed25519: point decoding failed"))
}

function ed25519_expand_seed(seed: Bytes) -> Result<EdExpanded, Error> {
    if bytes.length(seed) != 32 then {
        return Result.error(problem: ed25519_error("ed25519: seed must be 32 bytes"))
    }
    let h = crypto.sha512(seed)
    let a_bytes = bytes.copy(bytes.slice(h, 0, 32))
    bytes.set(a_bytes, 0, (_runtime_bytes_get(a_bytes, 0) & 255) & 248)
    bytes.set(a_bytes, 31, ((_runtime_bytes_get(a_bytes, 31) & 255) & 63) | 64)
    let scalar = ed25519_le_to_big(a_bytes, 0, 32)
    let prefix = bytes.copy(bytes.slice(h, 32, 64))
    return Result.ok(value: EdExpanded(scalar: scalar, prefix: prefix))
}

function ed25519_public_key(seed: Bytes) -> Result<Bytes, Error> {
    let expanded = ed25519_expand_seed(seed)
    when expanded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: key) => {
            let params_result = ed25519_make_params()
            when params_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: params) => {
                    let point = ed25519_point_mult(key.scalar, params.base, params)
                    return ed25519_encode_point(point, params)
                }
            }
        }
    }
    return Result.error(problem: ed25519_error("ed25519: public key derivation failed"))
}

function ed25519_new_key_from_seed(seed: Bytes) -> Result<Bytes, Error> {
    let public_result = ed25519_public_key(seed)
    when public_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: public) => {
            let out = bytes.new(64)
            bytes.append_bytes(out, seed)
            bytes.append_bytes(out, public)
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: ed25519_error("ed25519: key derivation failed"))
}

function ed25519_sign(seed: Bytes, message: Bytes) -> Result<Bytes, Error> {
    let expanded = ed25519_expand_seed(seed)
    when expanded is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: key) => {
            let params_result = ed25519_make_params()
            when params_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: params) => {
                    let prefix_message = bytes.new()
                    bytes.append_bytes(prefix_message, key.prefix)
                    bytes.append_bytes(prefix_message, message)
                    let r_hash = crypto.sha512(prefix_message)
                    let r = bigint_mod(ed25519_le_to_big(r_hash, 0, 64), params.l)
                    let r_point = ed25519_point_mult(r, params.base, params)
                    let r_result = ed25519_encode_point(r_point, params)
                    when r_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: r_bytes) => {
                            let public_result = ed25519_public_key(seed)
                            when public_result is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: public_bytes) => {
                                    let k_input = bytes.new()
                                    bytes.append_bytes(k_input, r_bytes)
                                    bytes.append_bytes(k_input, public_bytes)
                                    bytes.append_bytes(k_input, message)
                                    let k_hash = crypto.sha512(k_input)
                                    let k = bigint_mod(ed25519_le_to_big(k_hash, 0, 64), params.l)
                                    let s = bigint_mod(bigint_add(r, bigint_mul(k, key.scalar)), params.l)
                                    let s_bytes = ed25519_big_to_le(s, 32)
                                    let signature = bytes.new(64)
                                    bytes.append_bytes(signature, r_bytes)
                                    bytes.append_bytes(signature, s_bytes)
                                    return Result.ok(value: signature)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return Result.error(problem: ed25519_error("ed25519: signing failed"))
}

function ed25519_generate_key() -> Result<(Bytes, Bytes), Error> {
    let random = crypto.random_bytes(32)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: seed) => {
            let public_result = ed25519_public_key(seed)
            when public_result is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: public_key) => { return Result.ok(value: (public_key, seed)) }
            }
        }
    }
}

function ed25519_private_key_public(private_key: Bytes) -> Result<Bytes, Error> {
    return ed25519_public_key(private_key)
}

function ed25519_private_key_seed(private_key: Bytes) -> Bytes {
    return bytes.copy(private_key)
}

function ed25519_private_key_sign(private_key: Bytes, message: Bytes) -> Result<Bytes, Error> {
    return ed25519_sign(private_key, message)
}

function ed25519_private_key_equal(first: Bytes, second: Bytes) -> boolean {
    let first_public = ed25519_public_key(first)
    let second_public = ed25519_public_key(second)
    let mutable a = bytes.new()
    let mutable b = bytes.new()
    when first_public is {
        Result.ok(value: p) => { a = p }
        Result.error(problem: e) => { return false }
    }
    when second_public is {
        Result.ok(value: p) => { b = p }
        Result.error(problem: e) => { return false }
    }
    return bytes.equal(a, b)
}

function ed25519_public_key_equal(first: Bytes, second: Bytes) -> boolean {
    return bytes.equal(first, second)
}

function ed25519_verify(public_key: Bytes, message: Bytes, signature: Bytes) -> boolean {
    if bytes.length(public_key) != 32 then {
        return false
    }
    if bytes.length(signature) != 64 then {
        return false
    }
    let params_result = ed25519_make_params()
    when params_result is {
        Result.error(problem: e) => { return false }
        Result.ok(value: params) => {
            let s = ed25519_le_to_big(signature, 32, 32)
            if bigint_compare(s, params.l) >= 0 then {
                return false
            }
            let a_result = ed25519_decode_point(public_key, 0, params)
            when a_result is {
                Result.error(problem: e) => { return false }
                Result.ok(value: a_point) => {
                    let r_result = ed25519_decode_point(signature, 0, params)
                    when r_result is {
                        Result.error(problem: e) => { return false }
                        Result.ok(value: r_point) => {
                            let k_input = bytes.new()
                            bytes.append_bytes(k_input, bytes.slice(signature, 0, 32))
                            bytes.append_bytes(k_input, public_key)
                            bytes.append_bytes(k_input, message)
                            let k_hash = crypto.sha512(k_input)
                            let k = bigint_mod(ed25519_le_to_big(k_hash, 0, 64), params.l)
                            let lhs = ed25519_point_mult(s, params.base, params)
                            let rhs = ed25519_point_add(r_point, ed25519_point_mult(k, a_point, params), params)
                            let lhs_enc = ed25519_encode_point(lhs, params)
                            let rhs_enc = ed25519_encode_point(rhs, params)
                            when lhs_enc is {
                                Result.error(problem: e) => { return false }
                                Result.ok(value: lhs_bytes) => {
                                    when rhs_enc is {
                                        Result.error(problem: e) => { return false }
                                        Result.ok(value: rhs_bytes) => {
                                            return bytes.equal(lhs_bytes, rhs_bytes)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

record EdOptions {
    hash: integer,
    context: string,
}

function ed25519_options_hash_func(options: EdOptions) -> integer {
    return options.hash
}

function ed25519_domain(flag: integer, context: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, bytes.from_string("SigEd25519 no Ed25519 collisions"))
    bytes.append(out, flag)
    bytes.append(out, bytes.length(context))
    bytes.append_bytes(out, context)
    return out
}

function ed25519_verify_domain(public_key: Bytes, message: Bytes, signature: Bytes, domain: Bytes) -> boolean {
    if bytes.length(public_key) != 32 then {
        return false
    }
    if bytes.length(signature) != 64 then {
        return false
    }
    let params_result = ed25519_make_params()
    when params_result is {
        Result.error(problem: e) => { return false }
        Result.ok(value: params) => {
            let s = ed25519_le_to_big(signature, 32, 32)
            if bigint_compare(s, params.l) >= 0 then {
                return false
            }
            let a_result = ed25519_decode_point(public_key, 0, params)
            when a_result is {
                Result.error(problem: e) => { return false }
                Result.ok(value: a_point) => {
                    let r_result = ed25519_decode_point(signature, 0, params)
                    when r_result is {
                        Result.error(problem: e) => { return false }
                        Result.ok(value: r_point) => {
                            let k_input = bytes.new()
                            bytes.append_bytes(k_input, domain)
                            bytes.append_bytes(k_input, bytes.slice(signature, 0, 32))
                            bytes.append_bytes(k_input, public_key)
                            bytes.append_bytes(k_input, message)
                            let k_hash = crypto.sha512(k_input)
                            let k = bigint_mod(ed25519_le_to_big(k_hash, 0, 64), params.l)
                            let lhs = ed25519_point_mult(s, params.base, params)
                            let rhs = ed25519_point_add(r_point, ed25519_point_mult(k, a_point, params), params)
                            let lhs_enc = ed25519_encode_point(lhs, params)
                            let rhs_enc = ed25519_encode_point(rhs, params)
                            when lhs_enc is {
                                Result.error(problem: e) => { return false }
                                Result.ok(value: lhs_bytes) => {
                                    when rhs_enc is {
                                        Result.error(problem: e) => { return false }
                                        Result.ok(value: rhs_bytes) => { return bytes.equal(lhs_bytes, rhs_bytes) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

function ed25519_verify_with_options(public_key: Bytes, message: Bytes, signature: Bytes, options: EdOptions) -> Result<unit, Error> {
    if bytes.length(public_key) != 32 then {
        return Result.error(problem: ed25519_error("ed25519: bad public key length: " + string(bytes.length(public_key))))
    }
    let context = bytes.from_string(options.context)
    if bytes.length(context) > 255 then {
        return Result.error(problem: ed25519_error("ed25519: bad context length"))
    }
    if options.hash == ED25519_HASH_NONE then {
        if options.context.length() == 0 then {
            if ed25519_verify(public_key, message, signature) then {
                return Result.ok(value: ())
            }
            return Result.error(problem: ed25519_error("ed25519: verification error"))
        }
        let domain = ed25519_domain(0, context)
        if ed25519_verify_domain(public_key, message, signature, domain) then {
            return Result.ok(value: ())
        }
        return Result.error(problem: ed25519_error("ed25519: verification error"))
    }
    if options.hash == ED25519_HASH_SHA512 then {
        if bytes.length(message) != 64 then {
            return Result.error(problem: ed25519_error("ed25519: bad Ed25519ph message hash length: " + string(bytes.length(message))))
        }
        let domain = ed25519_domain(1, context)
        if ed25519_verify_domain(public_key, message, signature, domain) then {
            return Result.ok(value: ())
        }
        return Result.error(problem: ed25519_error("ed25519: verification error"))
    }
    return Result.error(problem: ed25519_error("ed25519: expected opts.Hash zero (unhashed message, for standard Ed25519) or SHA-512 (for Ed25519ph)"))
}
