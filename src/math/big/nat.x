// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements unsigned multi-precision integers (natural
// numbers). They are the building blocks for the implementation
// of signed integers, rationals, and floating-point numbers.
//
// Caution: This implementation relies on the function "alias"
//          which assumes that (nat) slice capacities are never
//          changed (no 3-operand slice expressions). If that
//          changes, alias needs to be updated for correctness.

// X 0.0.1 — src/math/big/nat.x
module big

import internal.byteorder
import math.bits
import math.rand
import slices
import sync
import unsafe as _

// An unsigned integer x of the form
// x = x[n-1]*_B^(n-1) + x[n-2]*_B^(n-2) + ... + x[1]*_B + x[0]
// with 0 <= x[i] < _B and 0 <= i < n is stored in a slice of length n,
// with the digits x[i] as the slice elements.
// A number is normalized if the slice contains no leading 0 digits.
// During arithmetic operations, denormalized values may occur but are
// always normalized before returning the final result. The normalized
// representation of 0 is the empty or nil slice (length = 0).
type Nat = [Word]

//x:linkname nat_one math/big.natOne
let nat_one = Nat { 1 }

//x:linkname nat_two math/big.natTwo
let nat_two = Nat { 2 }

//x:linkname nat_five math/big.natFive
let nat_five = Nat { 5 }

//x:linkname nat_ten math/big.natTen
let nat_ten = Nat { 10 }

export function (z: Nat).string() -> string {
    return "0x" + (z.itoa(false, 16) as string)
}

function (z: Nat).norm() -> Nat {
    let mutable i = z.length()
    while i > 0 and z[i - 1] == 0 {
        i -= 1
    }
    return z[0..<i]
}

function (z: Nat).make(n: integer) -> Nat {
    if n <= z.capacity() {
        return z[..<n]
    }
    if n == 1 {
        return Nat::with_length(1)
    }
    // Choosing a good value for e has significant performance impact
    // because it increases the chance that a value can be reused.
    const E = 4
    return Nat::with_length_and_capacity(n, n + E)
}

function (mutable z: Nat).set_word(x: Word) -> Nat {
    if x == 0 {
        return z[..<0]
    }
    z = z.make(1)
    z[0] = x
    return z
}

function (mutable z: Nat).set_uint64(x: uint64) -> Nat {
    {
        let w = x as Word
        if w as uint64 == x {
            return z.set_word(w)
        }
    }
    z = z.make(2)
    z[1] = (x >> 32) as Word
    z[0] = x as Word
    return z
}

function (mutable z: Nat).set(x: Nat) -> Nat {
    z = z.make(x.length())
    z.copy_from(x)
    return z
}

function (mutable z: Nat).add(x: Nat, y: Nat) -> Nat {
    let m = x.length()
    let n = y.length()
    when {
        m < n => {
            return z.add(y, x)
        }
        m == 0 => {
            return z[..<0]
        }
        n == 0 => {
            return z.set(x)
        }
    }
    z = z.make(m + 1)
    let mutable c = add_vv(z[..<n], x[..<n], y[..<n])
    if m > n {
        c = add_vw(z[n..<m], x[n..], c)
    }
    z[m] = c
    return z.norm()
}

function (mutable z: Nat).sub(x: Nat, y: Nat) -> Nat {
    let m = x.length()
    let n = y.length()
    when {
        m < n => {
            panic("underflow")
        }
        m == 0 => {
            return z[..<0]
        }
        n == 0 => {
            return z.set(x)
        }
    }
    z = z.make(m)
    let mutable c = sub_vv(z[..<n], x[..<n], y[..<n])
    if m > n {
        c = sub_vw(z[n..], x[n..], c)
    }
    if c != 0 {
        panic("underflow")
    }
    return z.norm()
}

