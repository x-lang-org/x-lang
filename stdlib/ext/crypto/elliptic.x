// X standard library: short Weierstrass elliptic curve arithmetic for NIST
// P-256 (secp256r1) using bigint modular arithmetic (module elliptic)
//
// Points are handled internally in Jacobian coordinates and exposed in affine
// form.  The implementation follows the standard group law for curves with
// a = -3 and is verified against ECDSA/ECDH test vectors.

module elliptic

import bigint
import bytes
import crypto
import errors

constant ELLIPTIC_P256_FIELD_BYTES = 32

record EllipticCurveParams {
    name: string,
    p: BigInt,
    n: BigInt,
    b: BigInt,
    gx: BigInt,
    gy: BigInt,
    bits: integer,
}

record EllipticPoint {
    x: BigInt,
    y: BigInt,
    infinity: boolean,
}

record EllipticJacPoint {
    x: BigInt,
    y: BigInt,
    z: BigInt,
    infinity: boolean,
}

function elliptic_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function elliptic_from_hex(text: string) -> BigInt {
    when bigint.parse_base(text, 16) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { _runtime_fail("elliptic: invalid constant") }
    }
    return bigint_from_integer(0)
}

function elliptic_mod(value: BigInt, p: BigInt) -> BigInt {
    return bigint_nonnegative_remainder(value, p)
}

function elliptic_mulmod(a: BigInt, b: BigInt, p: BigInt) -> BigInt {
    return elliptic_mod(bigint_mul(a, b), p)
}

function elliptic_to_big_be(data: Bytes, offset: integer, length: integer) -> BigInt {
    let mutable value = bigint_from_integer(0)
    let factor = bigint_from_integer(256)
    let mutable i = 0
    while i < length {
        let b = _runtime_bytes_get(data, offset + i) & 255
        value = bigint_add(bigint_mul(value, factor), bigint_from_integer(b))
        i += 1
    }
    return value
}

function elliptic_to_bytes_be(value: BigInt, length: integer) -> Bytes {
    let mutable digits: [integer] = []
    let base = bigint_from_integer(256)
    let mutable current = bigint_copy(value)
    let mutable i = 0
    while i < length {
        digits.push(bigint_to_integer(bigint_mod(current, base)) & 255)
        current = bigint_div(current, base)
        i += 1
    }
    let out = bytes.new(length)
    i = length - 1
    while i >= 0 {
        bytes.append(out, digits[i])
        i -= 1
    }
    return out
}

function elliptic_p256() -> EllipticCurveParams {
    return EllipticCurveParams(
        name: "P-256",
        p: elliptic_from_hex("ffffffff00000001000000000000000000000000ffffffffffffffffffffffff"),
        n: elliptic_from_hex("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551"),
        b: elliptic_from_hex("5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b"),
        gx: elliptic_from_hex("6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296"),
        gy: elliptic_from_hex("4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5"),
        bits: 256)
}

function elliptic_p224() -> EllipticCurveParams {
    return EllipticCurveParams(
        name: "P-224",
        p: elliptic_from_hex("ffffffffffffffffffffffffffffffff000000000000000000000001"),
        n: elliptic_from_hex("ffffffffffffffffffffffffffff16a2e0b8f03e13dd29455c5c2a3d"),
        b: elliptic_from_hex("b4050a850c04b3abf54132565044b0b7d7bfd8ba270b39432355ffb4"),
        gx: elliptic_from_hex("b70e0cbd6bb4bf7f321390b94a03c1d356c21122343280d6115c1d21"),
        gy: elliptic_from_hex("bd376388b5f723fb4c22dfe6cd4375a05a07476444d5819985007e34"),
        bits: 224)
}

function elliptic_p384() -> EllipticCurveParams {
    return EllipticCurveParams(
        name: "P-384",
        p: elliptic_from_hex("fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff0000000000000000ffffffff"),
        n: elliptic_from_hex("ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973"),
        b: elliptic_from_hex("b3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088f5013875ac656398d8a2ed19d2a85c8edd3ec2aef"),
        gx: elliptic_from_hex("aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7"),
        gy: elliptic_from_hex("3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f"),
        bits: 384)
}

function elliptic_p521() -> EllipticCurveParams {
    return EllipticCurveParams(
        name: "P-521",
        p: elliptic_from_hex("01ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"),
        n: elliptic_from_hex("01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409"),
        b: elliptic_from_hex("0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef451fd46b503f00"),
        gx: elliptic_from_hex("00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66"),
        gy: elliptic_from_hex("011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16650"),
        bits: 521)
}

function elliptic_params(curve: EllipticCurveParams) -> EllipticCurveParams {
    return curve
}

