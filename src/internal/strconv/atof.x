// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atof.go
module strconv

struct FloatInfo {
    mantbits: uint,
    expbits: uint,
    bias: integer,
}

let mutable float32info = FloatInfo { mantbits: FLOAT32_MANT_BITS, expbits: FLOAT32_EXP_BITS, bias: FLOAT32_BIAS }

let mutable float64info = FloatInfo { mantbits: FLOAT64_MANT_BITS, expbits: FLOAT64_EXP_BITS, bias: FLOAT64_BIAS }

let optimize = true

// common_prefix_len_ignore_case returns the length of the common
// prefix of s and prefix, with the character case of s ignored.
// The prefix argument must be all lower-case.
function common_prefix_len_ignore_case(s: string, prefix: string) -> integer {
    let n = min(prefix.length(), s.length())
    {
        let mutable i = 0
        while i < n {
            let mutable c = s[i]
            if 'A' <= c and c <= 'Z' {
                c += 'a' - 'A'
            }
            if c != prefix[i] {
                return i
            }
            i += 1
        }
    }
    return n
}

// special returns the floating-point value for the special,
// possibly signed floating-point representations inf, infinity,
// and NaN. The result is ok if a prefix of s contains one
// of these representations and n is the length of that prefix.
// The character case is ignored.
function special(mutable s: string) -> (float, integer, boolean) {
    if s.length() == 0 {
        return (0, 0, false)
    }
    let mutable sign = 1
    let mutable nsign = 0
    when s[0] is {
        '+' | '-' => {
            if s[0] == '-' {
                sign = -1
            }
            nsign = 1
            s = s[1..]
            {
                let mutable n = common_prefix_len_ignore_case(s, "infinity")
                if 3 < n and n < 8 {
                    n = 3
                }
                if n == 3 or n == 8 {
                    return (inf(sign), nsign + n, true)
                }
            }
        }
        'i' | 'I' => {
            let mutable n = common_prefix_len_ignore_case(s, "infinity")
            if 3 < n and n < 8 {
                n = 3
            }
            if n == 3 or n == 8 {
                return (inf(sign), nsign + n, true)
            }
        }
        'n' | 'N' => {
            if common_prefix_len_ignore_case(s, "nan") == 3 {
                return (nan(), 3, true)
            }
        }
    }
    return (0, 0, false)
}

function (mutable b: &Decimal).set(s: string) -> boolean {
    let mutable ok: boolean = false
    let mutable i = 0
    b.neg = false
    b.trunc = false
    if i >= s.length() {
        return ok
    }
    when s[i] is {
        '+' => {
            i += 1
        }
        '-' => {
            i += 1
            b.neg = true
        }
    }
    let mutable sawdot = false
    let mutable sawdigits = false
    while i < s.length() {
        when {
            s[i] == '_' => {
                i += 1
                continue
            }
            s[i] == '.' => {
                if sawdot {
                    return ok
                }
                sawdot = true
                b.dp = b.nd
                i += 1
                continue
            }
            '0' <= s[i] and s[i] <= '9' => {
                sawdigits = true
                if s[i] == '0' and b.nd == 0 {
                    b.dp -= 1
                    i += 1
                    continue
                }
                if b.nd < b.d.length() {
                    b.d[b.nd] = s[i]
                    b.nd += 1
                } else if s[i] != '0' {
                    b.trunc = true
                }
                i += 1
                continue
            }
        }
        break
        i += 1
    }
    if not sawdigits {
        return ok
    }
    if not sawdot {
        b.dp = b.nd
    }
    if i < s.length() and lower(s[i]) == 'e' {
        i += 1
        if i >= s.length() {
            return ok
        }
        let mutable esign = 1
        when s[i] is {
            '+' => {
                i += 1
            }
            '-' => {
                i += 1
                esign = -1
            }
        }
        if i >= s.length() or s[i] < '0' or s[i] > '9' {
            return ok
        }
        let mutable e = 0
        while i < s.length() and (('0' <= s[i] and s[i] <= '9') or s[i] == '_') {
            if s[i] == '_' {
                i += 1
                continue
            }
            if e < 10000 {
                e = e * 10 + (s[i] as integer) - '0'
            }
            i += 1
        }
        b.dp += e * esign
    }
    if i != s.length() {
        return ok
    }
    ok = true
    return ok
}

