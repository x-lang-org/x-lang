// X standard library: X25519 Diffie-Hellman key agreement (RFC 7748)
// (module x25519)
//
// Field arithmetic over GF(2^255 - 19) uses 16 little-endian 16-bit limbs.
// The Montgomery ladder follows RFC 7748 section 5.  Verified against the RFC
// 7748 test vectors.

module x25519

import bytes
import errors

constant X25519_KEY_SIZE = 32
constant X25519_POINT_SIZE = 32

function x25519_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

// ---- field operations: 16 limbs of 16 bits, value always reduced < p ----

function x25519_fe_p() -> [integer] {
    let mutable out: [integer] = []
    out.push(65517)
    let mutable i = 1
    while i < 15 {
        out.push(65535)
        i += 1
    }
    out.push(32767)
    return out
}

function x25519_fe_zero() -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        out.push(0)
        i += 1
    }
    return out
}

function x25519_fe_one() -> [integer] {
    let mutable out = x25519_fe_zero()
    out[0] = 1
    return out
}

function x25519_fe_normalize(mutable r: [integer]) -> [integer] {
    let mutable pass = 0
    while pass < 4 {
        let mutable i = 0
        while i < 16 {
            let carry = r[i] >> 16
            r[i] = r[i] & 65535
            if i + 1 < 16 then {
                r[i + 1] = r[i + 1] + carry
            } else {
                r[0] = r[0] + carry * 38
            }
            i += 1
        }
        pass += 1
    }
    let p = x25519_fe_p()
    let mutable again = true
    while again {
        let mutable ge = true
        let mutable i = 15
        while i >= 0 {
            if r[i] > p[i] then {
                i = -1
            } else {
                if r[i] < p[i] then {
                    ge = false
                    i = -1
                } else {
                    i -= 1
                }
            }
        }
        if ge then {
            let mutable borrow = 0
            i = 0
            while i < 16 {
                let mutable v = r[i] - p[i] - borrow
                if v < 0 then {
                    v += 65536
                    borrow = 1
                } else {
                    borrow = 0
                }
                r[i] = v
                i += 1
            }
        } else {
            again = false
        }
    }
    return r
}

function x25519_fe_from_le(data: Bytes, offset: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        let lo = _runtime_bytes_get(data, offset + i * 2) & 255
        let hi = _runtime_bytes_get(data, offset + i * 2 + 1) & 255
        out.push(lo | (hi << 8))
        i += 1
    }
    return out
}

function x25519_fe_to_le(a: [integer]) -> Bytes {
    let out = bytes.new(32)
    let mutable i = 0
    while i < 16 {
        bytes.append(out, a[i] & 255)
        bytes.append(out, (a[i] >> 8) & 255)
        i += 1
    }
    return out
}

function x25519_fe_add(a: [integer], b: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        out.push(a[i] + b[i])
        i += 1
    }
    return x25519_fe_normalize(out)
}

function x25519_fe_neg(a: [integer]) -> [integer] {
    let p = x25519_fe_p()
    let mutable out: [integer] = []
    let mutable borrow = 0
    let mutable i = 0
    while i < 16 {
        let mutable v = p[i] - a[i] - borrow
        if v < 0 then {
            v += 65536
            borrow = 1
        } else {
            borrow = 0
        }
        out.push(v)
        i += 1
    }
    return x25519_fe_normalize(out)
}

function x25519_fe_sub(a: [integer], b: [integer]) -> [integer] {
    return x25519_fe_add(a, x25519_fe_neg(b))
}

