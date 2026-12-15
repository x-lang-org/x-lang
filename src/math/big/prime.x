// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/big/prime.x
module big

import math.rand

// Int.probably_prime reports whether x is probably prime,
// applying the Miller-Rabin test with n pseudorandomly chosen bases
// as well as a Baillie-PSW test.
// If x is prime, ProbablyPrime returns true.
// If x is chosen randomly and not prime, ProbablyPrime probably returns false.
// The probability of returning true for a randomly chosen non-prime is at most ¼ⁿ.
// ProbablyPrime is 100% accurate for inputs less than 2⁶⁴.
// See Menezes et al., Handbook of Applied Cryptography, 1997, pp. 145-149,
// and FIPS 186-4 Appendix F for further discussion of the error probabilities.
// ProbablyPrime is not suitable for judging primes that an adversary may
// have crafted to fool the test.
// As of Go 1.8, ProbablyPrime(0) is allowed and applies only a Baillie-PSW test.
// Before Go 1.8, ProbablyPrime applied only the Miller-Rabin tests, and ProbablyPrime(0) panicked.
export function (x: &Int).probably_prime(n: integer) -> boolean {
    if n < 0 {
        panic("negative n for ProbablyPrime")
    }
    if x.neg_field or x.abs_field.length() == 0 {
        return false
    }
    // PRIME_BIT_MASK records the primes < 64.
    const PRIME_BIT_MASK: uint64 = (1 << 2) | (1 << 3) | (1 << 5) | (1 << 7) | (1 << 11) | (1 << 13) | (1 << 17) | (1 << 19) | (1 << 23) | (1 << 29) | (1 << 31) | (1 << 37) | (1 << 41) | (1 << 43) | (1 << 47) | (1 << 53) | (1 << 59) | (1 << 61)
    let w = x.abs_field[0]
    if x.abs_field.length() == 1 and w < 64 {
        return PRIME_BIT_MASK & (1 << w) != 0
    }
    if w & 1 == 0 {
        return false
    }
    const PRIMES_A = 3 * 5 * 7 * 11 * 13 * 17 * 19 * 23 * 37
    const PRIMES_B = 29 * 31 * 41 * 43 * 47 * 53
    let mutable r_a: uint32 = 0
    let mutable r_b: uint32 = 0
    when W is {
        32 => {
            r_a = x.abs_field.mod_w(PRIMES_A) as uint32
            r_b = x.abs_field.mod_w(PRIMES_B) as uint32
        }
        64 => {
            let r = x.abs_field.mod_w((PRIMES_A * PRIMES_B) & M)
            r_a = (r % PRIMES_A) as uint32
            r_b = (r % PRIMES_B) as uint32
        }
        _ => {
            panic("math/big: invalid word size")
        }
    }
    if r_a % 3 == 0 or r_a % 5 == 0 or r_a % 7 == 0 or r_a % 11 == 0 or r_a % 13 == 0 or r_a % 17 == 0 or r_a % 19 == 0 or r_a % 23 == 0 or r_a % 37 == 0 or r_b % 29 == 0 or r_b % 31 == 0 or r_b % 41 == 0 or r_b % 43 == 0 or r_b % 47 == 0 or r_b % 53 == 0 {
        return false
    }
    let mutable stk = get_stack()
    defer stk.free()
    return x.abs_field.probably_prime_miller_rabin(stk, n + 1, true) and x.abs_field.probably_prime_lucas(stk)
}

// Nat.probably_prime_miller_rabin reports whether n passes reps rounds of the
// Miller-Rabin primality test, using pseudo-randomly chosen bases.
// If force2 is true, one of the rounds is forced to use base 2.
// See Handbook of Applied Cryptography, p. 139, Algorithm 4.24.
// The number n is known to be non-zero.
function (n: Nat).probably_prime_miller_rabin(stk: &Stack, reps: integer, force2: boolean) -> boolean {
    let nm1 = (nil as Nat).sub(n, nat_one)
    let k = nm1.trailing_zero_bits()
    let q = (nil as Nat).rsh(nm1, k)
    let nm3 = (nil as Nat).sub(nm1, nat_two)
    let rand = rand::new(rand::new_source(n[0] as int64))
    let mutable x: Nat = nil
    let mutable y: Nat = nil
    let mutable quotient: Nat = nil
    let nm3_len = nm3.bit_len()
    label 'next_random:
    let mutable i = 0
    while i < reps {
        if i == reps - 1 and force2 {
            x = x.set(nat_two)
        } else {
            x = x.random(rand, nm3, nm3_len)
            x = x.add(x, nat_two)
        }
        y = y.exp_nn(stk, x, q, n, false)
        if y.cmp(nat_one) == 0 or y.cmp(nm1) == 0 {
            i += 1
            continue
        }
        {
            let mutable j = 1 as uint
            while j < k {
                y = y.sqr(stk, y)
                (quotient, y) = quotient.div(stk, y, y, n)
                if y.cmp(nm1) == 0 {
                    i += 1
                    continue 'next_random
                }
                if y.cmp(nat_one) == 0 {
                    return false
                }
                j += 1
            }
        }
        return false
        i += 1
    }
    return true
}