// read_float reads a decimal or hexadecimal mantissa and exponent from a float
// string representation in s; the number may be followed by other characters.
// readFloat reports the number of bytes consumed (i), and whether the number
// is valid (ok).
function read_float(s: string) -> (uint64, integer, boolean, boolean, boolean, integer, boolean) {
    let mutable mantissa: uint64 = 0
    let mutable exp: integer = 0
    let mutable neg: boolean = false
    let mutable trunc: boolean = false
    let mutable hex: boolean = false
    let mutable i: integer = 0
    let mutable ok: boolean = false
    let mutable underscores = false
    if i >= s.length() {
        return (mantissa, exp, neg, trunc, hex, i, ok)
    }
    when s[i] is {
        '+' => {
            i += 1
        }
        '-' => {
            i += 1
            neg = true
        }
    }
    let mutable base = 10 as uint64
    let mutable max_mant_digits = 19
    let mutable exp_char = 'e' as byte
    if i + 2 < s.length() and s[i] == '0' and lower(s[i + 1]) == 'x' {
        base = 16
        max_mant_digits = 16
        i += 2
        exp_char = 'p'
        hex = true
    }
    let mutable sawdot = false
    let mutable sawdigits = false
    let mutable nd = 0
    let mutable nd_mant = 0
    let mutable dp = 0
    label 'loop:
    while i < s.length() {
        {
            let c = s[i]
            when {
                c == '_' => {
                    underscores = true
                    i += 1
                    continue
                }
                c == '.' => {
                    if sawdot {
                        break 'loop
                    }
                    sawdot = true
                    dp = nd
                    i += 1
                    continue
                }
                '0' <= c and c <= '9' => {
                    sawdigits = true
                    if c == '0' and nd == 0 {
                        dp -= 1
                        i += 1
                        continue
                    }
                    nd += 1
                    if nd_mant < max_mant_digits {
                        mantissa *= base
                        mantissa += (c - '0') as uint64
                        nd_mant += 1
                    } else if c != '0' {
                        trunc = true
                    }
                    i += 1
                    continue
                }
                base == 16 and 'a' <= lower(c) and lower(c) <= 'f' => {
                    sawdigits = true
                    nd += 1
                    if nd_mant < max_mant_digits {
                        mantissa *= 16
                        mantissa += (lower(c) - 'a' + 10) as uint64
                        nd_mant += 1
                    } else {
                        trunc = true
                    }
                    i += 1
                    continue
                }
            }
        }
        break
        i += 1
    }
    if not sawdigits {
        return (mantissa, exp, neg, trunc, hex, i, ok)
    }
    if not sawdot {
        dp = nd
    }
    if base == 16 {
        dp *= 4
        nd_mant *= 4
    }
    if i < s.length() and lower(s[i]) == exp_char {
        i += 1
        if i >= s.length() {
            return (mantissa, exp, neg, trunc, hex, i, ok)
        }
        let mutable esign = 1
        when s[i] is {
            '+' => {
                i += 1
            }
            '-' => {
                i += 1
                esign = -1
            }
        }
        if i >= s.length() or s[i] < '0' or s[i] > '9' {
            return (mantissa, exp, neg, trunc, hex, i, ok)
        }
        let mutable e = 0
        while i < s.length() and (('0' <= s[i] and s[i] <= '9') or s[i] == '_') {
            if s[i] == '_' {
                underscores = true
                i += 1
                continue
            }
            if e < 10000 {
                e = e * 10 + (s[i] as integer) - '0'
            }
            i += 1
        }
        dp += e * esign
    } else if base == 16 {
        return (mantissa, exp, neg, trunc, hex, i, ok)
    }
    if mantissa != 0 {
        exp = dp - nd_mant
    }
    if underscores and not underscore_ok(s[..<i]) {
        return (mantissa, exp, neg, trunc, hex, i, ok)
    }
    ok = true
    return (mantissa, exp, neg, trunc, hex, i, ok)
}