function (x: Nat).cmp(y: Nat) -> integer {
    let mutable r: integer = 0
    let m = x.length()
    let n = y.length()
    if m != n or m == 0 {
        when {
            m < n => {
                r = -1
            }
            m > n => {
                r = 1
            }
        }
        return r
    }
    let mutable i = m - 1
    while i > 0 and x[i] == y[i] {
        i -= 1
    }
    when {
        x[i] < y[i] => {
            r = -1
        }
        x[i] > y[i] => {
            r = 1
        }
    }
    return r
}

// Nat.montgomery computes z mod m = x*y*2**(-n*_W) mod m,
// assuming k = -1/m mod 2**_W.
// z is used for storing the result which is returned;
// z must not alias x, y or m.
// See Gueron, "Efficient Software Implementations of Modular Exponentiation".
// https://eprint.iacr.org/2011/239.pdf
// In the terminology of that paper, this is an "Almost Montgomery Multiplication":
// x and y are required to satisfy 0 <= z < 2**(n*_W) and then the result
// z is guaranteed to satisfy 0 <= z < 2**(n*_W), but it may not be < m.
function (mutable z: Nat).montgomery(x: Nat, y: Nat, m: Nat, k: Word, n: integer) -> Nat {
    if x.length() != n or y.length() != n or m.length() != n {
        panic("math/big: mismatched montgomery number lengths")
    }
    z = z.make(n * 2)
    z.clear()
    let mutable c: Word = 0
    {
        let mutable i = 0
        while i < n {
            let d = y[i]
            let c2 = add_mul_vvww(z[i..<n + i], z[i..<n + i], x, d, 0)
            let t = z[i] * k
            let c3 = add_mul_vvww(z[i..<n + i], z[i..<n + i], m, t, 0)
            let cx = c + c2
            let cy = cx + c3
            z[n + i] = cy
            if cx < c2 or cy < c3 {
                c = 1
            } else {
                c = 0
            }
            i += 1
        }
    }
    if c != 0 {
        sub_vv(z[..<n], z[n..], m)
    } else {
        z[..<n].copy_from(z[n..])
    }
    return z[..<n]
}

// alias reports whether x and y share the same base array.
// Note: alias assumes that the capacity of underlying arrays
// is never changed for nat values; i.e. that there are
// no 3-operand slice expressions in this code (or worse,
// reflect-based operations to the same effect).
function alias(mutable x: Nat, mutable y: Nat) -> boolean {
    return x.capacity() > 0 and y.capacity() > 0 and &x[0..<x.capacity()][x.capacity() - 1] == &y[0..<y.capacity()][y.capacity() - 1]
}

//x:linkname add_to math/big.addTo
// add_to implements z += x; z must be long enough.
// (we don't use nat.add because we need z to stay the same
// slice, and we don't need to normalize z after each addition)
function add_to(z: Nat, x: Nat) {
    {
        let n = x.length()
        if n > 0 {
            {
                let c = add_vv(z[..<n], z[..<n], x[..<n])
                if c != 0 {
                    if n < z.length() {
                        add_vw(z[n..], z[n..], c)
                    }
                }
            }
        }
    }
}

// Nat.mul_range computes the product of all the unsigned integers in the
// range [a, b] inclusively. If a > b (empty range), the result is 1.
// The caller may pass stk == nil to request that mulRange obtain and release one itself.
function (z: Nat).mul_range(mutable stk: &Stack, a: uint64, b: uint64) -> Nat {
    when {
        a == 0 => {
            return z.set_uint64(0)
        }
        a > b => {
            return z.set_uint64(1)
        }
        a == b => {
            return z.set_uint64(a)
        }
        a + 1 == b => {
            return z.mul_inner(stk, (nil as Nat).set_uint64(a), (nil as Nat).set_uint64(b))
        }
    }
    if stk == nil {
        stk = get_stack()
        defer stk.free()
    }
    let m = a + (b - a) / 2
    return z.mul_inner(stk, (nil as Nat).mul_range(stk, a, m), (nil as Nat).mul_range(stk, m + 1, b))
}

// A stackInner provides temporary storage for complex calculations
// such as multiplication and division.
// It should only be used by `Stack`, below.
struct StackInner {
    w: [Word],
}