function elliptic_is_on_curve(curve: EllipticCurveParams, point: EllipticPoint) -> boolean {
    if point.infinity then {
        return false
    }
    let p = curve.p
    let lhs = elliptic_mod(bigint_mul(point.y, point.y), p)
    let x2 = elliptic_mod(bigint_mul(point.x, point.x), p)
    let x3 = elliptic_mod(bigint_mul(x2, point.x), p)
    let three_x = elliptic_mod(bigint_mul(bigint_from_integer(3), point.x), p)
    let rhs = elliptic_mod(bigint_add(bigint_sub(x3, three_x), curve.b), p)
    return bigint_compare(lhs, rhs) == 0
}

function elliptic_point(x: BigInt, y: BigInt) -> EllipticPoint {
    return EllipticPoint(x: x, y: y, infinity: false)
}

function elliptic_jac_infinity() -> EllipticJacPoint {
    return EllipticJacPoint(x: bigint_from_integer(0), y: bigint_from_integer(1), z: bigint_from_integer(0), infinity: true)
}

function elliptic_jac_from_affine(point: EllipticPoint) -> EllipticJacPoint {
    if point.infinity then {
        return elliptic_jac_infinity()
    }
    return EllipticJacPoint(x: point.x, y: point.y, z: bigint_from_integer(1), infinity: false)
}

function elliptic_jac_to_affine(jac: EllipticJacPoint, p: BigInt) -> EllipticPoint {
    if jac.infinity or bigint_is_zero(jac.z) then {
        return EllipticPoint(x: bigint_from_integer(0), y: bigint_from_integer(0), infinity: true)
    }
    let inverse = bigint_mod_inverse(jac.z, p)
    when inverse is {
        Result.ok(value: z_inv) => {
            let z_inv2 = elliptic_mulmod(z_inv, z_inv, p)
            let z_inv3 = elliptic_mulmod(z_inv2, z_inv, p)
            return EllipticPoint(x: elliptic_mulmod(jac.x, z_inv2, p), y: elliptic_mulmod(jac.y, z_inv3, p), infinity: false)
        }
        Result.error(problem: e) => {
            return EllipticPoint(x: bigint_from_integer(0), y: bigint_from_integer(0), infinity: true)
        }
    }
}

function elliptic_jac_double(point: EllipticJacPoint, p: BigInt) -> EllipticJacPoint {
    if point.infinity or bigint_is_zero(point.y) then {
        return elliptic_jac_infinity()
    }
    let z2 = elliptic_mulmod(point.z, point.z, p)
    let x_minus_z2 = elliptic_mod(bigint_sub(point.x, z2), p)
    let x_plus_z2 = elliptic_mod(bigint_add(point.x, z2), p)
    let m = elliptic_mulmod(bigint_from_integer(3), elliptic_mulmod(x_minus_z2, x_plus_z2, p), p)
    let y2 = elliptic_mulmod(point.y, point.y, p)
    let four_xy2 = elliptic_mulmod(bigint_from_integer(4), elliptic_mulmod(point.x, y2, p), p)
    let m2 = elliptic_mulmod(m, m, p)
    let two_s = elliptic_mulmod(bigint_from_integer(2), four_xy2, p)
    let x3 = elliptic_mod(bigint_sub(m2, two_s), p)
    let y4 = elliptic_mulmod(y2, y2, p)
    let eight_y4 = elliptic_mulmod(bigint_from_integer(8), y4, p)
    let s_minus_x3 = elliptic_mod(bigint_sub(four_xy2, x3), p)
    let y3 = elliptic_mod(bigint_sub(elliptic_mulmod(m, s_minus_x3, p), eight_y4), p)
    let z3 = elliptic_mulmod(bigint_from_integer(2), elliptic_mulmod(point.y, point.z, p), p)
    return EllipticJacPoint(x: x3, y: y3, z: z3, infinity: false)
}

function elliptic_jac_add(first: EllipticJacPoint, second: EllipticJacPoint, p: BigInt) -> EllipticJacPoint {
    if first.infinity then {
        return second
    }
    if second.infinity then {
        return first
    }
    let z1z1 = elliptic_mulmod(first.z, first.z, p)
    let z2z2 = elliptic_mulmod(second.z, second.z, p)
    let u1 = elliptic_mulmod(first.x, z2z2, p)
    let u2 = elliptic_mulmod(second.x, z1z1, p)
    let z2_cubed = elliptic_mulmod(z2z2, second.z, p)
    let z1_cubed = elliptic_mulmod(z1z1, first.z, p)
    let s1 = elliptic_mulmod(first.y, z2_cubed, p)
    let s2 = elliptic_mulmod(second.y, z1_cubed, p)
    let h = elliptic_mod(bigint_sub(u2, u1), p)
    let r = elliptic_mod(bigint_sub(s2, s1), p)
    if bigint_is_zero(h) then {
        if bigint_is_zero(r) then {
            return elliptic_jac_double(first, p)
        }
        return elliptic_jac_infinity()
    }
    let hh = elliptic_mulmod(h, h, p)
    let hhh = elliptic_mulmod(h, hh, p)
    let v = elliptic_mulmod(u1, hh, p)
    let r2 = elliptic_mulmod(r, r, p)
    let two_v = elliptic_mulmod(bigint_from_integer(2), v, p)
    let x3 = elliptic_mod(bigint_sub(bigint_sub(r2, hhh), two_v), p)
    let v_minus_x3 = elliptic_mod(bigint_sub(v, x3), p)
    let y3 = elliptic_mod(bigint_sub(elliptic_mulmod(r, v_minus_x3, p), elliptic_mulmod(s1, hhh, p)), p)
    let z3 = elliptic_mulmod(h, elliptic_mulmod(first.z, second.z, p), p)
    return EllipticJacPoint(x: x3, y: y3, z: z3, infinity: false)
}

