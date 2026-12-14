// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/bigmod/nat.go
module bigmod

import crypto.internal.fips140.check as _
import crypto.internal.fips140deps.byteorder
import errors
import math.bits
import unsafe as _

// W is the size in bits of our limbs.
const W = bits::UINT_SIZE

// S is the size in bytes of our limbs.
const S = W / 8

// Choice represents a constant-time boolean. The value of choice is always
// either 1 or 0. We use an int instead of bool in order to make decisions in
// constant time by turning it into a mask.
type Choice = uint

//go:linkname negate crypto/internal/fips140/bigmod.not
function negate(c: Choice) -> Choice {
    return 1 ^ c
}

const YES = 1 as Choice

const NO = 0 as Choice

//go:linkname ct_mask crypto/internal/fips140/bigmod.ctMask
// ct_mask is all 1s if on is yes, and all 0s otherwise.
function ct_mask(on: Choice) -> uint {
    return -(on as uint)
}

//go:linkname ct_eq crypto/internal/fips140/bigmod.ctEq
// ct_eq returns 1 if x == y, and 0 otherwise. The execution time of this
// function does not depend on its inputs.
function ct_eq(x: uint, y: uint) -> Choice {
    let (_, c1) = bits::sub(x, y, 0)
    let (_, c2) = bits::sub(y, x, 0)
    return negate((c1 | c2) as Choice)
}

// Nat represents an arbitrary natural number
// Each Nat has an announced length, which is the number of limbs it has stored.
// Operations on this number are allowed to leak this length, but will not leak
// any information about the values contained in those limbs.
export struct Nat {
    limbs: [uint],
}

// PREALLOC_TARGET is the size in bits of the numbers used to implement the most
// common and most performant RSA key size. It's also enough to cover some of
// the operations of key sizes up to 4096.
const PREALLOC_TARGET = 2048

const PREALLOC_LIMBS = (PREALLOC_TARGET + W - 1) / W

//go:linkname new_nat crypto/internal/fips140/bigmod.NewNat
// new_nat returns a new nat with a size of zero, just like new(Nat), but with
// the preallocated capacity to hold a number of up to preallocTarget bits.
// NewNat inlines, so the allocation can live on the stack.
export function new_nat() -> &Nat {
    let limbs = ([uint])::with_capacity(PREALLOC_LIMBS)
    return &Nat { limbs: limbs }
}

// Nat.expand expands x to n limbs, leaving its value unchanged.
function (mutable x: &Nat).expand(n: integer) -> &Nat {
    if x.limbs.length() > n {
        panic("bigmod: internal error: shrinking nat")
    }
    if x.limbs.capacity() < n {
        let new_limbs = ([uint])::with_length(n)
        new_limbs.copy_from(x.limbs)
        x.limbs = new_limbs
        return x
    }
    let extra_limbs = x.limbs[x.limbs.length()..<n]
    extra_limbs.clear()
    x.limbs = x.limbs[..<n]
    return x
}

// Nat.reset returns a zero nat of n limbs, reusing x's storage if n <= x.limbs.capacity().
function (mutable x: &Nat).reset(n: integer) -> &Nat {
    if x.limbs.capacity() < n {
        x.limbs = ([uint])::with_length(n)
        return x
    }
    x.limbs[..<max(n, x.limbs.length())].clear()
    x.limbs = x.limbs[..<n]
    return x
}

// Nat.reset_to_bytes assigns x = b, where b is a slice of big-endian bytes, resizing
// n to the appropriate size.
// The announced length of x is set based on the actual bit size of the input,
// ignoring leading zeroes.
function (mutable x: &Nat).reset_to_bytes(b: [byte]) -> &Nat {
    x.reset((b.length() + S - 1) / S)
    {
        let err = x.set_bytes_inner(b)
        if err != nil {
            panic("bigmod: internal error: bad arithmetic")
        }
    }
    return x.trim()
}

// Nat.trim reduces the size of x to match its value.
function (mutable x: &Nat).trim() -> &Nat {
    {
        let mutable i = x.limbs.length() - 1
        while i >= 0 {
            if x.limbs[i] != 0 {
                break
            }
            x.limbs = x.limbs[..<i]
            i -= 1
        }
    }
    return x
}

// Nat.set assigns x = y, optionally resizing x to the appropriate size.
function (mutable x: &Nat).set(y: &Nat) -> &Nat {
    x.reset(y.limbs.length())
    x.limbs.copy_from(y.limbs)
    return x
}

// Nat.bits returns x as a little-endian slice of uint. The length of the slice
// matches the announced length of x. The result and x share the same underlying
// array.
export function (x: &Nat).bits() -> [uint] {
    return x.limbs
}

