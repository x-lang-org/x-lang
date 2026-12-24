// X standard library: Digital Signature Algorithm (module dsa)
//
// Implements DSA domain parameter generation, key generation and FIPS 186
// signing/verification with arbitrary-precision bigint arithmetic.

module dsa

import bigint
import bytes
import crand
import errors

constant DSA_L1024N160 = 0
constant DSA_L2048N224 = 1
constant DSA_L2048N256 = 2
constant DSA_L3072N256 = 3

alias DsaParameterSizes = integer

record DsaParameters {
    p: BigInt,
    q: BigInt,
    g: BigInt,
}

record DsaPublicKey {
    parameters: DsaParameters,
    y: BigInt,
}

record DsaPrivateKey {
    public_key: DsaPublicKey,
    x: BigInt,
}

function dsa_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function dsa_err_invalid_public_key() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "crypto/dsa: invalid public key")
}

function dsa_from_hex(text: string) -> BigInt {
    when bigint.parse_base(text, 16) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail("dsa: invalid hex constant") }
    }
    return bigint_from_integer(0)
}

function dsa_parameters_valid(params: DsaParameters) -> boolean {
    let zero = bigint_from_integer(0)
    if bigint_compare(params.p, zero) <= 0 then { return false }
    if bigint_compare(params.q, zero) <= 0 then { return false }
    if bigint_compare(params.g, zero) <= 0 then { return false }
    return true
}

// Convert a digest to the FIPS 186 z value: the leftmost min(N, outlen)
// bits of the digest, where N is the bit length of q.  When q's bit length
// is a multiple of 8 (all supported parameter sets), this is simply the
// leftmost min(N/8, digest length) digest bytes interpreted big-endian.
function dsa_hash_to_int(digest: Bytes, q: BigInt) -> BigInt {
    let n_bits = bigint_bit_length(q)
    let order_bytes = (n_bits + 7) / 8
    let mutable h = digest
    if bytes.length(h) > order_bytes then {        h = bytes.slice(h, 0, order_bytes)
    }
    let value = bigint_set_bytes(h)
    let excess = bytes.length(h) * 8 - n_bits
    if excess > 0 then {
        return bigint_shift_right(value, excess)
    }
    return value
}

function dsa_generate_parameters(sizes: integer) -> Result<DsaParameters, Error> {
    let mutable l_bits = 0
    let mutable n_bits = 0
    if sizes == DSA_L1024N160 then { l_bits = 1024; n_bits = 160 }
    if sizes == DSA_L2048N224 then { l_bits = 2048; n_bits = 224 }
    if sizes == DSA_L2048N256 then { l_bits = 2048; n_bits = 256 }
    if sizes == DSA_L3072N256 then { l_bits = 3072; n_bits = 256 }
    if l_bits == 0 then {
        return Result.error(problem: dsa_error("crypto/dsa: invalid ParameterSizes"))
    }
    let one = bigint_from_integer(1)
    let two = bigint_from_integer(2)
    let mutable keep_q = true
    let mutable q = one
    while keep_q {
        let q_result = crand.prime(n_bits)
        when q_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: qv) => {
                // FIPS 186-3 requires the top and bottom bits of q to be set.
                q = qv
                keep_q = false
            }
        }
    }
    let max_t = bigint_pow(two, l_bits - n_bits)
    let mutable keep_p = true
    let mutable p = one
    while keep_p {
        let t_result = crand.int(max_t)
        when t_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: t) => {
                let k = bigint_add(bigint_shift_left(t, 1), two)
                let candidate = bigint_add(bigint_mul(q, k), one)
                if bigint_bit_length(candidate) == l_bits and crand.is_probable_prime(candidate, 20) then {
                    p = candidate
                    keep_p = false
                }
            }
        }
    }
    let exponent = bigint_div(bigint_sub(p, one), q)
    let mutable keep_g = true
    let mutable g = one
    while keep_g {
        let h_result = crand.int(bigint_sub(p, bigint_from_integer(2)))
        when h_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: h_rand) => {
                let h = bigint_add(h_rand, two)
                let candidate = bigint_pow_mod(h, exponent, p)
                if bigint_compare(candidate, one) != 0 then {
                    g = candidate
                    keep_g = false
                }
            }
        }
    }
    return Result.ok(value: DsaParameters(p: p, q: q, g: g))
}