function elliptic_add(curve: EllipticCurveParams, first: EllipticPoint, second: EllipticPoint) -> EllipticPoint {
    let result = elliptic_jac_add(elliptic_jac_from_affine(first), elliptic_jac_from_affine(second), curve.p)
    return elliptic_jac_to_affine(result, curve.p)
}

function elliptic_double(curve: EllipticCurveParams, point: EllipticPoint) -> EllipticPoint {
    let result = elliptic_jac_double(elliptic_jac_from_affine(point), curve.p)
    return elliptic_jac_to_affine(result, curve.p)
}

function elliptic_scalar_mult(curve: EllipticCurveParams, scalar: BigInt, point: EllipticPoint) -> EllipticPoint {
    if point.infinity or bigint_is_zero(scalar) or bigint_is_negative(scalar) then {
        return EllipticPoint(x: bigint_from_integer(0), y: bigint_from_integer(0), infinity: true)
    }
    let p = curve.p
    let base = elliptic_jac_from_affine(point)
    let mutable result = elliptic_jac_infinity()
    let scalar_bytes = bigint_bytes(scalar)
    let count = bytes.length(scalar_bytes)
    let mutable index = 0
    while index < count {
        let byte_value = _runtime_bytes_get(scalar_bytes, index) & 255
        let mutable bit = 7
        while bit >= 0 {
            result = elliptic_jac_double(result, p)
            if ((byte_value >> bit) & 1) != 0 then {
                result = elliptic_jac_add(result, base, p)
            }
            bit -= 1
        }
        index += 1
    }
    return elliptic_jac_to_affine(result, p)
}

function elliptic_scalar_base_mult(curve: EllipticCurveParams, scalar: BigInt) -> EllipticPoint {
    return elliptic_scalar_mult(curve, scalar, elliptic_point(curve.gx, curve.gy))
}

function elliptic_is_identity(curve: EllipticCurveParams, point: EllipticPoint) -> boolean {
    return point.infinity
}

function elliptic_marshal(curve: EllipticCurveParams, point: EllipticPoint) -> Bytes {
    let field_length = (curve.bits + 7) / 8
    let out = bytes.new(1 + 2 * field_length)
    bytes.append(out, 4)
    bytes.append_bytes(out, elliptic_to_bytes_be(point.x, field_length))
    bytes.append_bytes(out, elliptic_to_bytes_be(point.y, field_length))
    return out
}

function elliptic_marshal_compressed(curve: EllipticCurveParams, point: EllipticPoint) -> Bytes {
    let field_length = (curve.bits + 7) / 8
    let out = bytes.new(1 + field_length)
    if bigint_is_odd(point.y) then {
        bytes.append(out, 3)
    } else {
        bytes.append(out, 2)
    }
    bytes.append_bytes(out, elliptic_to_bytes_be(point.x, field_length))
    return out
}

function elliptic_unmarshal(curve: EllipticCurveParams, data: Bytes) -> Result<EllipticPoint, Error> {
    let field_length = (curve.bits + 7) / 8
    if bytes.length(data) != 1 + 2 * field_length then {
        return Result.error(problem: elliptic_error("elliptic: invalid uncompressed point length"))
    }
    if (_runtime_bytes_get(data, 0) & 255) != 4 then {
        return Result.error(problem: elliptic_error("elliptic: invalid point prefix"))
    }
    let x = elliptic_to_big_be(data, 1, field_length)
    let y = elliptic_to_big_be(data, 1 + field_length, field_length)
    if bigint_compare(x, curve.p) >= 0 or bigint_compare(y, curve.p) >= 0 then {
        return Result.error(problem: elliptic_error("elliptic: point coordinate out of range"))
    }
    let point = elliptic_point(x, y)
    if not elliptic_is_on_curve(curve, point) then {
        return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
    }
    return Result.ok(value: point)
}