function x25519_fe_mul(a: [integer], b: [integer]) -> [integer] {
    let mutable product: [integer] = []
    let mutable k = 0
    while k < 32 {
        product.push(0)
        k += 1
    }
    let mutable i = 0
    while i < 16 {
        let ai = a[i]
        let mutable j = 0
        while j < 16 {
            product[i + j] = product[i + j] + ai * b[j]
            j += 1
        }
        i += 1
    }
    let mutable index = 31
    while index >= 16 {
        let high = product[index]
        product[index] = 0
        product[index - 16] = product[index - 16] + high * 38
        index -= 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < 16 {
        out.push(product[i])
        i += 1
    }
    return x25519_fe_normalize(out)
}

function x25519_fe_sq(a: [integer]) -> [integer] {
    return x25519_fe_mul(a, a)
}

function x25519_fe_mul_small(a: [integer], c: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 16 {
        out.push(a[i] * c)
        i += 1
    }
    return x25519_fe_normalize(out)
}

// a^(p-2) mod p, where p-2 = 2^255 - 21 has all exponent bits set except
// bits 2 and 4.
function x25519_fe_inv(a: [integer]) -> [integer] {
    let mutable result = x25519_fe_one()
    let mutable i = 254
    while i >= 0 {
        result = x25519_fe_sq(result)
        if i != 2 and i != 4 then {
            result = x25519_fe_mul(result, a)
        }
        i -= 1
    }
    return result
}

function x25519_fe_is_zero(a: [integer]) -> boolean {
    let mutable nonzero = false
    let mutable i = 0
    while i < 16 {
        if a[i] != 0 then {
            nonzero = true
        }
        i += 1
    }
    return not nonzero
}

// ---- RFC 7748 X25519 ----

function x25519_clamp(scalar: Bytes) -> Bytes {
    let clamped = bytes.copy(scalar)
    bytes.set(clamped, 0, (_runtime_bytes_get(clamped, 0) & 255) & 248)
    bytes.set(clamped, 31, ((_runtime_bytes_get(clamped, 31) & 255) & 127) | 64)
    return clamped
}

function x25519_base_point() -> Bytes {
    let point = bytes.new(32)
    bytes.append(point, 9)
    let mutable i = 1
    while i < 32 {
        bytes.append(point, 0)
        i += 1
    }
    return point
}

function x25519_scalarmult(scalar: Bytes, point: Bytes) -> Result<Bytes, Error> {
    if bytes.length(scalar) != 32 then {
        return Result.error(problem: x25519_error("x25519: scalar must be 32 bytes"))
    }
    if bytes.length(point) != 32 then {
        return Result.error(problem: x25519_error("x25519: point must be 32 bytes"))
    }
    let clamped = x25519_clamp(scalar)
    let u_bytes = bytes.copy(point)
    bytes.set(u_bytes, 31, (_runtime_bytes_get(u_bytes, 31) & 255) & 127)
    let x1 = x25519_fe_normalize(x25519_fe_from_le(u_bytes, 0))
    let a24 = 121665
    let mutable x2 = x25519_fe_one()
    let mutable z2 = x25519_fe_zero()
    let mutable x3 = x1
    let mutable z3 = x25519_fe_one()
    let mutable swap = 0
    let mutable t = 254
    while t >= 0 {
        let bit = (_runtime_bytes_get(clamped, t / 8) >> (t % 8)) & 1
        swap = swap ^ bit
        if swap != 0 then {
            let tx = x2
            x2 = x3
            x3 = tx
            let tz = z2
            z2 = z3
            z3 = tz
        }
        swap = bit
        let a = x25519_fe_add(x2, z2)
        let aa = x25519_fe_sq(a)
        let b = x25519_fe_sub(x2, z2)
        let bb = x25519_fe_sq(b)
        let e = x25519_fe_sub(aa, bb)
        let c = x25519_fe_add(x3, z3)
        let d = x25519_fe_sub(x3, z3)
        let da = x25519_fe_mul(d, a)
        let cb = x25519_fe_mul(c, b)
        let sum = x25519_fe_add(da, cb)
        let diff = x25519_fe_sub(da, cb)
        x3 = x25519_fe_sq(sum)
        z3 = x25519_fe_mul(x1, x25519_fe_sq(diff))
        x2 = x25519_fe_mul(aa, bb)
        let inner = x25519_fe_add(aa, x25519_fe_mul_small(e, a24))
        z2 = x25519_fe_mul(e, inner)
        t -= 1
    }
    if swap != 0 then {
        let tx = x2
        x2 = x3
        x3 = tx
        let tz = z2
        z2 = z3
        z3 = tz
    }
    let result = x25519_fe_mul(x2, x25519_fe_inv(z2))
    let encoded = x25519_fe_to_le(result)
    let mutable all_zero = true
    let mutable i = 0
    while i < 32 {
        if (_runtime_bytes_get(encoded, i) & 255) != 0 then {
            all_zero = false
        }
        i += 1
    }
    if all_zero then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "x25519: low-order point produced all-zero shared secret"))
    }
    return Result.ok(value: encoded)
}

function x25519_scalarmult_base(scalar: Bytes) -> Result<Bytes, Error> {
    return x25519_scalarmult(scalar, x25519_base_point())
}

function x25519_public_key(scalar: Bytes) -> Result<Bytes, Error> {
    return x25519_scalarmult_base(scalar)
}

function x25519_shared_secret(scalar: Bytes, peer_public: Bytes) -> Result<Bytes, Error> {
    return x25519_scalarmult(scalar, peer_public)
}
