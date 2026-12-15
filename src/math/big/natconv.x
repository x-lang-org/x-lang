// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements nat-to-string conversion functions.

// X 0.0.1 — src/math/big/natconv.x
module big

import errors
import fmt
import io
import math
import math.bits
import slices
import sync
import unsafe as _

const DIGITS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

// MAX_BASE is the largest number base accepted for string conversions.
export const MAX_BASE = 10 + ('z' - 'a' + 1) + ('Z' - 'A' + 1)

const MAX_BASE_SMALL = 10 + ('z' - 'a' + 1)

//x:linkname max_pow math/big.maxPow
// max_pow returns (b**n, n) such that b**n is the largest power b**n <= _M.
// For instance maxPow(10) == (1e19, 19) for 19 decimal digits in a 64bit Word.
// In other words, at most n digits in base b fit into a Word.
// TODO(gri) replace this with a table, generated at build time.
function max_pow(b: Word) -> (Word, integer) {
    let mutable p: Word = 0
    let mutable n: integer = 0
    (p, n) = (b, 1)
    {
        let max = M / b
        while p <= max {
            p *= b
            n += 1
        }
    }
    return (p, n)
}

// pow returns x**n for n > 0, and 1 otherwise.
function pow(mutable x: Word, mutable n: integer) -> Word {
    let mutable p: Word = 0
    p = 1
    while n > 0 {
        if n & 1 != 0 {
            p *= x
        }
        x *= x
        n >>= 1
    }
    return p
}

//x:linkname err_no_digits math/big.errNoDigits
let err_no_digits = errors::new("number has no digits")

//x:linkname err_inval_sep math/big.errInvalSep
let err_inval_sep = errors::new("'_' must separate successive digits")

// Nat.scan_inner scans the number corresponding to the longest possible prefix
// from r representing an unsigned number in a given conversion base.
// scan returns the corresponding natural number res, the actual base b,
// a digit count, and a read or syntax error err, if any.
// For base 0, an underscore character “_” may appear between a base
// prefix and an adjacent digit, and between successive digits; such
// underscores do not change the value of the number, or the returned
// digit count. Incorrect placement of underscores is reported as an
// error if there are no other errors. If base != 0, underscores are
// not recognized and thus terminate scanning like any other character
// that is not a valid radix point or digit.
// number    = mantissa | prefix pmantissa .
// prefix    = "0" [ "b" | "B" | "o" | "O" | "x" | "X" ] .
// mantissa  = digits "." [ digits ] | digits | "." digits .
// pmantissa = [ "_" ] digits "." [ digits ] | [ "_" ] digits | "." digits .
// digits    = digit { [ "_" ] digit } .
// digit     = "0" ... "9" | "a" ... "z" | "A" ... "Z" .
// Unless fracOk is set, the base argument must be 0 or a value between
// 2 and MaxBase. If fracOk is set, the base argument must be one of
// 0, 2, 8, 10, or 16. Providing an invalid base argument leads to a run-
// time panic.
// For base 0, the number prefix determines the actual base: A prefix of
// “0b” or “0B” selects base 2, “0o” or “0O” selects base 8, and
// “0x” or “0X” selects base 16. If fracOk is false, a “0” prefix
// (immediately followed by digits) selects base 8 as well. Otherwise,
// the selected base is 10 and no prefix is accepted.
// If fracOk is set, a period followed by a fractional part is permitted.
// The result value is computed as if there were no period present; and
// the count value is used to determine the fractional part.
// For bases <= 36, lower and upper case letters are considered the same:
// The letters 'a' to 'z' and 'A' to 'Z' represent digit values 10 to 35.
// For bases > 36, the upper case letters 'A' to 'Z' represent the digit
// values 36 to 61.
// A result digit count > 0 corresponds to the number of (non-prefix) digits
// parsed. A digit count <= 0 indicates the presence of a period (if fracOk
// is set, only), and -count is the number of fractional digits found.
// In this case, the actual value of the scanned number is res * b**count.
function (mutable z: Nat).scan_inner(r: io::ByteScanner, base: integer, mutable frac_ok: boolean) -> (Nat, integer, integer, Error) {
    let mutable res: Nat = nil
    let mutable b: integer = 0
    let mutable count: integer = 0
    let mutable err: Error = nil
    let base_ok = base == 0 or (not frac_ok and 2 <= base and base <= MAX_BASE) or (frac_ok and (base == 2 or base == 8 or base == 10 or base == 16))
    if not base_ok {
        panic(fmt::sprintf("invalid number base %d", base))
    }
    let mutable prev = '.'
    let mutable inval_sep = false
    let (mutable ch, _re_0_1) = r.read_byte()
    err = _re_0_1
    let mutable prefix: integer = 0
    (b, prefix) = (base, 0)
    if base == 0 {
        b = 10
        if err == nil and ch == '0' {
            prev = '0'
            count = 1
            (ch, err) = r.read_byte()
            if err == nil {
                when ch is {
                    'b' | 'B' => {
                        (b, prefix) = (2, 'b')
                    }
                    'o' | 'O' => {
                        (b, prefix) = (8, 'o')
                    }
                    'x' | 'X' => {
                        (b, prefix) = (16, 'x')
                    }
                    _ => {
                        if not frac_ok {
                            (b, prefix) = (8, '0')
                        }
                    }
                }
                if prefix != 0 {
                    count = 0
                    if prefix != '0' {
                        (ch, err) = r.read_byte()
                    }
                }
            }
        }
    }
    z = z[..<0]
    let b1 = b as Word
    let mutable bn: Word = 0
    let mutable n: integer = 0
    when b is {
        2 => {
            n = W
        }
        4 => {
            n = W / 2
        }
        16 => {
            n = W / 4
        }
        _ => {
            (bn, n) = max_pow(b1)
        }
    }
    let mutable di = 0 as Word
    let mutable i = 0
    let mutable dp = -1
    while err == nil {
        if ch == '.' and frac_ok {
            frac_ok = false
            if prev == '_' {
                inval_sep = true
            }
            prev = '.'
            dp = count
        } else if ch == '_' and base == 0 {
            if prev != '0' {
                inval_sep = true
            }
            prev = '_'
        } else {
            let mutable d1: Word = 0
            when {
                '0' <= ch and ch <= '9' => {
                    d1 = (ch - '0') as Word
                }
                'a' <= ch and ch <= 'z' => {
                    d1 = (ch - 'a' + 10) as Word
                }
                'A' <= ch and ch <= 'Z' => {
                    if b <= MAX_BASE_SMALL {
                        d1 = (ch - 'A' + 10) as Word
                    } else {
                        d1 = (ch - 'A' + MAX_BASE_SMALL) as Word
                    }
                }
                _ => {
                    d1 = MAX_BASE + 1
                }
            }
            if d1 >= b1 {
                r.unread_byte()
                break
            }
            prev = '0'
            count += 1
            di = di * b1 + d1
            i += 1
            if i == n {
                if bn == 0 {
                    z = z.appending(di)
                } else {
                    z = z.mul_add_ww(z, bn, di)
                }
                di = 0
                i = 0
            }
        }
        (ch, err) = r.read_byte()
    }
    if err == io::eof {
        err = nil
    }
    if err == nil and (inval_sep or prev == '_') {
        err = err_inval_sep
    }
    if count == 0 {
        if prefix == '0' {
            return (z[..<0], 10, 1, err)
        }
        err = err_no_digits
    }
    if bn == 0 {
        if i > 0 {
            z = z.appending(di * pow(b1, n - i))
        }
        slices::reverse(z)
        z = z.norm()
        if i > 0 {
            z = z.rsh(z, ((n - i) as uint) * ((W / n) as uint))
        }
    } else {
        if i > 0 {
            z = z.mul_add_ww(z, pow(b1, i), di)
        }
    }
    res = z
    if dp >= 0 {
        count = dp - count
    }
    return (res, b, count, err)
}

