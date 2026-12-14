// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/keygen.go
module rsa

import crypto.internal.fips140
import crypto.internal.fips140.bigmod
import crypto.internal.fips140.drbg
import errors
import io

// generate_key generates a new RSA key pair of the given bit size.
// bits must be at least 32.
// It follows the process described at c2sp.org/det-keygen, which is compliant
// with FIPS 186-5, Appendix A.1, IFC Key Pair Generation and FIPS 186-5,
// Appendix A.1.3, Generation of Random Primes that are Probably Prime.
// The prime candidates are drawn from rand, which in production will be the
// global DRBG, while in tests can be an HMAC_DRBG as specified in
// c2sp.org/det-keygen, to allow using its tests vectors.
export function generate_key(rand: io::Reader, bits: integer) -> (&PrivateKey, Error) {
    if bits < 32 {
        return (nil, errors::new("rsa: key too small"))
    }
    fips_self_test()
    fips140::record_approved()
    if bits < 2048 or bits % 2 == 1 {
        fips140::record_non_approved()
    }
    loop {
        let (p, mutable err) = random_prime(rand, (bits + 1) / 2)
        if err != nil {
            return (nil, err)
        }
        let mutable q: [byte] = nil
        (q, err) = random_prime(rand, bits / 2)
        if err != nil {
            return (nil, err)
        }
        let mutable p_1: &bigmod::Modulus = nil
        (p, err) = bigmod::new_modulus(p)
        if err != nil {
            return (nil, err)
        }
        let mutable q_1: &bigmod::Modulus = nil
        (q, err) = bigmod::new_modulus(q)
        if err != nil {
            return (nil, err)
        }
        if q_1.nat().expand_for(p_1).equal(p_1.nat()) == 1 {
            return (nil, errors::new("rsa: generated p == q, random source is broken"))
        }
        let mutable n: &bigmod::Modulus = nil
        (n, err) = bigmod::new_modulus_product(p, q)
        if err != nil {
            return (nil, err)
        }
        if n.bit_len() != bits {
            return (nil, errors::new("rsa: internal error: modulus size incorrect"))
        }
        let mutable λ: &bigmod::Modulus = nil
        (λ, err) = totient(p_1, q_1)
        if err == err_divisor_too_large {
            continue
        }
        if err != nil {
            return (nil, err)
        }
        let mutable e = bigmod::new_nat().set_uint(65537)
        let (d, ok) = bigmod::new_nat().inverse_var_time(e, λ)
        if not ok {
            continue
        }
        if e.expand_for(λ).mul(d, λ).is_one() == 0 {
            return (nil, errors::new("rsa: internal error: e*d != 1 mod λ(N)"))
        }
        let mutable k: &PrivateKey = nil
        (k, err) = new_private_key_inner(n, 65537, d, p_1, q_1)
        if err != nil {
            return (nil, err)
        }
        if k.fips_approved {
            fips140::pct("RSA sign and verify PCT", function() -> Error {
                let hash: [byte] = [
                    0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f,
                    0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e,
                    0x1f, 0x20
                ]
                let (sig, err) = sign_pkcs1v15_inner(k, "SHA-256", hash)
                if err != nil {
                    return err
                }
                return verify_pkcs1v15_inner(k.public_key(), "SHA-256", hash, sig)
            })
        }
        return (k, nil)
    }
}

// err_divisor_too_large is returned by `totient` when gcd(p-1, q-1) is too large.
let err_divisor_too_large = errors::new("divisor too large")