//x:linkname stack_pool math/big.stackPool
let mutable stack_pool: sync::Pool

//x:linkname get_stack_inner math/big.getStackInner
// getStack returns a temporary stack.
// The caller must call `Stack.free` to give up use of the stack when finished.
function get_stack_inner() -> &StackInner {
    let (mutable s, _) = try_as<&StackInner>(stack_pool.get())
    if s == nil {
        s = &StackInner {}
    }
    return s
}

// StackInner.free returns the stack for use by another calculation.
function (mutable s: &StackInner).free() {
    s.w = s.w[..<0]
    stack_pool.put(s)
}

// StackInner.save returns the current stack pointer.
// A future call to restore with the same value
// frees any temporaries allocated on the stack after the call to save.
function (s: &StackInner).save() -> integer {
    return s.w.length()
}

// StackInner.restore restores the stack pointer to n.
// It is almost always invoked as
// defer stk.restore(stk.save())
// which makes sure to pop any temporaries allocated in the current function
// from the stack before returning.
function (mutable s: &StackInner).restore(n: integer) {
    s.w = s.w[..<n]
}

// StackInner.nat returns a nat of n words, allocated on the stack.
function (mutable s: &StackInner).nat(n: integer) -> Nat {
    let nr = (n + 3) & ~3
    let off = s.w.length()
    s.w = slices::grow(s.w, nr)
    s.w = s.w[..<off + nr]
    let mutable x = s.w[off..<off + n].clip()
    if n > 0 {
        x[0] = 0xfedcb
    }
    return x
}

// A stack provides temporary storage for complex calculations
// such as multiplication and division.
// In general, if a function takes a *stack, it expects a non-nil *stack.
// However, certain functions may allow passing a nil *stack instead,
// so that they can handle trivial stack-free cases without forcing the
// caller to obtain and free a stack that will be unused. These functions
// document that they accept a nil *stack in their doc comments.
struct Stack {
    si: &StackInner,
}

//x:linkname get_stack math/big.getStack
function get_stack() -> &Stack {
    return &Stack {}
}

function (s: &Stack).free() {
    let mutable si = s.si
    if si != nil {
        si.free()
    }
}

function (s: &Stack).save() -> integer {
    let mutable si = s.si
    if si == nil {
        return 0
    }
    return si.save()
}

function (s: &Stack).restore(n: integer) {
    let mutable si = s.si
    if si == nil {
        return
    }
    si.restore(n)
}

function (mutable s: &Stack).nat(n: integer) -> Nat {
    let mutable si = s.si
    if si == nil {
        if n <= 4 {
            let mutable r = slices::grow(nil as Nat, n)
            r = r[..<n]
            if n > 0 {
                r[0] = 0xabcdef
            }
            return r
        }
        (si, _) = try_as<&StackInner>(stack_pool.get())
        if si == nil {
            si = &StackInner {}
        }
        s.si = si
    }
    return si.nat(n)
}

// Nat.bit_len returns the length of x in bits.
// Unlike most methods, it works even if x is not normalized.
function (x: Nat).bit_len() -> integer {
    {
        let i = x.length() - 1
        if i >= 0 {
            let mutable top = x[i] as uint
            top |= top >> 1
            top |= top >> 2
            top |= top >> 4
            top |= top >> 8
            top |= top >> 16
            top |= top >> 16 >> 16
            return i * W + bits::len(top)
        }
    }
    return 0
}

// Nat.trailing_zero_bits returns the number of consecutive least significant zero
// bits of x.
function (x: Nat).trailing_zero_bits() -> uint {
    if x.length() == 0 {
        return 0
    }
    let mutable i: uint = 0
    while x[i] == 0 {
        i += 1
    }
    return i * W + (bits::trailing_zeros(x[i] as uint) as uint)
}