// Nat.set_bits assigns x = y, where y is a slice of little-endian uint. x is resized
// to the length of y.
export function (mutable x: &Nat).set_bits(y: [uint]) -> &Nat {
    x.reset(y.length())
    x.limbs.copy_from(y)
    return x
}

// Nat.bytes returns x as a zero-extended big-endian byte slice. The size of the
// slice will match the size of m.
// x must have the same size as m and it must be less than or equal to m.
export function (x: &Nat).bytes(mutable m: &Modulus) -> [byte] {
    let mutable i = m.size()
    let mutable bytes = ([byte])::with_length(i)
    for limb in x.limbs {
        {
            let mutable j = 0
            while j < S {
                i -= 1
                if i < 0 {
                    if limb == 0 {
                        break
                    }
                    panic("bigmod: modulus is smaller than nat")
                }
                bytes[i] = limb as byte
                limb >>= 8
                j += 1
            }
        }
    }
    return bytes
}

// Nat.set_bytes assigns x = b, where b is a slice of big-endian bytes.
// SetBytes returns an error if b >= m.
// The output will be resized to the size of m and overwritten.
//go:norace
export function (mutable x: &Nat).set_bytes(b: [byte], m: &Modulus) -> (&Nat, Error) {
    x.reset_for(m)
    {
        let err = x.set_bytes_inner(b)
        if err != nil {
            return (nil, err)
        }
    }
    if x.cmp_geq(m.nat_field) == YES {
        return (nil, errors::new("input overflows the modulus"))
    }
    return (x, nil)
}

// Nat.set_overflowing_bytes assigns x = b, where b is a slice of big-endian bytes.
// SetOverflowingBytes returns an error if b has a longer bit length than m, but
// reduces overflowing values up to 2^⌈log2(m)⌉ - 1.
// The output will be resized to the size of m and overwritten.
export function (mutable x: &Nat).set_overflowing_bytes(b: [byte], m: &Modulus) -> (&Nat, Error) {
    x.reset_for(m)
    {
        let err = x.set_bytes_inner(b)
        if err != nil {
            return (nil, err)
        }
    }
    if bit_len(x.limbs[x.limbs.length() - 1]) > bit_len(m.nat_field.limbs[m.nat_field.limbs.length() - 1]) {
        return (nil, errors::new("input overflows the modulus size"))
    }
    x.maybe_subtract_modulus(NO, m)
    return (x, nil)
}

//go:linkname big_endian_uint crypto/internal/fips140/bigmod.bigEndianUint
// big_endian_uint returns the contents of buf interpreted as a
// big-endian encoded uint value.
function big_endian_uint(buf: [byte]) -> uint {
    if W == 64 {
        return byteorder::be_uint64(buf) as uint
    }
    return byteorder::be_uint32(buf) as uint
}

function (mutable x: &Nat).set_bytes_inner(b: [byte]) -> Error {
    let mutable i = b.length()
    let mutable k = 0
    while k < x.limbs.length() and i >= S {
        x.limbs[k] = big_endian_uint(b[i - S..<i])
        i -= S
        k += 1
    }
    {
        let mutable s = 0
        while s < W and k < x.limbs.length() and i > 0 {
            x.limbs[k] |= (b[i - 1] as uint) << s
            i -= 1
            s += 8
        }
    }
    if i > 0 {
        return errors::new("input overflows the modulus size")
    }
    return nil
}

// Nat.set_uint assigns x = y.
// The output will be resized to a single limb and overwritten.
export function (mutable x: &Nat).set_uint(y: uint) -> &Nat {
    x.reset(1)
    x.limbs[0] = y
    return x
}

// Nat.equal returns 1 if x == y, and 0 otherwise.
// Both operands must have the same announced length.
//go:norace
export function (x: &Nat).equal(y: &Nat) -> Choice {
    let size = x.limbs.length()
    let x_limbs = x.limbs[..<size]
    let y_limbs = y.limbs[..<size]
    let mutable equal = YES
    {
        let mutable i = 0
        while i < size {
            equal &= ct_eq(x_limbs[i], y_limbs[i])
            i += 1
        }
    }
    return equal
}

// Nat.is_zero returns 1 if x == 0, and 0 otherwise.
//go:norace
export function (x: &Nat).is_zero() -> Choice {
    let size = x.limbs.length()
    let x_limbs = x.limbs[..<size]
    let mutable zero = YES
    {
        let mutable i = 0
        while i < size {
            zero &= ct_eq(x_limbs[i], 0)
            i += 1
        }
    }
    return zero
}