// totient computes the Carmichael totient function λ(N) = lcm(p-1, q-1).
// p and q must be primes congruent to 7 mod 8, so that p-1 and q-1 are both
// even but not divisible by 4.
// totient returns errDivisorTooLarge if GCD(p-1, q-1) is larger than 2³²-1.
function totient(mutable p: &bigmod::Modulus, mutable q: &bigmod::Modulus) -> (&bigmod::Modulus, Error) {
    let mutable a = p.nat().sub_one(p)
    let mutable b = q.nat().sub_one(q)
    if a.is_odd() == 1 or b.is_odd() == 1 {
        return (nil, errors::new("rsa: internal error: p and q must be 7 mod 8"))
    }
    b = b.shift_right_by_one()
    if b.is_odd() == 0 {
        return (nil, errors::new("rsa: internal error: p and q must be 7 mod 8"))
    }
    let (mutable gcd, err) = bigmod::new_nat().gcd_var_time(a, b)
    if err != nil {
        return (nil, err)
    }
    if gcd.is_odd() == 0 {
        return (nil, errors::new("rsa: internal error: gcd(a, b) is even"))
    }
    if gcd.bit_len_var_time() + 1 > 32 {
        return (nil, err_divisor_too_large)
    }
    if gcd.is_zero() == 1 or gcd.bits()[0] == 0 {
        return (nil, errors::new("rsa: internal error: gcd(a, b) is zero"))
    }
    {
        let rem = b.div_short_var_time(gcd.bits()[0])
        if rem != 0 {
            return (nil, errors::new("rsa: internal error: b is not divisible by gcd(a, b)"))
        }
    }
    return bigmod::new_modulus_product(a.bytes(p), b.bytes(q))
}

// random_prime returns a random prime number of the given bit size following
// the process in FIPS 186-5, Appendix A.1.3.
function random_prime(rand: io::Reader, bits: integer) -> ([byte], Error) {
    if bits < 16 {
        return (nil, errors::new("rsa: prime size must be at least 16 bits"))
    }
    let mutable b = ([byte])::with_length((bits + 7) / 8)
    loop {
        {
            let err = drbg::read_with_reader(rand, b)
            if err != nil {
                return (nil, err)
            }
        }
        let excess = b.length() * 8 - bits
        b[0] &= 0b1111_1111 >> excess
        if excess < 7 {
            b[0] |= 0b1100_0000 >> excess
        } else {
            b[0] |= 0b0000_0001
            b[1] |= 0b1000_0000
        }
        b[b.length() - 1] |= 0b0000_0111
        if is_prime(b) {
            return (b, nil)
        }
    }
}

// is_prime runs the Miller-Rabin Probabilistic Primality Test from
// FIPS 186-5, Appendix B.3.1.
// w must be a random integer equal to 3 mod 4 in big-endian order.
// isPrime might return false positives for adversarially chosen values.
// isPrime is not constant-time.
function is_prime(w: [byte]) -> boolean {
    let (mutable mr, err) = miller_rabin_setup(w)
    if err != nil {
        return false
    }
    {
        let mutable i = 0
        while i < primes.length() {
            let p1 = primes[i]
            let p2 = primes[i + 1]
            let p3 = primes[i + 2]
            let r = mr.w.nat().div_short_var_time(p1 * p2 * p3)
            if r % p1 == 0 or r % p2 == 0 or r % p3 == 0 {
                return false
            }
            i += 3
        }
    }
    let bits = mr.w.bit_len()
    let mutable iterations: integer = 0
    when {
        bits >= 3747 => {
            iterations = 3
        }
        bits >= 1345 => {
            iterations = 4
        }
        bits >= 476 => {
            iterations = 5
        }
        bits >= 400 => {
            iterations = 6
        }
        bits >= 347 => {
            iterations = 7
        }
        bits >= 308 => {
            iterations = 8
        }
        bits >= 55 => {
            iterations = 27
        }
        _ => {
            iterations = 34
        }
    }
    let mutable b = ([byte])::with_length((bits + 7) / 8)
    loop {
        drbg::read(b)
        let excess = b.length() * 8 - bits
        b[0] &= 0b1111_1111 >> excess
        let (result, err) = miller_rabin_iteration(mr, b)
        if err != nil {
            continue
        }
        if result == MILLER_RABIN_COMPOSITE {
            return false
        }
        iterations -= 1
        if iterations == 0 {
            return true
        }
    }
}