// Nat.utoa converts x to an ASCII representation in the given base;
// base must be between 2 and MaxBase, inclusive.
function (x: Nat).utoa(base: integer) -> [byte] {
    return x.itoa(false, base)
}

// Nat.itoa is like utoa but it prepends a '-' if neg && x != 0.
function (x: Nat).itoa(neg: boolean, base: integer) -> [byte] {
    if base < 2 or base > MAX_BASE {
        panic("invalid base")
    }
    if x.length() == 0 {
        return "0" as [byte]
    }
    let mutable i = (((x.bit_len() as float) / math::log2(base as float)) as integer) + 1
    if neg {
        i += 1
    }
    let mutable s = ([byte])::with_length(i)
    {
        let b = base as Word
        if b == b & -b {
            let shift = bits::trailing_zeros(b as uint) as uint
            let mask = ((1 << shift) - 1) as Word
            let mutable w = x[0]
            let mutable nbits = W as uint
            {
                let mutable k = 1
                while k < x.length() {
                    while nbits >= shift {
                        i -= 1
                        s[i] = DIGITS[w & mask]
                        w >>= shift
                        nbits -= shift
                    }
                    if nbits == 0 {
                        w = x[k]
                        nbits = W
                    } else {
                        w |= x[k] << nbits
                        i -= 1
                        s[i] = DIGITS[w & mask]
                        w = x[k] >> (shift - nbits)
                        nbits = W - (shift - nbits)
                    }
                    k += 1
                }
            }
            while w != 0 {
                i -= 1
                s[i] = DIGITS[w & mask]
                w >>= shift
            }
        } else {
            let mutable stk = get_stack()
            defer stk.free()
            let (bb, ndigits) = max_pow(b)
            let table = divisors(stk, x.length(), b, ndigits, bb)
            let q = (nil as Nat).set(x)
            q.convert_words(stk, s, b, ndigits, bb, table)
            i = 0
            while s[i] == '0' {
                i += 1
            }
        }
    }
    if neg {
        i -= 1
        s[i] = '-'
    }
    return s[i..]
}