// Nat.is_one returns 1 if x == 1, and 0 otherwise.
//go:norace
export function (x: &Nat).is_one() -> Choice {
    let size = x.limbs.length()
    let x_limbs = x.limbs[..<size]
    if x_limbs.length() == 0 {
        return NO
    }
    let mutable one = ct_eq(x_limbs[0], 1)
    {
        let mutable i = 1
        while i < size {
            one &= ct_eq(x_limbs[i], 0)
            i += 1
        }
    }
    return one
}

// Nat.is_minus_one returns 1 if x == -1 mod m, and 0 otherwise.
// The length of x must be the same as the modulus. x must already be reduced
// modulo m.
//go:norace
export function (mutable x: &Nat).is_minus_one(mutable m: &Modulus) -> Choice {
    let mutable minus_one = m.nat()
    minus_one.sub_one(m)
    return x.equal(minus_one)
}

// Nat.is_odd returns 1 if x is odd, and 0 otherwise.
export function (x: &Nat).is_odd() -> Choice {
    if x.limbs.length() == 0 {
        return NO
    }
    return (x.limbs[0] & 1) as Choice
}

// Nat.trailing_zero_bits_var_time returns the number of trailing zero bits in x.
export function (x: &Nat).trailing_zero_bits_var_time() -> uint {
    let mutable t: uint = 0
    let limbs = x.limbs
    for l in limbs {
        if l == 0 {
            t += W
            continue
        }
        t += bits::trailing_zeros(l) as uint
        break
    }
    return t
}

// Nat.cmp_geq returns 1 if x >= y, and 0 otherwise.
// Both operands must have the same announced length.
//go:norace
function (x: &Nat).cmp_geq(y: &Nat) -> Choice {
    let size = x.limbs.length()
    let x_limbs = x.limbs[..<size]
    let y_limbs = y.limbs[..<size]
    let mutable c: uint = 0
    {
        let mutable i = 0
        while i < size {
            (_, c) = bits::sub(x_limbs[i], y_limbs[i], c)
            i += 1
        }
    }
    return negate(c as Choice)
}

// Nat.assign sets x <- y if on == 1, and does nothing otherwise.
// Both operands must have the same announced length.
//go:norace
function (x: &Nat).assign(on: Choice, y: &Nat) -> &Nat {
    let size = x.limbs.length()
    let mutable x_limbs = x.limbs[..<size]
    let y_limbs = y.limbs[..<size]
    let mask = ct_mask(on)
    {
        let mutable i = 0
        while i < size {
            x_limbs[i] ^= mask & (x_limbs[i] ^ y_limbs[i])
            i += 1
        }
    }
    return x
}

// Nat.add_inner computes x += y and returns the carry.
// Both operands must have the same announced length.
//go:norace
function (x: &Nat).add_inner(y: &Nat) -> uint {
    let mutable c: uint = 0
    let size = x.limbs.length()
    let mutable x_limbs = x.limbs[..<size]
    let y_limbs = y.limbs[..<size]
    {
        let mutable i = 0
        while i < size {
            (x_limbs[i], c) = bits::add(x_limbs[i], y_limbs[i], c)
            i += 1
        }
    }
    return c
}

// Nat.sub_inner computes x -= y. It returns the borrow of the subtraction.
// Both operands must have the same announced length.
//go:norace
function (x: &Nat).sub_inner(y: &Nat) -> uint {
    let mutable c: uint = 0
    let size = x.limbs.length()
    let mutable x_limbs = x.limbs[..<size]
    let y_limbs = y.limbs[..<size]
    {
        let mutable i = 0
        while i < size {
            (x_limbs[i], c) = bits::sub(x_limbs[i], y_limbs[i], c)
            i += 1
        }
    }
    return c
}

// Nat.shift_right_var_time sets x = x >> n.
// The announced length of x is unchanged.
//go:norace
export function (x: &Nat).shift_right_var_time(n: uint) -> &Nat {
    let size = x.limbs.length()
    let mutable x_limbs = x.limbs[..<size]
    let shift = (n % W) as integer
    let shift_limbs = (n / W) as integer
    let mutable shifted_limbs: [uint] = nil
    if shift_limbs < size {
        shifted_limbs = x_limbs[shift_limbs..]
    }
    for i in 0..<x_limbs.length() {
        if i >= shifted_limbs.length() {
            x_limbs[i] = 0
            continue
        }
        x_limbs[i] = shifted_limbs[i] >> shift
        if i + 1 < shifted_limbs.length() {
            x_limbs[i] |= shifted_limbs[i + 1] << (W - shift)
        }
    }
    return x
}

// Nat.bit_len_var_time returns the actual size of x in bits.
// The actual size of x (but nothing more) leaks through timing side-channels.
// Note that this is ordinarily secret, as opposed to the announced size of x.
export function (x: &Nat).bit_len_var_time() -> integer {
    let size = x.limbs.length()
    let x_limbs = x.limbs[..<size]
    {
        let mutable i = size - 1
        while i >= 0 {
            if x_limbs[i] != 0 {
                return i * W + bit_len(x_limbs[i])
            }
            i -= 1
        }
    }
    return 0
}