// decimal power of ten to binary power of two.
let powtab = [1, 3, 6, 9, 13, 16, 19, 23, 26]

function (mutable d: &Decimal).float_bits(flt: &FloatInfo) -> (uint64, boolean) {
    let mutable overflow: boolean = false
    let mutable exp: integer = 0
    let mutable mant: uint64 = 0
    if d.nd == 0 {
        mant = 0
        exp = flt.bias
        jump 'out
    }
    if d.dp > 310 {
        jump 'overflow
    }
    if d.dp < -330 {
        mant = 0
        exp = flt.bias
        jump 'out
    }
    exp = 0
    while d.dp > 0 {
        let mutable n: integer = 0
        if d.dp >= powtab.length() {
            n = 27
        } else {
            n = powtab[d.dp]
        }
        d.shift(-n)
        exp += n
    }
    while d.dp < 0 or (d.dp == 0 and d.d[0] < '5') {
        let mutable n: integer = 0
        if -d.dp >= powtab.length() {
            n = 27
        } else {
            n = powtab[-d.dp]
        }
        d.shift(n)
        exp -= n
    }
    exp -= 1
    if exp < flt.bias + 1 {
        let n = flt.bias + 1 - exp
        d.shift(-n)
        exp += n
    }
    if exp - flt.bias >= (1 << flt.expbits) - 1 {
        jump 'overflow
    }
    d.shift((1 + flt.mantbits) as integer)
    mant = d.rounded_integer()
    if mant == 2 << flt.mantbits {
        mant >>= 1
        exp += 1
        if exp - flt.bias >= (1 << flt.expbits) - 1 {
            jump 'overflow
        }
    }
    if mant & (1 << flt.mantbits) == 0 {
        exp = flt.bias
    }
    jump 'out
    label 'overflow:
    mant = 0
    exp = (1 << flt.expbits) - 1 + flt.bias
    overflow = true
    label 'out:
    let mutable bits = mant & (((1 as uint64) << flt.mantbits) - 1)
    bits |= (((exp - flt.bias) & ((1 << flt.expbits) - 1)) as uint64) << flt.mantbits
    if d.neg {
        bits |= 1 << flt.mantbits << flt.expbits
    }
    return (bits, overflow)
}

// Exact powers of 10.
let float64pow10 = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16,
    1e17, 1e18, 1e19, 1e20, 1e21, 1e22
]

let float32pow10: [float32] = [1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10]

// If possible to convert decimal representation to 64-bit float f exactly,
// entirely in floating-point math, do so, avoiding the expense of decimalToFloatBits.
// Three common cases:
// value is exact integer
// value is exact integer * exact power of ten
// value is exact integer / exact power of ten
// These all produce potentially inexact but correctly rounded answers.
function atof64exact(mantissa: uint64, mutable exp: integer, neg: boolean) -> (float, boolean) {
    let mutable f: float = 0.0
    let ok: boolean = false
    if mantissa >> float64info.mantbits != 0 {
        return (f, ok)
    }
    f = mantissa as float
    if neg {
        f = -f
    }
    when {
        exp == 0 => {
            return (f, true)
        }
        exp > 0 and exp <= 15 + 22 => {
            if exp > 22 {
                f *= float64pow10[exp - 22]
                exp = 22
            }
            if f > 1e15 or f < -1e15 {
                return (f, ok)
            }
            return (f * float64pow10[exp], true)
        }
        exp < 0 and exp >= -22 => {
            return (f / float64pow10[-exp], true)
        }
    }
    return (f, ok)
}