// Nat.is_pow2 returns i, true when x == 2**i and 0, false otherwise.
function (x: Nat).is_pow2() -> (uint, boolean) {
    let mutable i: uint = 0
    while x[i] == 0 {
        i += 1
    }
    if i == (x.length() as uint) - 1 and x[i] & (x[i] - 1) == 0 {
        return (i * W + (bits::trailing_zeros(x[i] as uint) as uint), true)
    }
    return (0, false)
}

function same(mutable x: Nat, mutable y: Nat) -> boolean {
    return x.length() == y.length() and x.length() > 0 and &x[0] == &y[0]
}

// z = x << s
function (mutable z: Nat).lsh(x: Nat, mutable s: uint) -> Nat {
    if s == 0 {
        if same(z, x) {
            return z
        }
        if not alias(z, x) {
            return z.set(x)
        }
    }
    let m = x.length()
    if m == 0 {
        return z[..<0]
    }
    let n = m + ((s / W) as integer)
    z = z.make(n + 1)
    {
        s %= W
        if s == 0 {
            z[n - m..<n].copy_from(x)
            z[n] = 0
        } else {
            z[n] = lsh_vu(z[n - m..<n], x, s)
        }
    }
    z[0..<n - m].clear()
    return z.norm()
}

// z = x >> s
function (mutable z: Nat).rsh(x: Nat, mutable s: uint) -> Nat {
    if s == 0 {
        if same(z, x) {
            return z
        }
        if not alias(z, x) {
            return z.set(x)
        }
    }
    let m = x.length()
    let n = m - ((s / W) as integer)
    if n <= 0 {
        return z[..<0]
    }
    z = z.make(n)
    {
        s %= W
        if s == 0 {
            z.copy_from(x[m - n..])
        } else {
            rsh_vu(z, x[m - n..], s)
        }
    }
    return z.norm()
}

function (mutable z: Nat).set_bit(x: Nat, i: uint, b: uint) -> Nat {
    let j = (i / W) as integer
    let m = (1 as Word) << (i % W)
    let n = x.length()
    when b is {
        0 => {
            z = z.make(n)
            z.copy_from(x)
            if j >= n {
                return z
            }
            z[j] &= ~m
            return z.norm()
        }
        1 => {
            if j >= n {
                z = z.make(j + 1)
                z[n..].clear()
            } else {
                z = z.make(n)
            }
            z.copy_from(x)
            z[j] |= m
            return z
        }
    }
    panic("set bit is not 0 or 1")
}

// Nat.bit returns the value of the i'th bit, with lsb == bit 0.
function (x: Nat).bit(i: uint) -> uint {
    let j = i / W
    if j >= x.length() as uint {
        return 0
    }
    return ((x[j] >> (i % W)) & 1) as uint
}

// Nat.sticky returns 1 if there's a 1 bit within the
// i least significant bits, otherwise it returns 0.
function (x: Nat).sticky(i: uint) -> uint {
    let j = i / W
    if j >= x.length() as uint {
        if x.length() == 0 {
            return 0
        }
        return 1
    }
    for x in x[..<j] {
        if x != 0 {
            return 1
        }
    }
    if x[j] << (W - i % W) != 0 {
        return 1
    }
    return 0
}

function (mutable z: Nat).and(x: Nat, y: Nat) -> Nat {
    let mutable m = x.length()
    let n = y.length()
    if m > n {
        m = n
    }
    z = z.make(m)
    {
        let mutable i = 0
        while i < m {
            z[i] = x[i] & y[i]
            i += 1
        }
    }
    return z.norm()
}

// Nat.trunc returns z = x mod 2ⁿ.
function (mutable z: Nat).trunc(x: Nat, n: uint) -> Nat {
    let w = (n + W - 1) / W
    if x.length() as uint < w {
        return z.set(x)
    }
    z = z.make(w as integer)
    z.copy_from(x)
    if n % W != 0 {
        z[z.length() - 1] &= (1 << (n % W)) - 1
    }
    return z.norm()
}

function (mutable z: Nat).and_not(x: Nat, y: Nat) -> Nat {
    let m = x.length()
    let mutable n = y.length()
    if n > m {
        n = m
    }
    z = z.make(m)
    {
        let mutable i = 0
        while i < n {
            z[i] = x[i] & ~y[i]
            i += 1
        }
    }
    z[n..<m].copy_from(x[n..<m])
    return z.norm()
}