//go:linkname bit_len crypto/internal/fips140/bigmod.bitLen
// bit_len is a version of bits.Len that only leaks the bit length of n, but not
// its value. bits.Len and bits.LeadingZeros use a lookup table for the
// low-order bits on some architectures.
function bit_len(mutable n: uint) -> integer {
    let mutable len = 0
    while n != 0 {
        len += 1
        n >>= 1
    }
    return len
}

// Modulus is used for modular arithmetic, precomputing relevant constants.
// A Modulus can leak the exact number of bits needed to store its value
// and is stored without padding. Its actual value is still kept secret.
export struct Modulus {
    nat_field: &Nat,
    odd: boolean,
    m0inv: uint,
    rr: &Nat,
}

// rr returns R*R with R = 2^(_W * n) and n = m.nat.limbs.length().
function rr(mutable m: &Modulus) -> &Nat {
    let mutable rr = new_nat().expand_for(m)
    let n = rr.limbs.length() as uint
    let m_len = m.bit_len() as uint
    let log_r = W * n
    rr.limbs[n - 1] = 1 << ((m_len - 1) % W)
    {
        let mutable i = m_len - 1
        while i < log_r {
            rr.add(rr, m)
            i += 1
        }
    }
    let threshold = n / 4
    let mutable i = bits::UINT_SIZE
    while log_r >> i <= threshold {
        i -= 1
    }
    {
        let mutable k = 0 as uint
        while k < log_r >> i {
            rr.add(rr, m)
            k += 1
        }
    }
    while i > 0 {
        rr.montgomery_mul(rr, rr, m)
        i -= 1
        if (log_r >> i) & 1 != 0 {
            rr.add(rr, m)
        }
    }
    return rr
}

//go:linkname minus_inverse_mod_w crypto/internal/fips140/bigmod.minusInverseModW
// minus_inverse_mod_w computes -x⁻¹ mod _W with x odd.
// This operation is used to precompute a constant involved in Montgomery
// multiplication.
function minus_inverse_mod_w(x: uint) -> uint {
    let mutable y = x
    {
        let mutable i = 0
        while i < 5 {
            y = y * (2 - x * y)
            i += 1
        }
    }
    return -y
}

//go:linkname new_modulus crypto/internal/fips140/bigmod.NewModulus
// new_modulus creates a new Modulus from a slice of big-endian bytes. The
// modulus must be greater than one.
// The number of significant bits and whether the modulus is even is leaked
// through timing side-channels.
export function new_modulus(b: [byte]) -> (&Modulus, Error) {
    let n = new_nat().reset_to_bytes(b)
    return new_modulus_inner(n)
}

//go:linkname new_modulus_product crypto/internal/fips140/bigmod.NewModulusProduct
// new_modulus_product creates a new Modulus from the product of two numbers
// represented as big-endian byte slices. The result must be greater than one.
//go:norace
export function new_modulus_product(a: [byte], b: [byte]) -> (&Modulus, Error) {
    let x = new_nat().reset_to_bytes(a)
    let y = new_nat().reset_to_bytes(b)
    let mutable n = new_nat().reset(x.limbs.length() + y.limbs.length())
    for i in 0..<y.limbs.length() {
        n.limbs[i + x.limbs.length()] = add_mul_vvw(n.limbs[i..<i + x.limbs.length()], x.limbs, y.limbs[i])
    }
    return new_modulus_inner(n.trim())
}

//go:linkname new_modulus_inner crypto/internal/fips140/bigmod.newModulus
function new_modulus_inner(n: &Nat) -> (&Modulus, Error) {
    let mutable m = &Modulus { nat_field: n }
    if m.nat_field.is_zero() == YES or m.nat_field.is_one() == YES {
        return (nil, errors::new("modulus must be > 1"))
    }
    if m.nat_field.is_odd() == 1 {
        m.odd = true
        m.m0inv = minus_inverse_mod_w(m.nat_field.limbs[0])
        m.rr = rr(m)
    }
    return (m, nil)
}

// Modulus.size returns the size of m in bytes.
export function (mutable m: &Modulus).size() -> integer {
    return (m.bit_len() + 7) / 8
}

// Modulus.bit_len returns the size of m in bits.
export function (mutable m: &Modulus).bit_len() -> integer {
    return m.nat_field.bit_len_var_time()
}

// Modulus.nat returns m as a Nat.
export function (m: &Modulus).nat() -> &Nat {
    let mutable n = new_nat()
    n.set(m.nat_field)
    return n
}