// If possible to compute mantissa*10^exp to 32-bit float f exactly,
// entirely in floating-point math, do so, avoiding the machinery above.
function atof32exact(mantissa: uint64, mutable exp: integer, neg: boolean) -> (float32, boolean) {
    let mutable f: float32 = 0.0
    let ok: boolean = false
    if mantissa >> FLOAT32_MANT_BITS != 0 {
        return (f, ok)
    }
    f = mantissa as float32
    if neg {
        f = -f
    }
    when {
        exp == 0 => {
            return (f, true)
        }
        exp > 0 and exp <= 7 + 10 => {
            if exp > 10 {
                f *= float32pow10[exp - 10]
                exp = 10
            }
            if f > 1e7 or f < -1e7 {
                return (f, ok)
            }
            return (f * float32pow10[exp], true)
        }
        exp < 0 and exp >= -10 => {
            return (f / float32pow10[-exp], true)
        }
    }
    return (f, ok)
}

// atof_hex converts the hex floating-point string s
// to a rounded float32 or float64 value (depending on flt==&float32info or flt==&float64info)
// and returns it as a float64.
// The string s has already been parsed into a mantissa, exponent, and sign (neg==true for negative).
// If trunc is true, trailing non-zero bits have been omitted from the mantissa.
function atof_hex(s: string, flt: &FloatInfo, mutable mantissa: uint64, mutable exp: integer, neg: boolean, trunc: boolean) -> (float, Error) {
    let max_exp = (1 << flt.expbits) + flt.bias - 2
    let min_exp = flt.bias + 1
    exp += flt.mantbits as integer
    while mantissa != 0 and mantissa >> (flt.mantbits + 2) == 0 {
        mantissa <<= 1
        exp -= 1
    }
    if trunc {
        mantissa |= 1
    }
    while mantissa >> (1 + flt.mantbits + 2) != 0 {
        mantissa = (mantissa >> 1) | (mantissa & 1)
        exp += 1
    }
    while mantissa > 1 and exp < min_exp - 2 {
        mantissa = (mantissa >> 1) | (mantissa & 1)
        exp += 1
    }
    let mutable round = mantissa & 3
    mantissa >>= 2
    round |= mantissa & 1
    exp += 2
    if round == 3 {
        mantissa += 1
        if mantissa == 1 << (1 + flt.mantbits) {
            mantissa >>= 1
            exp += 1
        }
    }
    if mantissa >> flt.mantbits == 0 {
        exp = flt.bias
    }
    let mutable err: Error = nil
    if exp > max_exp {
        mantissa = 1 << flt.mantbits
        exp = max_exp + 1
        err = ERR_RANGE
    }
    let mutable bits = mantissa & ((1 << flt.mantbits) - 1)
    bits |= (((exp - flt.bias) & ((1 << flt.expbits) - 1)) as uint64) << flt.mantbits
    if neg {
        bits |= 1 << flt.mantbits << flt.expbits
    }
    if flt == &float32info {
        return (float32frombits(bits as uint32) as float, err)
    }
    return (float64frombits(bits), err)
}

const FN_PARSE_FLOAT = "ParseFloat"

function atof32(s: string) -> (float32, integer, Error) {
    let mutable f: float32 = 0.0
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let (val, n, ok) = special(s)
        if ok {
            return (val as float32, n, nil)
        }
    }
    let mutable d: uint64 = 0
    let mutable p: integer = 0
    let mutable neg: boolean = false
    let mutable trunc: boolean = false
    let mutable hex: boolean = false
    let mutable ok: boolean = false
    (d, p, neg, trunc, hex, n, ok) = read_float(s)
    if not ok {
        return (0, n, ERR_SYNTAX)
    }
    if hex {
        let (f, err) = atof_hex(s[..<n], &float32info, d, p, neg, trunc)
        return (f as float32, n, err)
    }
    if optimize {
        let sign = bool2<uint32>(neg) << 31
        if d == 0 {
            return (float32frombits(sign | 0), n, nil)
        }
        if p > 40 {
            return (float32frombits(sign | (0xff << 23)), n, ERR_RANGE)
        }
        if p < -70 {
            return (float32frombits(sign | 0), n, nil)
        }
        if not trunc {
            {
                let (f, ok) = atof32exact(d, p, neg)
                if ok {
                    return (f, n, nil)
                }
            }
        }
        let (f, err) = parse_float32(d, p, sign)
        if not trunc {
            return (f, n, err)
        }
        let (f1, _) = parse_float32(d + 1, p, sign)
        if f == f1 {
            return (f, n, err)
        }
    }
    let mutable dec = Decimal {}
    if not dec.set(s[..<n]) {
        return (0, n, ERR_SYNTAX)
    }
    let (b, ovf) = dec.float_bits(&float32info)
    f = float32frombits(b as uint32)
    if ovf {
        err = ERR_RANGE
    }
    return (f, n, err)
}