function (mutable z: Nat).or(x: Nat, y: Nat) -> Nat {
    let mutable m = x.length()
    let mutable n = y.length()
    let mutable s = x
    if m < n {
        (n, m) = (m, n)
        s = y
    }
    z = z.make(m)
    {
        let mutable i = 0
        while i < n {
            z[i] = x[i] | y[i]
            i += 1
        }
    }
    z[n..<m].copy_from(s[n..<m])
    return z.norm()
}

function (mutable z: Nat).xor(x: Nat, y: Nat) -> Nat {
    let mutable m = x.length()
    let mutable n = y.length()
    let mutable s = x
    if m < n {
        (n, m) = (m, n)
        s = y
    }
    z = z.make(m)
    {
        let mutable i = 0
        while i < n {
            z[i] = x[i] ^ y[i]
            i += 1
        }
    }
    z[n..<m].copy_from(s[n..<m])
    return z.norm()
}

// Nat.random creates a random integer in [0..limit), using the space in z if
// possible. n is the bit length of limit.
function (mutable z: Nat).random(mutable rand: &rand::Rand, limit: Nat, n: integer) -> Nat {
    if alias(z, limit) {
        z = nil
    }
    z = z.make(limit.length())
    let mutable bit_length_of_msw = (n % W) as uint
    if bit_length_of_msw == 0 {
        bit_length_of_msw = W
    }
    let mask = ((1 << bit_length_of_msw) - 1) as Word
    loop {
        when W is {
            32 => {
                for i in 0..<z.length() {
                    z[i] = rand.uint32() as Word
                }
            }
            64 => {
                for i in 0..<z.length() {
                    z[i] = (rand.uint32() as Word) | ((rand.uint32() as Word) << 32)
                }
            }
            _ => {
                panic("unknown word size")
            }
        }
        z[limit.length() - 1] &= mask
        if z.cmp(limit) < 0 {
            break
        }
    }
    return z.norm()
}

// If m != 0 (i.e., m.length() != 0), expNN sets z to x**y mod m;
// otherwise it sets z to x**y. The result is the value of z.
// The caller may pass stk == nil to request that expNN obtain and release one itself.
function (mutable z: Nat).exp_nn(mutable stk: &Stack, x: Nat, y: Nat, m: Nat, slow: boolean) -> Nat {
    if alias(z, x) or alias(z, y) {
        z = nil
    }
    if m.length() == 1 and m[0] == 1 {
        return z.set_word(0)
    }
    if y.length() == 0 {
        return z.set_word(1)
    }
    if x.length() == 0 {
        return z.set_word(0)
    }
    if x.length() == 1 and x[0] == 1 {
        return z.set_word(1)
    }
    if y.length() == 1 and y[0] == 1 and m.length() == 0 {
        return z.set(x)
    }
    if stk == nil {
        stk = get_stack()
        defer stk.free()
    }
    if y.length() == 1 and y[0] == 1 {
        return z.rem(stk, x, m)
    }
    if m.length() != 0 {
        z = z.make(m.length())
        if y.length() > 1 and not slow {
            if m[0] & 1 == 1 {
                return z.exp_nn_montgomery(stk, x, y, m)
            }
            {
                let (log_m, ok) = m.is_pow2()
                if ok {
                    return z.exp_nn_windowed(stk, x, y, log_m)
                }
            }
            return z.exp_nn_montgomery_even(stk, x, y, m)
        }
    }
    z = z.set(x)
    let mutable v = y[y.length() - 1]
    let shift = nlz(v) + 1
    v <<= shift
    let mutable q: Nat = nil
    const MASK = 1 << (W - 1)
    let w = W - (shift as integer)
    let mutable zz: Nat = nil
    let mutable r: Nat = nil
    {
        let mutable j = 0
        while j < w {
            zz = zz.sqr(stk, z)
            (zz, z) = (z, zz)
            if v & MASK != 0 {
                zz = zz.mul_inner(stk, z, x)
                (zz, z) = (z, zz)
            }
            if m.length() != 0 {
                (zz, r) = zz.div(stk, r, z, m)
                (zz, r, q, z) = (q, z, zz, r)
            }
            v <<= 1
            j += 1
        }
    }
    {
        let mutable i = y.length() - 2
        while i >= 0 {
            v = y[i]
            {
                let mutable j = 0
                while j < W {
                    zz = zz.sqr(stk, z)
                    (zz, z) = (z, zz)
                    if v & MASK != 0 {
                        zz = zz.mul_inner(stk, z, x)
                        (zz, z) = (z, zz)
                    }
                    if m.length() != 0 {
                        (zz, r) = zz.div(stk, r, z, m)
                        (zz, r, q, z) = (q, z, zz, r)
                    }
                    v <<= 1
                    j += 1
                }
            }
            i -= 1
        }
    }
    return z.norm()
}