function elliptic_generate_key(curve: EllipticCurveParams) -> Result<(BigInt, EllipticPoint), Error> {
    let field_length = (curve.bits + 7) / 8
    let random = crypto.random_bytes(field_length)
    when random is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let raw = elliptic_to_big_be(data, 0, field_length)
            let candidate = bigint_mod(raw, curve.n)
            if bigint_is_zero(candidate) then {
                return Result.error(problem: elliptic_error("elliptic: random scalar out of range"))
            }
            return Result.ok(value: (candidate, elliptic_scalar_base_mult(curve, candidate)))
        }
    }
    return Result.error(problem: elliptic_error("elliptic: key generation failed"))
}

function elliptic_sqrt_mod(value: BigInt, p: BigInt) -> Result<BigInt, Error> {
    let zero = bigint_from_integer(0)
    let one = bigint_from_integer(1)
    let three = bigint_from_integer(3)
    let four = bigint_from_integer(4)
    let v = elliptic_mod(value, p)
    if bigint_is_zero(v) then {
        return Result.ok(value: zero)
    }
    if bigint_compare(bigint_mod(p, four), three) == 0 then {
        let exponent = bigint_div(bigint_add(p, one), four)
        let root = bigint_pow_mod(v, exponent, p)
        if bigint_compare(elliptic_mulmod(root, root, p), v) == 0 then {
            return Result.ok(value: root)
        }
        return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
    }
    let p_minus_one = bigint_sub(p, one)
    let s = bigint_trailing_zero_bits(p_minus_one)
    let q = bigint_shift_right(p_minus_one, s)
    let half_exp = bigint_shift_right(p_minus_one, 1)
    let mutable z = bigint_from_integer(2)
    let mutable found = false
    while not found {
        let legendre = bigint_pow_mod(z, half_exp, p)
        if bigint_compare(legendre, p_minus_one) == 0 then {
            found = true
        } else {
            z = bigint_add(z, one)
        }
    }
    let mutable m = s
    let mutable c = bigint_pow_mod(z, q, p)
    let mutable t = bigint_pow_mod(v, q, p)
    let mutable r = bigint_pow_mod(v, bigint_shift_right(bigint_add(q, one), 1), p)
    let mutable guard = 0
    while bigint_compare(t, one) != 0 and guard < 512 {
        let mutable i = 1
        let mutable t2 = elliptic_mulmod(t, t, p)
        while bigint_compare(t2, one) != 0 and i < m {
            t2 = elliptic_mulmod(t2, t2, p)
            i += 1
        }
        if i >= m then {
            return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
        }
        let mutable b = c
        let mutable k = 0
        while k < m - i - 1 {
            b = elliptic_mulmod(b, b, p)
            k += 1
        }
        r = elliptic_mulmod(r, b, p)
        let b2 = elliptic_mulmod(b, b, p)
        t = elliptic_mulmod(t, b2, p)
        c = b2
        m = i
        guard += 1
    }
    if bigint_compare(t, one) != 0 or bigint_compare(elliptic_mulmod(r, r, p), v) != 0 then {
        return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
    }
    return Result.ok(value: r)
}

function elliptic_unmarshal_compressed(curve: EllipticCurveParams, data: Bytes) -> Result<EllipticPoint, Error> {
    let field_length = (curve.bits + 7) / 8
    if bytes.length(data) != 1 + field_length then {
        return Result.error(problem: elliptic_error("elliptic: invalid compressed point length"))
    }
    let prefix = _runtime_bytes_get(data, 0) & 255
    if prefix != 2 and prefix != 3 then {
        return Result.error(problem: elliptic_error("elliptic: invalid point prefix"))
    }
    let x = elliptic_to_big_be(data, 1, field_length)
    if bigint_compare(x, curve.p) >= 0 then {
        return Result.error(problem: elliptic_error("elliptic: point coordinate out of range"))
    }
    let x2 = elliptic_mulmod(x, x, curve.p)
    let x3 = elliptic_mulmod(x2, x, curve.p)
    let three_x = elliptic_mulmod(bigint_from_integer(3), x, curve.p)
    let rhs = elliptic_mod(bigint_sub(bigint_add(x3, curve.b), three_x), curve.p)
    let root_result = elliptic_sqrt_mod(rhs, curve.p)
    when root_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let mutable y = root
            let want_odd = prefix == 3
            if bigint_is_zero(y) then {
                if want_odd then {
                    return Result.error(problem: elliptic_error("elliptic: invalid compressed point"))
                }
            } else if bigint_is_odd(y) != want_odd then {
                y = bigint_sub(curve.p, y)
            }
            let point = elliptic_point(x, y)
            if not elliptic_is_on_curve(curve, point) then {
                return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
            }
            return Result.ok(value: point)
        }
    }
    return Result.error(problem: elliptic_error("elliptic: point is not on the curve"))
}