// Convert words of q to base b digits in s. If q is large, it is recursively "split in half"
// by nat/nat division using tabulated divisors. Otherwise, it is converted iteratively using
// repeated nat/Word division.
// The iterative method processes n Words by n divW() calls, each of which visits every Word in the
// incrementally shortened q for a total of n + (n-1) + (n-2) ... + 2 + 1, or n(n+1)/2 divW()'s.
// Recursive conversion divides q by its approximate square root, yielding two parts, each half
// the size of q. Using the iterative method on both halves means 2 * (n/2)(n/2 + 1)/2 divW()'s
// plus the expensive long div(). Asymptotically, the ratio is favorable at 1/2 the divW()'s, and
// is made better by splitting the subblocks recursively. Best is to split blocks until one more
// split would take longer (because of the nat/nat div()) than the twice as many divW()'s of the
// iterative approach. This threshold is represented by leafSize. Benchmarking of leafSize in the
// range 2..64 shows that values of 8 and 16 work well, with a 4x speedup at medium lengths and
// ~30x for 20000 digits. Use nat_test.go's BenchmarkLeafSize tests to optimize leafSize for
// specific hardware.
function (mutable q: Nat).convert_words(stk: &Stack, mutable s: [byte], b: Word, ndigits: integer, bb: Word, table: [Divisor]) {
    if table != nil {
        let mutable r: Nat = nil
        let mutable index = table.length() - 1
        while q.length() > leaf_size {
            let max_length = q.bit_len()
            let min_length = max_length >> 1
            while index > 0 and table[index - 1].nbits > min_length {
                index -= 1
            }
            if table[index].nbits >= max_length and table[index].bbb.cmp(q) >= 0 {
                index -= 1
                if index < 0 {
                    panic("internal inconsistency")
                }
            }
            (q, r) = q.div(stk, r, q, table[index].bbb)
            let h = s.length() - table[index].ndigits
            r.convert_words(stk, s[h..], b, ndigits, bb, table[0..<index])
            s = s[..<h]
        }
    }
    let mutable i = s.length()
    let mutable r: Word = 0
    if b == 10 {
        while q.length() > 0 {
            (q, r) = q.div_w(q, bb)
            {
                let mutable j = 0
                while j < ndigits and i > 0 {
                    i -= 1
                    let t = r / 10
                    s[i] = '0' + ((r - t * 10) as byte)
                    r = t
                    j += 1
                }
            }
        }
    } else {
        while q.length() > 0 {
            (q, r) = q.div_w(q, bb)
            {
                let mutable j = 0
                while j < ndigits and i > 0 {
                    i -= 1
                    s[i] = DIGITS[r % b]
                    r /= b
                    j += 1
                }
            }
        }
    }
    while i > 0 {
        i -= 1
        s[i] = '0'
    }
}

//x:linkname leaf_size math/big.leafSize
// Split blocks greater than leafSize Words (or set to 0 to disable recursive conversion)
// Benchmark and configure leafSize using: go test -bench="Leaf"
// 8 and 16 effective on 3.0 GHz Xeon "Clovertown" CPU (128 byte cache lines)
// 8 and 16 effective on 2.66 GHz Core 2 Duo "Penryn" CPU
let leaf_size: integer = 8

struct Divisor {
    bbb: Nat,
    nbits: integer,
    ndigits: integer,
}

//x:linkname cache_base10 math/big.cacheBase10
let mutable cache_base10: struct { export mutex: sync::Mutex, table: [Divisor; 64] }

// Nat.exp_ww computes x**y
function (z: Nat).exp_ww(stk: &Stack, x: Word, y: Word) -> Nat {
    return z.exp_nn(stk, (nil as Nat).set_word(x), (nil as Nat).set_word(y), nil, false)
}

// construct table of powers of bb*leafSize to use in subdivisions.
function divisors(stk: &Stack, m: integer, b: Word, ndigits: integer, bb: Word) -> [Divisor] {
    if leaf_size == 0 or m <= leaf_size {
        return nil
    }
    let mutable k = 1
    {
        let mutable words = leaf_size
        while words < m >> 1 and k < cache_base10.table.length() {
            k += 1
            words <<= 1
        }
    }
    let mutable table: [Divisor] = nil
    if b == 10 {
        cache_base10.mutex.lock()
        table = cache_base10.table[0..<k]
    } else {
        table = ([Divisor])::with_length(k)
    }
    if table[k - 1].ndigits == 0 {
        let mutable larger: Nat = nil
        {
            let mutable i = 0
            while i < k {
                if table[i].ndigits == 0 {
                    if i == 0 {
                        table[0].bbb = (nil as Nat).exp_ww(stk, bb, leaf_size as Word)
                        table[0].ndigits = ndigits * leaf_size
                    } else {
                        table[i].bbb = (nil as Nat).sqr(stk, table[i - 1].bbb)
                        table[i].ndigits = 2 * table[i - 1].ndigits
                    }
                    larger = (nil as Nat).set(table[i].bbb)
                    while mul_add_vww(larger, larger, b, 0) == 0 {
                        table[i].bbb = table[i].bbb.set(larger)
                        table[i].ndigits += 1
                    }
                    table[i].nbits = table[i].bbb.bit_len()
                }
                i += 1
            }
        }
    }
    if b == 10 {
        cache_base10.mutex.unlock()
    }
    return table
}