// Nat.exp_nn_montgomery_even calculates x**y mod m where m = m1 × m2 for m1 = 2ⁿ and m2 odd.
// It uses two recursive calls to expNN for x**y mod m1 and x**y mod m2
// and then uses the Chinese Remainder Theorem to combine the results.
// The recursive call using m1 will use expNNWindowed,
// while the recursive call using m2 will use expNNMontgomery.
// For more details, see Ç. K. Koç, “Montgomery Reduction with Even Modulus”,
// IEE Proceedings: Computers and Digital Techniques, 141(5) 314-316, September 1994.
// http://www.people.vcu.edu/~jwang3/CMSC691/j34monex.pdf
function (mutable z: Nat).exp_nn_montgomery_even(stk: &Stack, x: Nat, y: Nat, m: Nat) -> Nat {
    let n = m.trailing_zero_bits()
    let m1 = (nil as Nat).lsh(nat_one, n)
    let m2 = (nil as Nat).rsh(m, n)
    let mutable z1 = (nil as Nat).exp_nn(stk, x, y, m1, false)
    let mutable z2 = (nil as Nat).exp_nn(stk, x, y, m2, false)
    z = z.set(z2)
    z1 = z1.sub_mod2_n(z1, z2, n)
    let m2inv = (nil as Nat).mod_inverse(m2, m1)
    z2 = z2.mul_inner(stk, z1, m2inv)
    z2 = z2.trunc(z2, n)
    z = z.add(z, z1.mul_inner(stk, z2, m2))
    return z
}

// Nat.exp_nn_windowed calculates x**y mod m using a fixed, 4-bit window,
// where m = 2**logM.
function (mutable z: Nat).exp_nn_windowed(mutable stk: &Stack, x: Nat, y: Nat, log_m: uint) -> Nat {
    if y.length() <= 1 {
        panic("big: misuse of expNNWindowed")
    }
    if x[0] & 1 == 0 {
        return z.set_word(0)
    }
    if log_m == 1 {
        return z.set_word(1)
    }
    defer stk.restore(stk.save())
    let w = ((log_m + W - 1) / W) as integer
    let mutable zz = stk.nat(w)
    const N = 4
    let mutable powers: [Nat; 1 << N] = ([Nat; 16])::zero()
    for i in 0..<powers.length() {
        powers[i] = stk.nat(w)
    }
    powers[0] = powers[0].set(nat_one)
    powers[1] = powers[1].trunc(x, log_m)
    {
        let mutable i = 2
        while i < 1 << N {
            let p2 = &powers[i / 2]
            let mutable p = &powers[i]
            let mutable p1 = &powers[i + 1]
            *p = p.sqr(stk, *p2)
            *p = p.trunc(*p, log_m)
            *p1 = p1.mul_inner(stk, *p, x)
            *p1 = p1.trunc(*p1, log_m)
            i += 2
        }
    }
    let mutable i = y.length() - 1
    let mtop = ((log_m - 2) / W) as integer
    let mutable mmask = ~(0 as Word)
    {
        let mbits = (log_m - 1) & (W - 1)
        if mbits != 0 {
            mmask = (1 << mbits) - 1
        }
    }
    if i > mtop {
        i = mtop
    }
    let mutable advance = false
    z = z.set_word(1)
    while i >= 0 {
        let mutable yi = y[i]
        if i == mtop {
            yi &= mmask
        }
        {
            let mutable j = 0
            while j < W {
                if advance {
                    zz = zz.sqr(stk, z)
                    (zz, z) = (z, zz)
                    z = z.trunc(z, log_m)
                    zz = zz.sqr(stk, z)
                    (zz, z) = (z, zz)
                    z = z.trunc(z, log_m)
                    zz = zz.sqr(stk, z)
                    (zz, z) = (z, zz)
                    z = z.trunc(z, log_m)
                    zz = zz.sqr(stk, z)
                    (zz, z) = (z, zz)
                    z = z.trunc(z, log_m)
                }
                zz = zz.mul_inner(stk, z, powers[yi >> (W - N)])
                (zz, z) = (z, zz)
                z = z.trunc(z, log_m)
                yi <<= N
                advance = true
                j += N
            }
        }
        i -= 1
    }
    return z.norm()
}