// Nat.shift_in calculates x = x << _W + y mod m.
// This assumes that x is already reduced mod m.
//go:norace
function (mutable x: &Nat).shift_in(y: uint, m: &Modulus) -> &Nat {
    let d = new_nat().reset_for(m)
    let size = m.nat_field.limbs.length()
    let mutable x_limbs = x.limbs[..<size]
    let mutable d_limbs = d.limbs[..<size]
    let m_limbs = m.nat_field.limbs[..<size]
    let mutable need_subtraction = NO
    {
        let mutable i = W - 1
        while i >= 0 {
            let mutable carry = (y >> i) & 1
            let mutable borrow: uint = 0
            let mask = ct_mask(need_subtraction)
            {
                let mutable i = 0
                while i < size {
                    let l = x_limbs[i] ^ (mask & (x_limbs[i] ^ d_limbs[i]))
                    (x_limbs[i], carry) = bits::add(l, l, carry)
                    (d_limbs[i], borrow) = bits::sub(x_limbs[i], m_limbs[i], borrow)
                    i += 1
                }
            }
            need_subtraction = negate(borrow as Choice) | (carry as Choice)
            i -= 1
        }
    }
    return x.assign(need_subtraction, d)
}

// Nat.mod calculates out = x mod m.
// This works regardless how large the value of x is.
// The output will be resized to the size of m and overwritten.
//go:norace
export function (mutable out: &Nat).mod(x: &Nat, m: &Modulus) -> &Nat {
    out.reset_for(m)
    let mutable i = x.limbs.length() - 1
    let mutable start = m.nat_field.limbs.length() - 2
    if i < start {
        start = i
    }
    {
        let mutable j = start
        while j >= 0 {
            out.limbs[j] = x.limbs[i]
            i -= 1
            j -= 1
        }
    }
    while i >= 0 {
        out.shift_in(x.limbs[i], m)
        i -= 1
    }
    return out
}

// Nat.expand_for ensures x has the right size to work with operations modulo m.
// The announced size of x must be smaller than or equal to that of m.
export function (mutable x: &Nat).expand_for(m: &Modulus) -> &Nat {
    return x.expand(m.nat_field.limbs.length())
}

// Nat.reset_for ensures out has the right size to work with operations modulo m.
// out is zeroed and may start at any size.
function (mutable out: &Nat).reset_for(m: &Modulus) -> &Nat {
    return out.reset(m.nat_field.limbs.length())
}

// Nat.maybe_subtract_modulus computes x -= m if and only if x >= m or if "always" is yes.
// It can be used to reduce modulo m a value up to 2m - 1, which is a common
// range for results computed by higher level operations.
// always is usually a carry that indicates that the operation that produced x
// overflowed its size, meaning abstractly x > 2^_W*n > m even if x < m.
// x and m operands must have the same announced length.
//go:norace
function (mutable x: &Nat).maybe_subtract_modulus(always: Choice, m: &Modulus) {
    let mutable t = new_nat().set(x)
    let underflow = t.sub_inner(m.nat_field)
    let keep = negate(underflow as Choice) | (always as Choice)
    x.assign(keep, t)
}

// Nat.sub computes x = x - y mod m.
// The length of both operands must be the same as the modulus. Both operands
// must already be reduced modulo m.
//go:norace
export function (mutable x: &Nat).sub(y: &Nat, m: &Modulus) -> &Nat {
    let underflow = x.sub_inner(y)
    let mutable t = new_nat().set(x)
    t.add_inner(m.nat_field)
    x.assign(underflow as Choice, t)
    return x
}

// Nat.sub_one computes x = x - 1 mod m.
// The length of x must be the same as the modulus.
export function (mutable x: &Nat).sub_one(m: &Modulus) -> &Nat {
    let mutable one = new_nat().expand_for(m)
    one.limbs[0] = 1
    return x.sub(one, m)
}

// Nat.add computes x = x + y mod m.
// The length of both operands must be the same as the modulus. Both operands
// must already be reduced modulo m.
//go:norace
export function (mutable x: &Nat).add(y: &Nat, m: &Modulus) -> &Nat {
    let overflow = x.add_inner(y)
    x.maybe_subtract_modulus(overflow as Choice, m)
    return x
}

// Nat.montgomery_representation calculates x = x * R mod m, with R = 2^(_W * n) and
// n = m.nat.limbs.length().
// Faster Montgomery multiplication replaces standard modular multiplication for
// numbers in this representation.
// This assumes that x is already reduced mod m.
function (mutable x: &Nat).montgomery_representation(m: &Modulus) -> &Nat {
    return x.montgomery_mul(x, m.rr, m)
}