// primes are the first prime numbers (except 2), such that the product of any
// three primes fits in a uint32.
// More primes cause fewer Miller-Rabin tests of composites (nothing can help
// with the final test on the actual prime) but have diminishing returns: these
// 255 primes catch 84.9% of composites, the next 255 would catch 1.5% more.
// Adding primes can still be marginally useful since they only compete with the
// (much more expensive) first Miller-Rabin round for candidates that were not
// rejected by the previous primes.
let primes: [uint] = [
    3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89,
    97, 101, 103, 107, 109, 113, 127, 131, 137, 139, 149, 151, 157, 163, 167, 173, 179, 181,
    191, 193, 197, 199, 211, 223, 227, 229, 233, 239, 241, 251, 257, 263, 269, 271, 277, 281,
    283, 293, 307, 311, 313, 317, 331, 337, 347, 349, 353, 359, 367, 373, 379, 383, 389, 397,
    401, 409, 419, 421, 431, 433, 439, 443, 449, 457, 461, 463, 467, 479, 487, 491, 499, 503,
    509, 521, 523, 541, 547, 557, 563, 569, 571, 577, 587, 593, 599, 601, 607, 613, 617, 619,
    631, 641, 643, 647, 653, 659, 661, 673, 677, 683, 691, 701, 709, 719, 727, 733, 739, 743,
    751, 757, 761, 769, 773, 787, 797, 809, 811, 821, 823, 827, 829, 839, 853, 857, 859, 863,
    877, 881, 883, 887, 907, 911, 919, 929, 937, 941, 947, 953, 967, 971, 977, 983, 991, 997,
    1009, 1013, 1019, 1021, 1031, 1033, 1039, 1049, 1051, 1061, 1063, 1069, 1087, 1091, 1093,
    1097, 1103, 1109, 1117, 1123, 1129, 1151, 1153, 1163, 1171, 1181, 1187, 1193, 1201, 1213,
    1217, 1223, 1229, 1231, 1237, 1249, 1259, 1277, 1279, 1283, 1289, 1291, 1297, 1301, 1303,
    1307, 1319, 1321, 1327, 1361, 1367, 1373, 1381, 1399, 1409, 1423, 1427, 1429, 1433, 1439,
    1447, 1451, 1453, 1459, 1471, 1481, 1483, 1487, 1489, 1493, 1499, 1511, 1523, 1531, 1543,
    1549, 1553, 1559, 1567, 1571, 1579, 1583, 1597, 1601, 1607, 1609, 1613, 1619
]

struct MillerRabin {
    w: &bigmod::Modulus,
    m: [byte],
}

// miller_rabin_setup prepares state that's reused across multiple iterations of
// the Miller-Rabin test.
// w must be a random integer equal to 3 mod 4 in big-endian order.
function miller_rabin_setup(w: [byte]) -> (&MillerRabin, Error) {
    let mutable mr = &MillerRabin {}
    if w.length() == 0 or w[w.length() - 1] & 0b11 != 0b11 {
        return (nil, errors::new("candidate is not 3 mod 4"))
    }
    let (wm, err) = bigmod::new_modulus(w)
    if err != nil {
        return (nil, err)
    }
    mr.w = wm
    let mutable m = mr.w.nat().sub_one(mr.w).shift_right_by_one()
    mr.m = m.bytes(mr.w)
    while mr.m[0] == 0 {
        mr.m = mr.m[1..]
    }
    return (mr, nil)
}

const MILLER_RABIN_COMPOSITE = false

const MILLER_RABIN_POSSIBLYPRIME = true

function miller_rabin_iteration(mutable mr: &MillerRabin, bb: [byte]) -> (boolean, Error) {
    if bb.length() != (mr.w.bit_len() + 7) / 8 {
        return (false, errors::new("incorrect length"))
    }
    let mutable b = bigmod::new_nat()
    {
        let (_, err) = b.set_bytes(bb, mr.w)
        if err != nil {
            return (false, err)
        }
    }
    if b.is_zero() == 1 or b.is_one() == 1 or b.is_minus_one(mr.w) == 1 {
        return (false, errors::new("out-of-range candidate"))
    }
    let mutable z = bigmod::new_nat().exp(b, mr.m, mr.w)
    if z.is_one() == 1 or z.is_minus_one(mr.w) == 1 {
        return (MILLER_RABIN_POSSIBLYPRIME, nil)
    }
    return (MILLER_RABIN_COMPOSITE, nil)
}