// Nat.exp_nn_montgomery calculates x**y mod m using a fixed, 4-bit window.
// Uses Montgomery representation.
function (mutable z: Nat).exp_nn_montgomery(stk: &Stack, mutable x: Nat, y: Nat, m: Nat) -> Nat {
    let num_words = m.length()
    if x.length() > num_words {
        (_, x) = (nil as Nat).div(stk, nil, x, m)
    }
    if x.length() < num_words {
        let rr = Nat::with_length(num_words)
        rr.copy_from(x)
        x = rr
    }
    let mutable k0 = 2 - m[0]
    let mutable t = m[0] - 1
    {
        let mutable i = 1
        while i < W {
            t *= t
            k0 *= t + 1
            i <<= 1
        }
    }
    k0 = -k0
    let mutable rr_1 = (nil as Nat).set_word(1)
    let mutable zz = (nil as Nat).lsh(rr_1, (2 * num_words * W) as uint)
    (_, rr_1) = (nil as Nat).div(stk, rr_1, zz, m)
    if rr_1.length() < num_words {
        zz = zz.make(num_words)
        zz.copy_from(rr_1)
        rr_1 = zz
    }
    let mutable one = Nat::with_length(num_words)
    one[0] = 1
    const N = 4
    let mutable powers: [Nat; 1 << N] = ([Nat; 16])::zero()
    powers[0] = powers[0].montgomery(one, rr_1, m, k0, num_words)
    powers[1] = powers[1].montgomery(x, rr_1, m, k0, num_words)
    {
        let mutable i = 2
        while i < 1 << N {
            powers[i] = powers[i].montgomery(powers[i - 1], powers[1], m, k0, num_words)
            i += 1
        }
    }
    z = z.make(num_words)
    z.copy_from(powers[0])
    zz = zz.make(num_words)
    {
        let mutable i = y.length() - 1
        while i >= 0 {
            let mutable yi = y[i]
            {
                let mutable j = 0
                while j < W {
                    if i != y.length() - 1 or j != 0 {
                        zz = zz.montgomery(z, z, m, k0, num_words)
                        z = z.montgomery(zz, zz, m, k0, num_words)
                        zz = zz.montgomery(z, z, m, k0, num_words)
                        z = z.montgomery(zz, zz, m, k0, num_words)
                    }
                    zz = zz.montgomery(z, powers[yi >> (W - N)], m, k0, num_words)
                    (z, zz) = (zz, z)
                    yi <<= N
                    j += N
                }
            }
            i -= 1
        }
    }
    zz = zz.montgomery(z, one, m, k0, num_words)
    if zz.cmp(m) >= 0 {
        zz = zz.sub(zz, m)
        if zz.cmp(m) >= 0 {
            (_, zz) = (nil as Nat).div(stk, nil, zz, m)
        }
    }
    return zz.norm()
}