// Nat.montgomery_reduction calculates x = x / R mod m, with R = 2^(_W * n) and
// n = m.nat.limbs.length().
// This assumes that x is already reduced mod m.
function (mutable x: &Nat).montgomery_reduction(m: &Modulus) -> &Nat {
    let mutable one = new_nat().expand_for(m)
    one.limbs[0] = 1
    return x.montgomery_mul(x, one, m)
}

// Nat.montgomery_mul calculates x = a * b / R mod m, with R = 2^(_W * n) and
// n = m.nat.limbs.length(), also known as a Montgomery multiplication.
// All inputs should be the same length and already reduced modulo m.
// x will be resized to the size of m and overwritten.
//go:norace
function (mutable x: &Nat).montgomery_mul(a: &Nat, b: &Nat, m: &Modulus) -> &Nat {
    let n = m.nat_field.limbs.length()
    let mutable m_limbs = m.nat_field.limbs[..<n]
    let mutable a_limbs = a.limbs[..<n]
    let b_limbs = b.limbs[..<n]
    when n is {
        1024 / W => {
            const N = 1024 / W
            let mutable t = ([uint])::with_length(N * 2)
            let mutable c: uint = 0
            {
                let mutable i = 0
                while i < N {
                    let d = b_limbs[i]
                    let c1 = add_mul_vvw1024(&t[i], &a_limbs[0], d)
                    let y = t[i] * m.m0inv
                    let c2 = add_mul_vvw1024(&t[i], &m_limbs[0], y)
                    (t[N + i], c) = bits::add(c1, c2, c)
                    i += 1
                }
            }
            x.reset(N).limbs.copy_from(t[N..])
            x.maybe_subtract_modulus(c as Choice, m)
        }
        1536 / W => {
            const N = 1536 / W
            let mutable t = ([uint])::with_length(N * 2)
            let mutable c: uint = 0
            {
                let mutable i = 0
                while i < N {
                    let d = b_limbs[i]
                    let c1 = add_mul_vvw1536(&t[i], &a_limbs[0], d)
                    let y = t[i] * m.m0inv
                    let c2 = add_mul_vvw1536(&t[i], &m_limbs[0], y)
                    (t[N + i], c) = bits::add(c1, c2, c)
                    i += 1
                }
            }
            x.reset(N).limbs.copy_from(t[N..])
            x.maybe_subtract_modulus(c as Choice, m)
        }
        2048 / W => {
            const N = 2048 / W
            let mutable t = ([uint])::with_length(N * 2)
            let mutable c: uint = 0
            {
                let mutable i = 0
                while i < N {
                    let d = b_limbs[i]
                    let c1 = add_mul_vvw2048(&t[i], &a_limbs[0], d)
                    let y = t[i] * m.m0inv
                    let c2 = add_mul_vvw2048(&t[i], &m_limbs[0], y)
                    (t[N + i], c) = bits::add(c1, c2, c)
                    i += 1
                }
            }
            x.reset(N).limbs.copy_from(t[N..])
            x.maybe_subtract_modulus(c as Choice, m)
        }
        _ => {
            let mutable t = ([uint])::with_capacity(PREALLOC_LIMBS * 2)
            if t.capacity() < n * 2 {
                t = ([uint])::with_capacity(n * 2)
            }
            t = t[..<n * 2]
            let mutable c: uint = 0
            {
                let mutable i = 0
                while i < n {
                    _ = t[n + i]
                    let d = b_limbs[i]
                    let c1 = add_mul_vvw(t[i..<n + i], a_limbs, d)
                    let y = t[i] * m.m0inv
                    let c2 = add_mul_vvw(t[i..<n + i], m_limbs, y)
                    (t[n + i], c) = bits::add(c1, c2, c)
                    i += 1
                }
            }
            x.reset(n).limbs.copy_from(t[n..])
            x.maybe_subtract_modulus(c as Choice, m)
        }
    }
    return x
}

//go:linkname add_mul_vvw crypto/internal/fips140/bigmod.addMulVVW
// add_mul_vvw multiplies the multi-word value x by the single-word value y,
// adding the result to the multi-word value z and returning the final carry.
// It can be thought of as one row of a pen-and-paper column multiplication.
//go:norace
function add_mul_vvw(mutable z: [uint], x: [uint], y: uint) -> uint {
    let mutable carry: uint = 0
    _ = x[z.length() - 1]
    for i in 0..<z.length() {
        let (mutable hi, mutable lo) = bits::mul(x[i], y)
        let mutable c: uint = 0
        (lo, c) = bits::add(lo, z[i], 0)
        (hi, _) = bits::add(hi, 0, c)
        (lo, c) = bits::add(lo, carry, 0)
        (hi, _) = bits::add(hi, 0, c)
        carry = hi
        z[i] = lo
    }
    return carry
}