function atof64(s: string) -> (float, integer, Error) {
    let mutable f: float = 0.0
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        let (val, n, ok) = special(s)
        if ok {
            return (val, n, nil)
        }
    }
    let mutable d: uint64 = 0
    let mutable p: integer = 0
    let mutable neg: boolean = false
    let mutable trunc: boolean = false
    let mutable hex: boolean = false
    let mutable ok: boolean = false
    (d, p, neg, trunc, hex, n, ok) = read_float(s)
    if not ok {
        return (0, n, ERR_SYNTAX)
    }
    if hex {
        let (f, err) = atof_hex(s[..<n], &float64info, d, p, neg, trunc)
        return (f, n, err)
    }
    if optimize {
        let sign = bool2<uint64>(neg) << 63
        if d == 0 {
            return (float64frombits(sign | 0), n, nil)
        }
        if p > 310 {
            return (float64frombits(sign | (0x7ff << 52)), n, ERR_RANGE)
        }
        if p < -345 {
            return (float64frombits(sign | 0), n, nil)
        }
        if not trunc {
            {
                let (f, ok) = atof64exact(d, p, neg)
                if ok {
                    return (f, n, nil)
                }
            }
        }
        let (f, err) = parse_float64(d, p, sign)
        if not trunc {
            return (f, n, err)
        }
        let (f1, _) = parse_float64(d + 1, p, sign)
        if f == f1 {
            return (f, n, err)
        }
    }
    let mutable dec = Decimal {}
    if not dec.set(s[..<n]) {
        return (0, n, ERR_SYNTAX)
    }
    let (b, ovf) = dec.float_bits(&float64info)
    f = float64frombits(b)
    if ovf {
        err = ERR_RANGE
    }
    return (f, n, err)
}

// parse_float converts the string s to a floating-point number
// with the precision specified by bitSize: 32 for float32, or 64 for float64.
// When bitSize=32, the result still has type float64, but it will be
// convertible to float32 without changing its value.
// ParseFloat accepts decimal and hexadecimal floating-point numbers
// as defined by the Go syntax for [floating-point literals].
// If s is well-formed and near a valid floating-point number,
// ParseFloat returns the nearest floating-point number rounded
// using IEEE754 unbiased rounding.
// (Parsing a hexadecimal floating-point value only rounds when
// there are more bits in the hexadecimal representation than
// will fit in the mantissa.)
// The errors that ParseFloat returns have concrete type *NumError
// and include err.Num = s.
// If s is not syntactically well-formed, ParseFloat returns err.Err = ErrSyntax.
// If s is syntactically well-formed but is more than 1/2 ULP
// away from the largest floating point number of the given size,
// ParseFloat returns f = ±Inf, err.Err = ErrRange.
// ParseFloat recognizes the string "NaN", and the (possibly signed) strings "Inf" and "Infinity"
// as their respective special floating point values. It ignores case when matching.
// [floating-point literals]: https://go.dev/ref/spec#Floating-point_literals
export function parse_float(s: string, bit_size: integer) -> (float, Error) {
    let (f, n, err) = parse_float_prefix(s, bit_size)
    if n != s.length() {
        return (0, ERR_SYNTAX)
    }
    return (f, err)
}

function parse_float_prefix(s: string, bit_size: integer) -> (float, integer, Error) {
    if bit_size == 32 {
        let (f, n, err) = atof32(s)
        return (f as float, n, err)
    }
    return atof64(s)
}