// Nat.bytes writes the value of z into buf using big-endian encoding.
// The value of z is encoded in the slice buf[i:]. If the value of z
// cannot be represented in buf, bytes panics. The number i of unused
// bytes at the beginning of buf is returned as result.
function (z: Nat).bytes(mutable buf: [byte]) -> integer {
    let mutable i: integer = 0
    i = buf.length()
    for d in z {
        {
            let mutable j = 0
            while j < S {
                i -= 1
                if i >= 0 {
                    buf[i] = d as byte
                } else if d as byte != 0 {
                    panic("math/big: buffer too small to fit value")
                }
                d >>= 8
                j += 1
            }
        }
    }
    if i < 0 {
        i = 0
    }
    while i < buf.length() and buf[i] == 0 {
        i += 1
    }
    return i
}

//x:linkname big_endian_word math/big.bigEndianWord
// big_endian_word returns the contents of buf interpreted as a big-endian encoded Word value.
function big_endian_word(buf: [byte]) -> Word {
    if W == 64 {
        return byteorder::be_uint64(buf) as Word
    }
    return byteorder::be_uint32(buf) as Word
}

// Nat.set_bytes interprets buf as the bytes of a big-endian unsigned
// integer, sets z to that value, and returns z.
function (mutable z: Nat).set_bytes(buf: [byte]) -> Nat {
    z = z.make((buf.length() + S - 1) / S)
    let mutable i = buf.length()
    {
        let mutable k = 0
        while i >= S {
            z[k] = big_endian_word(buf[i - S..<i])
            i -= S
            k += 1
        }
    }
    if i > 0 {
        let mutable d: Word = 0
        {
            let mutable s = 0 as uint
            while i > 0 {
                d |= (buf[i - 1] as Word) << s
                i -= 1
                s += 8
            }
        }
        z[z.length() - 1] = d
    }
    return z.norm()
}

// Nat.sqrt sets z = ⌊√x⌋
// The caller may pass stk == nil to request that sqrt obtain and release one itself.
function (mutable z: Nat).sqrt(mutable stk: &Stack, x: Nat) -> Nat {
    if x.cmp(nat_one) <= 0 {
        return z.set(x)
    }
    if alias(z, x) {
        z = nil
    }
    if stk == nil {
        stk = get_stack()
        defer stk.free()
    }
    let mutable z1: Nat = nil
    let mutable z2: Nat = nil
    z1 = z
    z1 = z1.set_uint64(1)
    z1 = z1.lsh(z1, ((x.bit_len() + 1) as uint) / 2)
    {
        let mutable n = 0
        loop {
            (z2, _) = z2.div(stk, nil, x, z1)
            z2 = z2.add(z2, z1)
            z2 = z2.rsh(z2, 1)
            if z2.cmp(z1) >= 0 {
                if n & 1 == 0 {
                    return z1
                }
                return z.set(z1)
            }
            (z1, z2) = (z2, z1)
            n += 1
        }
    }
}

// Nat.sub_mod2_n returns z = (x - y) mod 2ⁿ.
function (mutable z: Nat).sub_mod2_n(mutable x: Nat, mutable y: Nat, n: uint) -> Nat {
    if x.bit_len() as uint > n {
        if alias(z, x) {
            x = x.trunc(x, n)
        } else {
            x = (nil as Nat).trunc(x, n)
        }
    }
    if y.bit_len() as uint > n {
        if alias(z, y) {
            y = y.trunc(y, n)
        } else {
            y = (nil as Nat).trunc(y, n)
        }
    }
    if x.cmp(y) >= 0 {
        return z.sub(x, y)
    }
    z = z.sub(y, x)
    while (z.length() as uint) * W < n {
        z = z.appending(0)
    }
    for i in 0..<z.length() {
        z[i] = ~z[i]
    }
    z = z.trunc(z, n)
    return z.add(z, nat_one)
}