// Nat.mul calculates x = x * y mod m.
// The length of both operands must be the same as the modulus. Both operands
// must already be reduced modulo m.
//go:norace
export function (mutable x: &Nat).mul(y: &Nat, m: &Modulus) -> &Nat {
    if m.odd {
        let x_r = new_nat().set(x).montgomery_representation(m)
        return x.montgomery_mul(x_r, y, m)
    }
    let n = m.nat_field.limbs.length()
    let mutable x_limbs = x.limbs[..<n]
    let y_limbs = y.limbs[..<n]
    when n is {
        1024 / W => {
            const N = 1024 / W
            let mutable t = ([uint])::with_length(N * 2)
            {
                let mutable i = 0
                while i < N {
                    t[N + i] = add_mul_vvw1024(&t[i], &x_limbs[0], y_limbs[i])
                    i += 1
                }
            }
            return x.mod(&Nat { limbs: t }, m)
        }
        1536 / W => {
            const N = 1536 / W
            let mutable t = ([uint])::with_length(N * 2)
            {
                let mutable i = 0
                while i < N {
                    t[N + i] = add_mul_vvw1536(&t[i], &x_limbs[0], y_limbs[i])
                    i += 1
                }
            }
            return x.mod(&Nat { limbs: t }, m)
        }
        2048 / W => {
            const N = 2048 / W
            let mutable t = ([uint])::with_length(N * 2)
            {
                let mutable i = 0
                while i < N {
                    t[N + i] = add_mul_vvw2048(&t[i], &x_limbs[0], y_limbs[i])
                    i += 1
                }
            }
            return x.mod(&Nat { limbs: t }, m)
        }
        _ => {
            let mutable t = ([uint])::with_capacity(PREALLOC_LIMBS * 2)
            if t.capacity() < n * 2 {
                t = ([uint])::with_capacity(n * 2)
            }
            t = t[..<n * 2]
            {
                let mutable i = 0
                while i < n {
                    t[n + i] = add_mul_vvw(t[i..<n + i], x_limbs, y_limbs[i])
                    i += 1
                }
            }
            return x.mod(&Nat { limbs: t }, m)
        }
    }
}

// Nat.exp calculates out = x^e mod m.
// The exponent e is represented in big-endian order. The output will be resized
// to the size of m and overwritten. x must already be reduced modulo m.
// m must be odd, or Exp will panic.
//go:norace
export function (mutable out: &Nat).exp(x: &Nat, e: [byte], m: &Modulus) -> &Nat {
    if not m.odd {
        panic("bigmod: modulus for Exp must be odd")
    }
    let mutable table = ([&Nat; (1 << 4) - 1]) { new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat(), new_nat() }
    table[0].set(x).montgomery_representation(m)
    {
        let mutable i = 1
        while i < table.length() {
            table[i].montgomery_mul(table[i - 1], table[0], m)
            i += 1
        }
    }
    out.reset_for(m)
    out.limbs[0] = 1
    out.montgomery_representation(m)
    let mutable tmp = new_nat().expand_for(m)
    for b in e {
        for j in [4, 0] {
            out.montgomery_mul(out, out, m)
            out.montgomery_mul(out, out, m)
            out.montgomery_mul(out, out, m)
            out.montgomery_mul(out, out, m)
            let k = ((b >> j) & 0b1111) as uint
            for i in 0..<table.length() {
                tmp.assign(ct_eq(k, (i + 1) as uint), table[i])
            }
            tmp.montgomery_mul(out, tmp, m)
            out.assign(negate(ct_eq(k, 0)), tmp)
        }
    }
    return out.montgomery_reduction(m)
}

// Nat.exp_short_var_time calculates out = x^e mod m.
// The output will be resized to the size of m and overwritten. x must already
// be reduced modulo m. This leaks the exponent through timing side-channels.
// m must be odd, or ExpShortVarTime will panic.
export function (mutable out: &Nat).exp_short_var_time(x: &Nat, e: uint, m: &Modulus) -> &Nat {
    if not m.odd {
        panic("bigmod: modulus for ExpShortVarTime must be odd")
    }
    let x_r = new_nat().set(x).montgomery_representation(m)
    out.set(x_r)
    {
        let mutable i = bits::UINT_SIZE - bits::len(e) + 1
        while i < bits::UINT_SIZE {
            out.montgomery_mul(out, out, m)
            {
                let k = (e >> (bits::UINT_SIZE - i - 1)) & 1
                if k != 0 {
                    out.montgomery_mul(out, x_r, m)
                }
            }
            i += 1
        }
    }
    return out.montgomery_reduction(m)
}