// Nat.probably_prime_lucas reports whether n passes the "almost extra strong" Lucas probable prime test,
// using Baillie-OEIS parameter selection. This corresponds to "AESLPSP" on Jacobsen's tables (link below).
// The combination of this test and a Miller-Rabin/Fermat test with base 2 gives a Baillie-PSW test.
// References:
// Baillie and Wagstaff, "Lucas Pseudoprimes", Mathematics of Computation 35(152),
// October 1980, pp. 1391-1417, especially page 1401.
// https://www.ams.org/journals/mcom/1980-35-152/S0025-5718-1980-0583518-6/S0025-5718-1980-0583518-6.pdf
// Grantham, "Frobenius Pseudoprimes", Mathematics of Computation 70(234),
// March 2000, pp. 873-891.
// https://www.ams.org/journals/mcom/2001-70-234/S0025-5718-00-01197-2/S0025-5718-00-01197-2.pdf
// Baillie, "Extra strong Lucas pseudoprimes", OEIS A217719, https://oeis.org/A217719.
// Jacobsen, "Pseudoprime Statistics, Tables, and Data", http://ntheory.org/pseudoprimes.html.
// Nicely, "The Baillie-PSW Primality Test", https://web.archive.org/web/20191121062007/http://www.trnicely.net/misc/bpsw.html.
// (Note that Nicely's definition of the "extra strong" test gives the wrong Jacobi condition,
// as pointed out by Jacobsen.)
// Crandall and Pomerance, Prime Numbers: A Computational Perspective, 2nd ed.
// Springer, 2005.
function (n: Nat).probably_prime_lucas(stk: &Stack) -> boolean {
    if n.length() == 0 or n.cmp(nat_one) == 0 {
        return false
    }
    if n[0] & 1 == 0 {
        return n.cmp(nat_two) == 0
    }
    let mutable p = 3 as Word
    let mutable d = Nat { 1 }
    let mutable t1 = nil as Nat
    let int_d = &Int { abs_field: d }
    let mutable int_n = &Int { abs_field: n }
    loop {
        if p > 10000 {
            panic("math/big: internal error: cannot find (D/n) = -1 for " + int_n.string())
        }
        d[0] = p * p - 4
        let j = jacobi(int_d, int_n)
        if j == -1 {
            break
        }
        if j == 0 {
            return n.length() == 1 and n[0] == p + 2
        }
        if p == 40 {
            t1 = t1.sqrt(stk, n)
            t1 = t1.sqr(stk, t1)
            if t1.cmp(n) == 0 {
                return false
            }
        }
        p += 1
    }
    let mutable s = (nil as Nat).add(n, nat_one)
    let r = s.trailing_zero_bits() as integer
    s = s.rsh(s, r as uint)
    let nm2 = (nil as Nat).sub(n, nat_two)
    let nat_p = (nil as Nat).set_word(p)
    let mutable vk = (nil as Nat).set_word(2)
    let mutable vk1 = (nil as Nat).set_word(p)
    let mutable t2 = nil as Nat
    {
        let mutable i = s.bit_len() as integer
        while i >= 0 {
            if s.bit(i as uint) != 0 {
                t1 = t1.mul_inner(stk, vk, vk1)
                t1 = t1.add(t1, n)
                t1 = t1.sub(t1, nat_p)
                (t2, vk) = t2.div(stk, vk, t1, n)
                t1 = t1.sqr(stk, vk1)
                t1 = t1.add(t1, nm2)
                (t2, vk1) = t2.div(stk, vk1, t1, n)
            } else {
                t1 = t1.mul_inner(stk, vk, vk1)
                t1 = t1.add(t1, n)
                t1 = t1.sub(t1, nat_p)
                (t2, vk1) = t2.div(stk, vk1, t1, n)
                t1 = t1.sqr(stk, vk)
                t1 = t1.add(t1, nm2)
                (t2, vk) = t2.div(stk, vk, t1, n)
            }
            i -= 1
        }
    }
    if vk.cmp(nat_two) == 0 or vk.cmp(nm2) == 0 {
        let mutable t1 = t1.mul_inner(stk, vk, nat_p)
        let mutable t2 = t2.lsh(vk1, 1)
        if t1.cmp(t2) < 0 {
            (t1, t2) = (t2, t1)
        }
        t1 = t1.sub(t1, t2)
        let mutable t3 = vk1
        vk1 = nil
        _ = vk1
        (t2, t3) = t2.div(stk, t3, t1, n)
        if t3.length() == 0 {
            return true
        }
    }
    {
        let mutable t = 0
        while t < r - 1 {
            if vk.length() == 0 {
                return true
            }
            if vk.length() == 1 and vk[0] == 2 {
                return false
            }
            t1 = t1.sqr(stk, vk)
            t1 = t1.sub(t1, nat_two)
            (t2, vk) = t2.div(stk, vk, t1, n)
            t += 1
        }
    }
    return false
}