function dsa_generate_key(params: DsaParameters) -> Result<DsaPrivateKey, Error> {
    if not dsa_parameters_valid(params) then {
        return Result.error(problem: dsa_error("crypto/dsa: parameters not set up before generating key"))
    }
    if bigint_bit_length(params.q) % 8 != 0 then {
        return Result.error(problem: dsa_error("crypto/dsa: invalid parameters"))
    }
    let one = bigint_from_integer(1)
    let mutable keep_going = true
    let mutable x = one
    while keep_going {
        let x_result = crand.int(params.q)
        when x_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: candidate) => {
                if bigint_sign(candidate) > 0 then {
                    x = candidate
                    keep_going = false
                }
            }
        }
    }
    let y = bigint_pow_mod(params.g, x, params.p)
    let public = DsaPublicKey(parameters: params, y: y)
    return Result.ok(value: DsaPrivateKey(public_key: public, x: x))
}

function dsa_sign(private: DsaPrivateKey, digest: Bytes) -> Result<(BigInt, BigInt), Error> {
    let params = private.public_key.parameters
    let n_bits = bigint_bit_length(params.q)
    if bigint_sign(params.q) <= 0 or bigint_sign(params.p) <= 0 or bigint_sign(params.g) <= 0 or bigint_sign(private.x) <= 0 or n_bits % 8 != 0 then {
        return Result.error(problem: dsa_err_invalid_public_key())
    }
    let one = bigint_from_integer(1)
    let z = bigint_nonnegative_remainder(dsa_hash_to_int(digest, params.q), params.q)
    let mutable attempts = 10
    let mutable done = false
    let mutable out_r = bigint_from_integer(0)
    let mutable out_s = bigint_from_integer(0)
    while attempts > 0 and not done {
        attempts -= 1
        let k_result = crand.int(params.q)
        let mutable k = bigint_from_integer(0)
        let mutable valid_k = false
        when k_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: kv) => {
                if bigint_sign(kv) > 0 then {
                    k = kv
                    valid_k = true
                }
            }
        }
        if valid_k then {
            let k_inv_result = bigint_mod_inverse(k, params.q)
            when k_inv_result is {
                Result.ok(value: k_inv) => {
                    let r = bigint_nonnegative_remainder(bigint_pow_mod(params.g, k, params.p), params.q)
                    if bigint_sign(r) > 0 then {
                        let xr = bigint_mul(private.x, r)
                        let sum = bigint_nonnegative_remainder(bigint_add(xr, z), params.q)
                        let s = bigint_nonnegative_remainder(bigint_mul(sum, k_inv), params.q)
                        if bigint_sign(s) > 0 then {
                            out_r = r
                            out_s = s
                            done = true
                        }
                    }
                }
                Result.error(problem: e) => { }
            }
        }
    }
    if not done then {
        return Result.error(problem: dsa_err_invalid_public_key())
    }
    return Result.ok(value: (out_r, out_s))
}

function dsa_verify(public: DsaPublicKey, digest: Bytes, r: BigInt, s: BigInt) -> boolean {
    let params = public.parameters
    if bigint_sign(params.p) <= 0 then { return false }
    if bigint_sign(r) < 1 or bigint_compare(r, params.q) >= 0 then { return false }
    if bigint_sign(s) < 1 or bigint_compare(s, params.q) >= 0 then { return false }
    let w_result = bigint_mod_inverse(s, params.q)
    let mutable w = bigint_from_integer(0)
    when w_result is {
        Result.ok(value: wv) => { w = wv }
        Result.error(problem: e) => { return false }
    }
    let n_bits = bigint_bit_length(params.q)
    if n_bits % 8 != 0 then { return false }
    let z = bigint_nonnegative_remainder(dsa_hash_to_int(digest, params.q), params.q)
    let u1 = bigint_nonnegative_remainder(bigint_mul(z, w), params.q)
    let u2 = bigint_nonnegative_remainder(bigint_mul(r, w), params.q)
    let v1 = bigint_pow_mod(params.g, u1, params.p)
    let v2 = bigint_pow_mod(public.y, u2, params.p)
    let v = bigint_nonnegative_remainder(bigint_nonnegative_remainder(bigint_mul(v1, v2), params.p), params.q)
    return bigint_compare(v, r) == 0
}