// Nat.inverse_var_time calculates x = a⁻¹ mod m and returns (x, true) if a is
// invertible. Otherwise, InverseVarTime returns (x, false) and x is not
// modified.
// a must be reduced modulo m, but doesn't need to have the same size. The
// output will be resized to the size of m and overwritten.
//go:norace
export function (mutable x: &Nat).inverse_var_time(a: &Nat, m: &Modulus) -> (&Nat, boolean) {
    let (mutable u, a_1, err) = extended_gcd(a, m.nat_field)
    if err != nil {
        return (x, false)
    }
    if u.is_one() == NO {
        return (x, false)
    }
    return (x.set(a_1), true)
}

// Nat.gcd_var_time calculates x = GCD(a, b) where at least one of a or b is odd, and
// both are non-zero. If GCDVarTime returns an error, x is not modified.
// The output will be resized to the size of the larger of a and b.
export function (mutable x: &Nat).gcd_var_time(a: &Nat, b: &Nat) -> (&Nat, Error) {
    let (u, _, err) = extended_gcd(a, b)
    if err != nil {
        return (nil, err)
    }
    return (x.set(u), nil)
}

//go:linkname extended_gcd crypto/internal/fips140/bigmod.extendedGCD
// extended_gcd computes u and A such that u = GCD(a, m) = A*a - B*m.
// u will have the size of the larger of a and m, and A will have the size of m.
// It is an error if either a or m is zero, or if they are both even.
function extended_gcd(mutable a: &Nat, mutable m: &Nat) -> (&Nat, &Nat, Error) {
    let mutable u: &Nat = nil
    let mutable a_1: &Nat = nil
    if a.is_zero() == YES or m.is_zero() == YES {
        return (nil, nil, errors::new("extendedGCD: a or m is zero"))
    }
    if a.is_odd() == NO and m.is_odd() == NO {
        return (nil, nil, errors::new("extendedGCD: both a and m are even"))
    }
    let size = max(a.limbs.length(), m.limbs.length())
    u = new_nat().set(a).expand(size)
    let mutable v = new_nat().set(m).expand(size)
    a_1 = new_nat().reset(m.limbs.length())
    a_1.limbs[0] = 1
    let mutable b = new_nat().reset(a.limbs.length())
    let mutable c = new_nat().reset(m.limbs.length())
    let mutable d = new_nat().reset(a.limbs.length())
    d.limbs[0] = 1
    loop {
        if u.is_odd() == YES and v.is_odd() == YES {
            if v.cmp_geq(u) == NO {
                u.sub_inner(v)
                a_1.add(c, &Modulus { nat_field: m })
                b.add(d, &Modulus { nat_field: a })
            } else {
                v.sub_inner(u)
                c.add(a_1, &Modulus { nat_field: m })
                d.add(b, &Modulus { nat_field: a })
            }
        }
        if u.is_odd() == v.is_odd() {
            panic("bigmod: internal error: u and v are not in the expected state")
        }
        if u.is_odd() == NO {
            rshift1(u, 0)
            if a_1.is_odd() == YES or b.is_odd() == YES {
                rshift1(a_1, a_1.add_inner(m))
                rshift1(b, b.add_inner(a))
            } else {
                rshift1(a_1, 0)
                rshift1(b, 0)
            }
        } else {
            rshift1(v, 0)
            if c.is_odd() == YES or d.is_odd() == YES {
                rshift1(c, c.add_inner(m))
                rshift1(d, d.add_inner(a))
            } else {
                rshift1(c, 0)
                rshift1(d, 0)
            }
        }
        if v.is_zero() == YES {
            return (u, a_1, nil)
        }
    }
}

//go:norace
function rshift1(a: &Nat, carry: uint) {
    let size = a.limbs.length()
    let mutable a_limbs = a.limbs[..<size]
    for i in 0..<size {
        a_limbs[i] >>= 1
        if i + 1 < size {
            a_limbs[i] |= a_limbs[i + 1] << (W - 1)
        } else {
            a_limbs[i] |= carry << (W - 1)
        }
    }
}

// Nat.shift_right_by_one sets x = x >> 1.
// The announced length of x is unchanged.
//go:norace
export function (x: &Nat).shift_right_by_one() -> &Nat {
    rshift1(x, 0)
    return x
}

// Nat.div_short_var_time calculates x = x / y and returns the remainder.
// It panics if y is zero.
//go:norace
export function (mutable x: &Nat).div_short_var_time(y: uint) -> uint {
    if y == 0 {
        panic("bigmod: division by zero")
    }
    let mutable r: uint = 0
    {
        let mutable i = x.limbs.length() - 1
        while i >= 0 {
            (x.limbs[i], r) = bits::div(r, x.limbs[i], y)
            i -= 1
        }
    }
    return r
}
