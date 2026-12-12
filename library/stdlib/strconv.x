module std.strconv

import std.platform.c
import std.errors
import std.unicode
import std.unicode.utf8

// Package strconv implements conversions to and from string representations
// of basic data types.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/strconv/{atoi.go, internal_itoa.go, atof.go, ftoa_old.go,
//                      decimal.go, quote.go, number.go, isprint.go}
// API map:
//   IntSize                              -> strconv_IntSize
//   ErrRange, ErrSyntax                  -> strconv_ErrRange, strconv_ErrSyntax
//   ParseBool/FormatBool                 -> parse_bool/format_bool
//   ParseInt/ParseUint/Atoi              -> parse_int/parse_uint/atoi
//   FormatInt/FormatUint/Itoa            -> format_int/format_uint/itoa
//   ParseFloat/FormatFloat               -> parse_float/format_float
//   Quote/QuoteToASCII/QuoteToGraphic    -> quote/quote_to_ascii/quote_to_graphic
//   QuoteRune/QuoteRuneToASCII/...Graphic-> quote_rune/quote_rune_to_ascii/...
//   CanBackquote                         -> can_backquote
//   Unquote/UnquoteChar/QuotedPrefix     -> unquote/unquote_char/quoted_prefix
//   IsPrint/IsGraphic                    -> is_print/is_graphic
//
// Deviations:
//   * Go returns (T, error); X has no tuples, so the Parse functions return a
//     result class (strconv_IntResult, strconv_FloatResult, strconv_BoolResult,
//     strconv_StringResult, strconv_CharResult) whose `err` field is null on
//     success.
//   * Errors are errors_Error values carrying Go's NumError text
//     ("strconv.ParseInt: parsing \"x\": invalid syntax").
//   * AppendInt/AppendUint/AppendFloat/AppendQuote* are deferred: X byte
//     slices ([integer] arrays) have not been specified yet.
//   * ParseComplex/FormatComplex/AppendComplex are deferred (no complex type).
//   * Float formatting always uses the multi-precision decimal path
//     (optimize=false in Go).  Ryu is only an optimization and both paths are
//     required to agree, so the output is identical.
//   * bitSize 32 rounds through a software float32 step (the toolchain has no
//     float32 cast); shortest formatting then uses mantbits=23 exactly like Go.
//   * IsPrint falls back to std.unicode for code points outside Latin-1; that
//     package currently covers ASCII/Latin-1/Greek/Cyrillic only, so printable
//     CJK and other tables are reported as non-printable (see DEFERRED.md).

export const strconv_IntSize: integer = 64

export let strconv_ErrRange = errors_Error("value out of range")
export let strconv_ErrSyntax = errors_Error("invalid syntax")

const strconv_min_int: integer = (0 - 9223372036854775807) - 1
const strconv_lowerhex: string = "0123456789abcdef"
const strconv_upperhex: string = "0123456789ABCDEF"
const strconv_digits: string = "0123456789abcdefghijklmnopqrstuvwxyz"

// ---- result classes -------------------------------------------------------

export class strconv_IntResult {
    public let mutable value: integer
    public let mutable err: errors_Error
    public new(v: integer, e: errors_Error) {
        this.value = v
        this.err = e
    }
}

export class strconv_FloatResult {
    public let mutable value: float
    public let mutable err: errors_Error
    public new(v: float, e: errors_Error) {
        this.value = v
        this.err = e
    }
}

export class strconv_BoolResult {
    public let mutable value: boolean
    public let mutable err: errors_Error
    public new(v: boolean, e: errors_Error) {
        this.value = v
        this.err = e
    }
}

export class strconv_StringResult {
    public let mutable value: string
    public let mutable err: errors_Error
    public new(v: string, e: errors_Error) {
        this.value = v
        this.err = e
    }
}

export class strconv_CharResult {
    public let mutable value: integer
    public let mutable multibyte: boolean
    public let mutable tail: string
    public let mutable err: errors_Error
    public new(v: integer, m: boolean, t: string, e: errors_Error) {
        this.value = v
        this.multibyte = m
        this.tail = t
        this.err = e
    }
}

class strconv_SpecialResult {
    public let mutable f: float
    public let mutable n: integer
    public let mutable ok: boolean
    public new(f: float, n: integer, ok: boolean) {
        this.f = f
        this.n = n
        this.ok = ok
    }
}

class strconv_ReadFloat {
    public let mutable mantissa: integer
    public let mutable exp: integer
    public let mutable neg: boolean
    public let mutable trunc: boolean
    public let mutable hex: boolean
    public let mutable i: integer
    public let mutable ok: boolean
    public new() {
        this.mantissa = 0
        this.exp = 0
        this.neg = false
        this.trunc = false
        this.hex = false
        this.i = 0
        this.ok = false
    }
}

class strconv_UnquoteResult {
    public let mutable value: string
    public let mutable rem: string
    public let mutable err: errors_Error
    public new(v: string, r: string, e: errors_Error) {
        this.value = v
        this.rem = r
        this.err = e
    }
}

// ---- string builder -------------------------------------------------------

class strconv_Builder {
    public let mutable data: *()
    public let mutable at: integer
    public let mutable cap: integer
    public new(capacity: integer) {
        if capacity < 16 {
            capacity = 16
        }
        this.data = c.calloc(capacity, 1)
        this.at = 0
        this.cap = capacity
    }
    function grow() {
        this.cap = this.cap * 2
        this.data = c.realloc(this.data, this.cap)
    }
    function putb(b: integer) {
        if this.at + 1 >= this.cap {
            this.grow()
        }
        c.memset(((this.data as integer) + this.at) as *(), b & 0xFF, 1)
        this.at = this.at + 1
    }
    function puts(text: string) {
        let n = string_length(text)
        if n > 0 {
            while this.at + n + 1 > this.cap {
                this.grow()
            }
            c.memcpy(((this.data as integer) + this.at) as *(), text as *(), n)
            this.at = this.at + n
        }
    }
    function text() -> string {
        if this.at + 1 > this.cap {
            this.grow()
        }
        c.memset(((this.data as integer) + this.at) as *(), 0, 1)
        return this.data as string
    }
}

// ---- byte helpers ---------------------------------------------------------

function strconv_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function strconv_lower(c: integer) -> integer {
    return c | 32
}

// Logical right shift for emulating unsigned 64-bit values.
function strconv_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// Unsigned comparison on 64-bit bit patterns.
function strconv_u_lt(a: integer, b: integer) -> boolean {
    return (a ^ strconv_min_int) < (b ^ strconv_min_int)
}

function strconv_u_ge(a: integer, b: integer) -> boolean {
    return !strconv_u_lt(a, b)
}

function strconv_u_gt(a: integer, b: integer) -> boolean {
    return strconv_u_lt(b, a)
}

// Unsigned division and remainder for a 64-bit bit pattern, positive divisor.
// Returns [quotient, remainder] as bit patterns.
function strconv_u_divmod(a: integer, b: integer) -> [integer] {
    let out: [integer] = []
    if b == 0 {
        out.push(0)
        out.push(0)
        return out
    }
    let hi = strconv_lshr(a, 32) & 4294967295
    let lo = a & 4294967295
    let q_hi = hi / b
    let r_hi = hi % b
    let cur = r_hi * 4294967296 + lo
    let q_lo = cur / b
    let r_lo = cur % b
    out.push((q_hi << 32) | q_lo)
    out.push(r_lo)
    return out
}

function strconv_u_div(a: integer, b: integer) -> integer {
    let qr = strconv_u_divmod(a, b)
    return qr[0]
}

// Convert a 64-bit unsigned bit pattern to the nearest float64.
function strconv_u_to_float(u: integer) -> float {
    if u >= 0 {
        return u as float
    }
    let hi = strconv_lshr(u, 32) & 4294967295
    let lo = u & 4294967295
    return (hi as float) * 4294967296.0 + (lo as float)
}

// Sign-extend a 32-bit int written by the host C library (frexp's exponent)
// to a 64-bit X integer.  libc stores an int, which is only 32 bits wide.
function strconv_se32(v: integer) -> integer {
    let low = v & 4294967295
    let hi = (low >> 16) & 65535
    return low - (hi & 32768) * 131072
}

function strconv_float_bits(x: float) -> integer {
    let u: integer = 0
    c.memcpy(address_of(u), address_of(x), 8)
    return u
}

function strconv_pos_inf() -> float {
    return c.ldexp(1.0, 10000)
}

function strconv_nan() -> float {
    return strconv_pos_inf() - strconv_pos_inf()
}

function strconv_signed_zero(neg: boolean) -> float {
    let z = 0.0
    if neg {
        return -z
    }
    return z
}

// ---- errors ---------------------------------------------------------------

function strconv_num_error(fn: string, num: string, reason: errors_Error) -> errors_Error {
    if reason == null {
        return null
    }
    return errors_Error("strconv." + fn + ": parsing " + strconv_quote(num) + ": " + reason.message)
}

// ---- bool -----------------------------------------------------------------

export function strconv_parse_bool(s: string) -> strconv_BoolResult {
    if s == "1" || s == "t" || s == "T" || s == "TRUE" || s == "true" || s == "True" {
        return strconv_BoolResult(true, null)
    }
    if s == "0" || s == "f" || s == "F" || s == "FALSE" || s == "false" || s == "False" {
        return strconv_BoolResult(false, null)
    }
    return strconv_BoolResult(false, strconv_num_error("ParseBool", s, strconv_ErrSyntax))
}

export function strconv_format_bool(b: boolean) -> string {
    if b {
        return "true"
    }
    return "false"
}

// ---- integer parsing ------------------------------------------------------

// underscoreOK reports whether the underscores in s are allowed.
function strconv_underscore_ok(s: string) -> boolean {
    let n = string_length(s)
    let start = 0
    if n >= 1 && (strconv_byte(s, 0) == 45 || strconv_byte(s, 0) == 43) {
        start = 1
    }
    let i = 0
    let saw = 94
    let hex = false
    if n - start >= 2 && strconv_byte(s, start) == 48 {
        let c1 = strconv_lower(strconv_byte(s, start + 1))
        if c1 == 98 || c1 == 111 || c1 == 120 {
            i = 2
            saw = 48
            hex = c1 == 120
        }
    }
    while start + i < n {
        let c = strconv_byte(s, start + i)
        if (c >= 48 && c <= 57) || (hex && strconv_lower(c) >= 97 && strconv_lower(c) <= 102) {
            saw = 48
            i = i + 1
        } else if c == 95 {
            if saw != 48 {
                return false
            }
            saw = 95
            i = i + 1
        } else {
            if saw == 95 {
                return false
            }
            saw = 33
            i = i + 1
        }
    }
    return saw != 95
}

// strconv_parse_uint_raw returns the value and a *reason* error (ErrRange,
// ErrSyntax, or a fresh "invalid base N"/"invalid bit size N" message).
function strconv_parse_uint_raw(orig: string, s: string, base: integer, bit_size: integer) -> strconv_IntResult {
    let n = string_length(s)
    if n == 0 {
        return strconv_IntResult(0, strconv_ErrSyntax)
    }
    let base0 = base == 0
    let s0 = orig
    if !(base >= 2 && base <= 36) {
        if base == 0 {
            base = 10
            if strconv_byte(s, 0) == 48 {
                if n >= 3 && strconv_lower(strconv_byte(s, 1)) == 98 {
                    base = 2
                    s = s.substring(2, n)
                    n = n - 2
                } else if n >= 3 && strconv_lower(strconv_byte(s, 1)) == 111 {
                    base = 8
                    s = s.substring(2, n)
                    n = n - 2
                } else if n >= 3 && strconv_lower(strconv_byte(s, 1)) == 120 {
                    base = 16
                    s = s.substring(2, n)
                    n = n - 2
                } else {
                    base = 8
                    s = s.substring(1, n)
                    n = n - 1
                }
            }
        } else {
            return strconv_IntResult(0, errors_Error("invalid base " + strconv_format_int(base, 10)))
        }
    }
    if bit_size == 0 {
        bit_size = 64
    } else if bit_size < 0 || bit_size > 64 {
        return strconv_IntResult(0, errors_Error("invalid bit size " + strconv_format_int(bit_size, 10)))
    }

    let max_val = 0 - 1
    if bit_size < 64 {
        max_val = (1 << bit_size) - 1
    }
    let cutoff = strconv_u_div(0 - 1, base) + 1

    let underscores = false
    let acc = 0
    let i = 0
    while i < n {
        let c = strconv_byte(s, i)
        let d = 0
        let is_digit = false
        if c == 95 && base0 {
            underscores = true
            i = i + 1
            continue
        } else if c >= 48 && c <= 57 {
            d = c - 48
            is_digit = true
        } else {
            let lc = strconv_lower(c)
            if lc >= 97 && lc <= 122 {
                d = lc - 97 + 10
                is_digit = true
            }
        }
        if !is_digit {
            return strconv_IntResult(0, strconv_ErrSyntax)
        }
        if d >= base {
            return strconv_IntResult(0, strconv_ErrSyntax)
        }
        if strconv_u_ge(acc, cutoff) {
            return strconv_IntResult(max_val, strconv_ErrRange)
        }
        acc = acc * base
        let n1 = acc + d
        if strconv_u_lt(n1, acc) || strconv_u_gt(n1, max_val) {
            return strconv_IntResult(max_val, strconv_ErrRange)
        }
        acc = n1
        i = i + 1
    }
    if underscores && !strconv_underscore_ok(s0) {
        return strconv_IntResult(0, strconv_ErrSyntax)
    }
    return strconv_IntResult(acc, null)
}

function strconv_parse_int_raw(orig: string, base: integer, bit_size: integer) -> strconv_IntResult {
    let n = string_length(orig)
    if n == 0 {
        return strconv_IntResult(0, strconv_ErrSyntax)
    }
    let neg = false
    let s = orig
    let c0 = strconv_byte(s, 0)
    if c0 == 43 {
        s = s.substring(1, n)
    } else if c0 == 45 {
        s = s.substring(1, n)
        neg = true
    }
    let ur = strconv_parse_uint_raw(orig, s, base, bit_size)
    if ur.err != null && !(ur.err == strconv_ErrRange) {
        return strconv_IntResult(0, ur.err)
    }
    if bit_size == 0 {
        bit_size = 64
    }
    let cutoff = 1 << (bit_size - 1)
    if !neg && strconv_u_ge(ur.value, cutoff) {
        return strconv_IntResult(cutoff - 1, strconv_ErrRange)
    }
    if neg && strconv_u_gt(ur.value, cutoff) {
        return strconv_IntResult(0 - cutoff, strconv_ErrRange)
    }
    let v = ur.value
    if neg {
        v = 0 - v
    }
    return strconv_IntResult(v, null)
}

export function strconv_parse_uint(s: string, base: integer, bit_size: integer) -> strconv_IntResult {
    let r = strconv_parse_uint_raw(s, s, base, bit_size)
    return strconv_IntResult(r.value, strconv_num_error("ParseUint", s, r.err))
}

export function strconv_parse_int(s: string, base: integer, bit_size: integer) -> strconv_IntResult {
    let r = strconv_parse_int_raw(s, base, bit_size)
    return strconv_IntResult(r.value, strconv_num_error("ParseInt", s, r.err))
}

export function strconv_atoi(s: string) -> strconv_IntResult {
    let n = string_length(s)
    if n > 0 && n < 19 {
        let neg = false
        let i = 0
        let c0 = strconv_byte(s, 0)
        if c0 == 45 || c0 == 43 {
            neg = c0 == 45
            i = 1
            if n < 2 {
                return strconv_IntResult(0, strconv_num_error("Atoi", s, strconv_ErrSyntax))
            }
        }
        let v = 0
        let ok = true
        let j = i
        while j < n {
            let d = strconv_byte(s, j) - 48
            if d < 0 || d > 9 {
                ok = false
                break
            }
            v = v * 10 + d
            j = j + 1
        }
        if !ok {
            return strconv_IntResult(0, strconv_num_error("Atoi", s, strconv_ErrSyntax))
        }
        if neg {
            v = 0 - v
        }
        return strconv_IntResult(v, null)
    }
    let r = strconv_parse_int_raw(s, 10, 0)
    return strconv_IntResult(r.value, strconv_num_error("Atoi", s, r.err))
}

// ---- integer formatting ---------------------------------------------------

export function strconv_format_uint(u: integer, base: integer) -> string {
    if base < 2 || base > 36 {
        return ""
    }
    let b = strconv_Builder(24)
    if u == 0 {
        b.putb(48)
        return b.text()
    }
    let buf: [integer] = []
    let x = u
    loop {
        if x == 0 {
            break
        }
        let qr = strconv_u_divmod(x, base)
        buf.push(qr[1])
        x = qr[0]
    }
    let i = buf.length() - 1
    while i >= 0 {
        b.putb(strconv_byte(strconv_digits, buf[i]))
        i = i - 1
    }
    return b.text()
}

export function strconv_format_int(i: integer, base: integer) -> string {
    if base < 2 || base > 36 {
        return ""
    }
    if i < 0 {
        return "-" + strconv_format_uint(0 - i, base)
    }
    return strconv_format_uint(i, base)
}

export function strconv_itoa(i: integer) -> string {
    return strconv_format_int(i, 10)
}

// ---- multi-precision decimal (port of src/strconv/decimal.go) -------------

class strconv_Decimal {
    public let mutable d: [integer]
    public let mutable nd: integer
    public let mutable dp: integer
    public let mutable neg: boolean
    public let mutable trunc: boolean
    public new() {
        let zeros: [integer] = []
        let i = 0
        while i < 800 {
            zeros.push(0)
            i = i + 1
        }
        this.d = zeros
        this.nd = 0
        this.dp = 0
        this.neg = false
        this.trunc = false
    }
}

const strconv_max_shift: integer = 60

const strconv_leftcheat_delta: [integer] = [
    0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 6, 6, 6, 7,
    7, 7, 7, 8, 8, 8, 9, 9, 9, 10, 10, 10, 10, 11, 11, 11, 12, 12, 12, 13,
    13, 13, 13, 14, 14, 14, 15, 15, 15, 16, 16, 16, 16, 17, 17, 17, 18, 18, 18, 19
]

const strconv_leftcheat_cutoff: [string] = [
    "",
    "5",
    "25",
    "125",
    "625",
    "3125",
    "15625",
    "78125",
    "390625",
    "1953125",
    "9765625",
    "48828125",
    "244140625",
    "1220703125",
    "6103515625",
    "30517578125",
    "152587890625",
    "762939453125",
    "3814697265625",
    "19073486328125",
    "95367431640625",
    "476837158203125",
    "2384185791015625",
    "11920928955078125",
    "59604644775390625",
    "298023223876953125",
    "1490116119384765625",
    "7450580596923828125",
    "37252902984619140625",
    "186264514923095703125",
    "931322574615478515625",
    "4656612873077392578125",
    "23283064365386962890625",
    "116415321826934814453125",
    "582076609134674072265625",
    "2910383045673370361328125",
    "14551915228366851806640625",
    "72759576141834259033203125",
    "363797880709171295166015625",
    "1818989403545856475830078125",
    "9094947017729282379150390625",
    "45474735088646411895751953125",
    "227373675443232059478759765625",
    "1136868377216160297393798828125",
    "5684341886080801486968994140625",
    "28421709430404007434844970703125",
    "142108547152020037174224853515625",
    "710542735760100185871124267578125",
    "3552713678800500929355621337890625",
    "17763568394002504646778106689453125",
    "88817841970012523233890533447265625",
    "444089209850062616169452667236328125",
    "2220446049250313080847263336181640625",
    "11102230246251565404236316680908203125",
    "55511151231257827021181583404541015625",
    "277555756156289135105907917022705078125",
    "1387778780781445675529539585113525390625",
    "6938893903907228377647697925567626953125",
    "34694469519536141888238489627838134765625",
    "173472347597680709441192448139190673828125",
    "867361737988403547205962240695953369140625"
]

const strconv_powtab: [integer] = [1, 3, 6, 9, 13, 16, 19, 23, 26]

function strconv_decimal_trim(a: strconv_Decimal) {
    while a.nd > 0 && a.d[a.nd - 1] == 0 {
        a.nd = a.nd - 1
    }
    if a.nd == 0 {
        a.dp = 0
    }
    return
}

function strconv_decimal_assign(a: strconv_Decimal, v: integer) {
    let buf: [integer] = []
    let x = v
    loop {
        if x == 0 {
            break
        }
        let qr = strconv_u_divmod(x, 10)
        buf.push(qr[1])
        x = qr[0]
    }
    a.nd = 0
    let i = buf.length() - 1
    while i >= 0 {
        a.d[a.nd] = buf[i]
        a.nd = a.nd + 1
        i = i - 1
    }
    a.dp = a.nd
    strconv_decimal_trim(a)
}

function strconv_decimal_right_shift(a: strconv_Decimal, k: integer) {
    let r = 0
    let w = 0
    let n = 0
    loop {
        if strconv_lshr(n, k) != 0 {
            break
        }
        if r >= a.nd {
            if n == 0 {
                a.nd = 0
                return
            }
            loop {
                if strconv_lshr(n, k) != 0 {
                    break
                }
                n = n * 10
                r = r + 1
            }
            break
        }
        let cv = a.d[r]
        n = n * 10 + cv
        r = r + 1
    }
    a.dp = a.dp - (r - 1)
    let mask = (1 << k) - 1
    while r < a.nd {
        let cv = a.d[r]
        let dig = strconv_lshr(n, k)
        n = n & mask
        a.d[w] = dig
        w = w + 1
        n = n * 10 + cv
        r = r + 1
    }
    while n != 0 {
        let dig = strconv_lshr(n, k)
        n = n & mask
        if w < 800 {
            a.d[w] = dig
            w = w + 1
        } else if dig > 0 {
            a.trunc = true
        }
        n = n * 10
    }
    a.nd = w
    strconv_decimal_trim(a)
}

function strconv_prefix_is_less_than(a: strconv_Decimal, s: string) -> boolean {
    let n = string_length(s)
    let i = 0
    while i < n {
        if i >= a.nd {
            return true
        }
        let sd = strconv_byte(s, i) - 48
        if a.d[i] != sd {
            return a.d[i] < sd
        }
        i = i + 1
    }
    return false
}

function strconv_decimal_left_shift(a: strconv_Decimal, k: integer) {
    let delta = strconv_leftcheat_delta[k]
    if strconv_prefix_is_less_than(a, strconv_leftcheat_cutoff[k]) {
        delta = delta - 1
    }
    let r = a.nd - 1
    let w = a.nd + delta
    let n = 0
    while r >= 0 {
        n = n + (a.d[r] << k)
        let qr = strconv_u_divmod(n, 10)
        let quo = qr[0]
        let rem = qr[1]
        w = w - 1
        if w < 800 {
            a.d[w] = rem
        } else if rem != 0 {
            a.trunc = true
        }
        n = quo
        r = r - 1
    }
    while n != 0 {
        let qr = strconv_u_divmod(n, 10)
        let quo = qr[0]
        let rem = qr[1]
        w = w - 1
        if w < 800 {
            a.d[w] = rem
        } else if rem != 0 {
            a.trunc = true
        }
        n = quo
    }
    a.nd = a.nd + delta
    if a.nd >= 800 {
        a.nd = 800
    }
    a.dp = a.dp + delta
    strconv_decimal_trim(a)
}

function strconv_decimal_shift(a: strconv_Decimal, k: integer) {
    if a.nd == 0 {
        return
    }
    if k > 0 {
        while k > strconv_max_shift {
            strconv_decimal_left_shift(a, strconv_max_shift)
            k = k - strconv_max_shift
        }
        strconv_decimal_left_shift(a, k)
    } else if k < 0 {
        while k < 0 - strconv_max_shift {
            strconv_decimal_right_shift(a, strconv_max_shift)
            k = k + strconv_max_shift
        }
        strconv_decimal_right_shift(a, 0 - k)
    }
    return
}

function strconv_decimal_should_round_up(a: strconv_Decimal, nd: integer) -> boolean {
    if nd < 0 || nd >= a.nd {
        return false
    }
    if a.d[nd] == 5 && nd + 1 == a.nd {
        if a.trunc {
            return true
        }
        return nd > 0 && (a.d[nd - 1] % 2) != 0
    }
    return a.d[nd] >= 5
}

function strconv_decimal_round_down(a: strconv_Decimal, nd: integer) {
    if nd < 0 || nd >= a.nd {
        return
    }
    a.nd = nd
    strconv_decimal_trim(a)
}

function strconv_decimal_round_up(a: strconv_Decimal, nd: integer) {
    if nd < 0 || nd >= a.nd {
        return
    }
    let i = nd - 1
    while i >= 0 {
        if a.d[i] < 9 {
            a.d[i] = a.d[i] + 1
            a.nd = i + 1
            return
        }
        i = i - 1
    }
    a.d[0] = 1
    a.nd = 1
    a.dp = a.dp + 1
}

function strconv_decimal_round(a: strconv_Decimal, nd: integer) {
    if nd < 0 || nd >= a.nd {
        return
    }
    if strconv_decimal_should_round_up(a, nd) {
        strconv_decimal_round_up(a, nd)
    } else {
        strconv_decimal_round_down(a, nd)
    }
    return
}

function strconv_decimal_rounded_integer(a: strconv_Decimal) -> integer {
    if a.dp > 20 {
        return 0 - 1
    }
    let v = 0
    let i = 0
    while i < a.dp && i < a.nd {
        v = v * 10 + a.d[i]
        i = i + 1
    }
    while i < a.dp {
        v = v * 10
        i = i + 1
    }
    if strconv_decimal_should_round_up(a, a.dp) {
        v = v + 1
    }
    return v
}

// decimal.set parses a decimal floating-point literal (sign included).
function strconv_decimal_set(b: strconv_Decimal, s: string) -> boolean {
    let n = string_length(s)
    let i = 0
    b.neg = false
    b.trunc = false
    b.nd = 0
    b.dp = 0
    if i >= n {
        return false
    }
    let c0 = strconv_byte(s, i)
    if c0 == 43 {
        i = i + 1
    } else if c0 == 45 {
        i = i + 1
        b.neg = true
    }
    let nd = 0
    let sawdot = false
    let sawdigits = false
    loop {
        if i >= n {
            break
        }
        let cv = strconv_byte(s, i)
        if cv == 95 {
            i = i + 1
        } else if cv == 46 {
            if sawdot {
                return false
            }
            sawdot = true
            b.dp = nd
            i = i + 1
        } else if cv >= 48 && cv <= 57 {
            sawdigits = true
            if cv == 48 && b.nd == 0 {
                b.dp = b.dp - 1
                i = i + 1
            } else {
                nd = nd + 1
                if b.nd < 800 {
                    b.d[b.nd] = cv - 48
                    b.nd = b.nd + 1
                } else if cv != 48 {
                    b.trunc = true
                }
                i = i + 1
            }
        } else {
            break
        }
    }
    if !sawdigits {
        return false
    }
    if !sawdot {
        b.dp = nd
    }
    if i < n && strconv_lower(strconv_byte(s, i)) == 101 {
        i = i + 1
        if i >= n {
            return false
        }
        let esign = 1
        let ec = strconv_byte(s, i)
        if ec == 43 {
            i = i + 1
        } else if ec == 45 {
            i = i + 1
            esign = 0 - 1
        }
        if i >= n || strconv_byte(s, i) < 48 || strconv_byte(s, i) > 57 {
            return false
        }
        let e = 0
        loop {
            if i >= n {
                break
            }
            let d = strconv_byte(s, i)
            if d == 95 {
                i = i + 1
            } else if d >= 48 && d <= 57 {
                if e < 10000 {
                    e = e * 10 + (d - 48)
                }
                i = i + 1
            } else {
                break
            }
        }
        b.dp = b.dp + e * esign
    }
    if i != n {
        return false
    }
    return true
}

// decimal.floatBits returns [bits, overflow] for the given float format.
function strconv_decimal_float_bits(d: strconv_Decimal, mantbits: integer, expbits: integer, bias: integer) -> [integer] {
    let exp = 0
    let mant = 0
    let overflow = 0
    if d.nd == 0 {
        mant = 0
        exp = bias
    } else if d.dp > 310 {
        mant = 0
        exp = (1 << expbits) - 1 + bias
        overflow = 1
    } else if d.dp < 0 - 330 {
        mant = 0
        exp = bias
    } else {
        exp = 0
        while d.dp > 0 {
            let n = 27
            if d.dp < 9 {
                n = strconv_powtab[d.dp]
            }
            strconv_decimal_shift(d, 0 - n)
            exp = exp + n
        }
        while d.nd > 0 && (d.dp < 0 || (d.dp == 0 && d.d[0] < 5)) {
            let n = 27
            let ndp = 0 - d.dp
            if ndp < 9 {
                n = strconv_powtab[ndp]
            }
            strconv_decimal_shift(d, n)
            exp = exp - n
        }
        exp = exp - 1
        if exp < bias + 1 {
            let n = bias + 1 - exp
            strconv_decimal_shift(d, 0 - n)
            exp = exp + n
        }
        if exp - bias >= (1 << expbits) - 1 {
            mant = 0
            exp = (1 << expbits) - 1 + bias
            overflow = 1
        } else {
            strconv_decimal_shift(d, 1 + mantbits)
            mant = strconv_decimal_rounded_integer(d)
            if mant == 2 << mantbits {
                mant = strconv_lshr(mant, 1)
                exp = exp + 1
                if exp - bias >= (1 << expbits) - 1 {
                    mant = 0
                    exp = (1 << expbits) - 1 + bias
                    overflow = 1
                }
            }
            if overflow == 0 && (mant & (1 << mantbits)) == 0 {
                exp = bias
            }
        }
    }
    let bits = mant & ((1 << mantbits) - 1)
    bits = bits | (((exp - bias) & ((1 << expbits) - 1)) << mantbits)
    if d.neg {
        bits = bits | ((1 << mantbits) << expbits)
    }
    let out: [integer] = []
    out.push(bits)
    out.push(overflow)
    return out
}

function strconv_bits_to_float(bits: integer, mantbits: integer, expbits: integer, bias: integer) -> float {
    let sign = strconv_lshr(bits, mantbits + expbits) & 1
    let efield = strconv_lshr(bits, mantbits) & ((1 << expbits) - 1)
    let mant = bits & ((1 << mantbits) - 1)
    let val = 0.0
    if efield == (1 << expbits) - 1 {
        if mant != 0 {
            val = strconv_nan()
        } else {
            val = strconv_pos_inf()
        }
    } else if efield == 0 {
        val = c.ldexp(strconv_u_to_float(mant), 1 + bias - mantbits)
    } else {
        val = c.ldexp(strconv_u_to_float(mant | (1 << mantbits)), efield + bias - mantbits)
    }
    if sign != 0 {
        val = 0.0 - val
    }
    return val
}

// ---- float parsing --------------------------------------------------------

function strconv_common_prefix_ignore_case(s: string, prefix: string) -> integer {
    let n = string_length(s)
    let m = string_length(prefix)
    if m < n {
        n = m
    }
    let i = 0
    while i < n {
        let c = strconv_byte(s, i)
        if c >= 65 && c <= 90 {
            c = c + 32
        }
        if c != strconv_byte(prefix, i) {
            return i
        }
        i = i + 1
    }
    return n
}

function strconv_special(s: string) -> strconv_SpecialResult {
    let n = string_length(s)
    if n == 0 {
        return strconv_SpecialResult(0.0, 0, false)
    }
    let sign = 1
    let nsign = 0
    let c = strconv_byte(s, 0)
    let check_inf = false
    if c == 43 || c == 45 {
        if c == 45 {
            sign = 0 - 1
        }
        nsign = 1
        s = s.substring(1, n)
        n = n - 1
        check_inf = true
    } else if strconv_lower(c) == 105 {
        check_inf = true
    } else if strconv_lower(c) == 110 {
        if strconv_common_prefix_ignore_case(s, "nan") == 3 {
            return strconv_SpecialResult(strconv_nan(), 3, true)
        }
        return strconv_SpecialResult(0.0, 0, false)
    } else {
        return strconv_SpecialResult(0.0, 0, false)
    }
    let p = strconv_common_prefix_ignore_case(s, "infinity")
    if 3 < p && p < 8 {
        p = 3
    }
    if p == 3 || p == 8 {
        let inf = strconv_pos_inf()
        if sign < 0 {
            inf = 0.0 - inf
        }
        return strconv_SpecialResult(inf, nsign + p, true)
    }
    return strconv_SpecialResult(0.0, 0, false)
}

function strconv_read_float(s: string) -> strconv_ReadFloat {
    let rf = strconv_ReadFloat()
    let n = string_length(s)
    let i = 0
    if i >= n {
        rf.i = i
        return rf
    }
    let c0 = strconv_byte(s, i)
    if c0 == 43 {
        i = i + 1
    } else if c0 == 45 {
        i = i + 1
        rf.neg = true
    }
    let base = 10
    let max_mant_digits = 19
    let exp_char = 101
    if i + 2 < n && strconv_byte(s, i) == 48 && strconv_lower(strconv_byte(s, i + 1)) == 120 {
        base = 16
        max_mant_digits = 16
        i = i + 2
        exp_char = 112
        rf.hex = true
    }
    let sawdot = false
    let sawdigits = false
    let underscores = false
    let nd = 0
    let nd_mant = 0
    let dp = 0
    let mantissa = 0
    loop {
        if i >= n {
            break
        }
        let cv = strconv_byte(s, i)
        if cv >= 48 && cv <= 57 {
            sawdigits = true
            if cv == 48 && nd == 0 {
                dp = dp - 1
                i = i + 1
            } else {
                nd = nd + 1
                if nd_mant < max_mant_digits {
                    mantissa = mantissa * base + (cv - 48)
                    nd_mant = nd_mant + 1
                } else if cv != 48 {
                    rf.trunc = true
                }
                i = i + 1
            }
        } else if base == 16 && strconv_lower(cv) >= 97 && strconv_lower(cv) <= 102 {
            sawdigits = true
            nd = nd + 1
            if nd_mant < max_mant_digits {
                mantissa = mantissa * 16 + (strconv_lower(cv) - 97 + 10)
                nd_mant = nd_mant + 1
            } else {
                rf.trunc = true
            }
            i = i + 1
        } else if cv == 46 {
            if sawdot {
                break
            }
            sawdot = true
            dp = nd
            i = i + 1
        } else if cv == 95 {
            underscores = true
            i = i + 1
        } else {
            break
        }
    }
    rf.i = i
    if !sawdigits {
        return rf
    }
    if !sawdot {
        dp = nd
    }
    if base == 16 {
        dp = dp * 4
        nd_mant = nd_mant * 4
    }
    let exp = 0
    if i < n && strconv_lower(strconv_byte(s, i)) == exp_char {
        i = i + 1
        if i >= n {
            rf.i = i
            return rf
        }
        let esign = 1
        let ec = strconv_byte(s, i)
        if ec == 43 {
            i = i + 1
        } else if ec == 45 {
            i = i + 1
            esign = 0 - 1
        }
        if i >= n || strconv_byte(s, i) < 48 || strconv_byte(s, i) > 57 {
            rf.i = i
            return rf
        }
        let e = 0
        loop {
            if i >= n {
                break
            }
            let d = strconv_byte(s, i)
            if d == 95 {
                underscores = true
                i = i + 1
            } else if d >= 48 && d <= 57 {
                if e < 10000 {
                    e = e * 10 + (d - 48)
                }
                i = i + 1
            } else {
                break
            }
        }
        dp = dp + e * esign
    } else if base == 16 {
        rf.i = i
        return rf
    }
    if mantissa != 0 {
        exp = dp - nd_mant
    }
    if underscores && !strconv_underscore_ok(s.substring(0, i)) {
        rf.i = i
        return rf
    }
    rf.mantissa = mantissa
    rf.exp = exp
    rf.ok = true
    rf.i = i
    return rf
}

// atofHex converts a parsed hexadecimal float to the target format.
function strconv_atof_hex(bit_size: integer, rf: strconv_ReadFloat) -> strconv_FloatResult {
    let mantbits = 52
    let expbits = 11
    let bias = 0 - 1023
    if bit_size == 32 {
        mantbits = 23
        expbits = 8
        bias = 0 - 127
    }
    let max_exp = (1 << expbits) + bias - 2
    let min_exp = bias + 1
    let exp = rf.exp + mantbits
    let mantissa = rf.mantissa
    let trunc = rf.trunc
    while mantissa != 0 && strconv_lshr(mantissa, mantbits + 2) == 0 {
        mantissa = mantissa << 1
        exp = exp - 1
    }
    if trunc {
        mantissa = mantissa | 1
    }
    while strconv_lshr(mantissa, 1 + mantbits + 2) != 0 {
        mantissa = strconv_lshr(mantissa, 1) | (mantissa & 1)
        exp = exp + 1
    }
    while mantissa > 1 && exp < min_exp - 2 {
        mantissa = strconv_lshr(mantissa, 1) | (mantissa & 1)
        exp = exp + 1
    }
    let round = mantissa & 3
    mantissa = strconv_lshr(mantissa, 2)
    if (round | (mantissa & 1)) == 3 {
        mantissa = mantissa + 1
        if mantissa == 1 << (1 + mantbits) {
            mantissa = strconv_lshr(mantissa, 1)
            exp = exp + 1
        }
    }
    exp = exp + 2
    if strconv_lshr(mantissa, mantbits) == 0 {
        exp = bias
    }
    let range_err = false
    if exp > max_exp {
        mantissa = 1 << mantbits
        exp = max_exp + 1
        range_err = true
    }
    let bits = (mantissa & ((1 << mantbits) - 1)) | (((exp - bias) & ((1 << expbits) - 1)) << mantbits)
    if rf.neg {
        bits = bits | ((1 << mantbits) << expbits)
    }
    let val = strconv_bits_to_float(bits, mantbits, expbits, bias)
    if range_err {
        return strconv_FloatResult(val, strconv_ErrRange)
    }
    return strconv_FloatResult(val, null)
}

export function strconv_parse_float(s: string, bit_size: integer) -> strconv_FloatResult {
    let n = string_length(s)
    let sp = strconv_special(s)
    if sp.ok {
        if sp.n != n {
            return strconv_FloatResult(0.0, strconv_num_error("ParseFloat", s, strconv_ErrSyntax))
        }
        return strconv_FloatResult(sp.f, null)
    }
    let rf = strconv_read_float(s)
    if !rf.ok || rf.i != n {
        return strconv_FloatResult(0.0, strconv_num_error("ParseFloat", s, strconv_ErrSyntax))
    }
    if rf.hex {
        let hr = strconv_atof_hex(bit_size, rf)
        return strconv_FloatResult(hr.value, strconv_num_error("ParseFloat", s, hr.err))
    }
    let is32 = bit_size == 32
    if rf.mantissa == 0 {
        return strconv_FloatResult(strconv_signed_zero(rf.neg), null)
    }
    if !is32 {
        if rf.exp > 310 {
            let inf = strconv_pos_inf()
            if rf.neg {
                inf = 0.0 - inf
            }
            return strconv_FloatResult(inf, strconv_num_error("ParseFloat", s, strconv_ErrRange))
        }
        if rf.exp < 0 - 345 {
            return strconv_FloatResult(strconv_signed_zero(rf.neg), null)
        }
    } else {
        if rf.exp > 40 {
            let inf = strconv_pos_inf()
            if rf.neg {
                inf = 0.0 - inf
            }
            return strconv_FloatResult(inf, strconv_num_error("ParseFloat", s, strconv_ErrRange))
        }
        if rf.exp < 0 - 70 {
            return strconv_FloatResult(strconv_signed_zero(rf.neg), null)
        }
    }
    let d = strconv_Decimal()
    if !strconv_decimal_set(d, s.substring(0, n)) {
        return strconv_FloatResult(0.0, strconv_num_error("ParseFloat", s, strconv_ErrSyntax))
    }
    let mantbits = 52
    let expbits = 11
    let bias = 0 - 1023
    if is32 {
        mantbits = 23
        expbits = 8
        bias = 0 - 127
    }
    let fb = strconv_decimal_float_bits(d, mantbits, expbits, bias)
    let val = strconv_bits_to_float(fb[0], mantbits, expbits, bias)
    if fb[1] != 0 {
        return strconv_FloatResult(val, strconv_num_error("ParseFloat", s, strconv_ErrRange))
    }
    return strconv_FloatResult(val, null)
}

// ---- float formatting -----------------------------------------------------

// Round a double to the nearest float32 value, ties to even, as a double.
function strconv_round_half_even(x: float) -> float {
    let t = c.trunc(x)
    let d = x - t
    if d == 0.5 {
        if c.fmod(t, 2.0) != 0.0 {
            return t + 1.0
        }
        return t
    }
    if d == 0.0 - 0.5 {
        if c.fmod(t, 2.0) != 0.0 {
            return t - 1.0
        }
        return t
    }
    return c.round(x)
}

function strconv_round_float32(f: float) -> float {
    if f == 0.0 {
        return f
    }
    if !(f == f) {
        return f
    }
    let neg = false
    let x = f
    if x < 0.0 {
        neg = true
        x = 0.0 - x
    }
    let y = 0.0
    let e = 0
    let m = c.frexp(x, address_of(e))
    e = strconv_se32(e)
    if e - 1 < 0 - 126 {
        y = c.ldexp(strconv_round_half_even(c.ldexp(x, 149)), 0 - 149)
    } else {
        y = c.ldexp(strconv_round_half_even(c.ldexp(m, 24)), e - 24)
    }
    if y > 3.4028234663852886e38 {
        let inf = strconv_pos_inf()
        if neg {
            return 0.0 - inf
        }
        return inf
    }
    if neg {
        return 0.0 - y
    }
    return y
}

// roundShortest rounds d (= mant * 2^exp) to the shortest number of digits
// that let the original floating point value be precisely reconstructed.
function strconv_round_shortest(d: strconv_Decimal, mant: integer, exp: integer, mantbits: integer, bias: integer) {
    if mant == 0 {
        d.nd = 0
        return
    }
    let minexp = bias + 1
    if exp > minexp && 332 * (d.dp - d.nd) >= 100 * (exp - mantbits) {
        return
    }
    let upper = strconv_Decimal()
    strconv_decimal_assign(upper, mant * 2 + 1)
    strconv_decimal_shift(upper, exp - mantbits - 1)
    let mantlo = 0
    let explo = 0
    if mant > 1 << mantbits || exp == minexp {
        mantlo = mant - 1
        explo = exp
    } else {
        mantlo = mant * 2 - 1
        explo = exp - 1
    }
    let lower = strconv_Decimal()
    strconv_decimal_assign(lower, mantlo * 2 + 1)
    strconv_decimal_shift(lower, explo - mantbits - 1)
    let inclusive = mant % 2 == 0
    let upperdelta = 0
    let ui = 0
    loop {
        let mi = ui - upper.dp + d.dp
        if mi >= d.nd {
            break
        }
        let li = ui - upper.dp + lower.dp
        let l = 0
        if li >= 0 && li < lower.nd {
            l = lower.d[li]
        }
        let m = 0
        if mi >= 0 {
            m = d.d[mi]
        }
        let u = 0
        if ui < upper.nd {
            u = upper.d[ui]
        }
        let okdown = (l != m) || (inclusive && li + 1 == lower.nd)
        if upperdelta == 0 && m + 1 < u {
            upperdelta = 2
        } else if upperdelta == 0 && m != u {
            upperdelta = 1
        } else if upperdelta == 1 && (m != 9 || u != 0) {
            upperdelta = 2
        }
        let okup = upperdelta > 0 && (inclusive || upperdelta > 1 || ui + 1 < upper.nd)
        if okdown && okup {
            strconv_decimal_round(d, mi + 1)
            return
        }
        if okdown {
            strconv_decimal_round_down(d, mi + 1)
            return
        }
        if okup {
            strconv_decimal_round_up(d, mi + 1)
            return
        }
        ui = ui + 1
    }
}

// %e: -d.ddddde±dd
function strconv_fmt_e(neg: boolean, d: strconv_Decimal, prec: integer, fmt: integer) -> string {
    let b = strconv_Builder(32)
    if neg {
        b.putb(45)
    }
    let ch = 48
    if d.nd != 0 {
        ch = 48 + d.d[0]
    }
    b.putb(ch)
    if prec > 0 {
        b.putb(46)
        let i = 1
        let m = d.nd
        if prec + 1 < m {
            m = prec + 1
        }
        while i < m {
            b.putb(48 + d.d[i])
            i = i + 1
        }
        while i <= prec {
            b.putb(48)
            i = i + 1
        }
    }
    b.putb(fmt)
    let exp = d.dp - 1
    if d.nd == 0 {
        exp = 0
    }
    if exp < 0 {
        b.putb(45)
        exp = 0 - exp
    } else {
        b.putb(43)
    }
    if exp < 10 {
        b.putb(48)
        b.putb(48 + exp)
    } else if exp < 100 {
        b.putb(48 + exp / 10)
        b.putb(48 + exp % 10)
    } else {
        b.putb(48 + exp / 100)
        b.putb(48 + (exp / 10) % 10)
        b.putb(48 + exp % 10)
    }
    return b.text()
}

// %f: -ddddddd.ddddd
function strconv_fmt_f(neg: boolean, d: strconv_Decimal, prec: integer) -> string {
    let b = strconv_Builder(32)
    if neg {
        b.putb(45)
    }
    if d.dp > 0 {
        let m = d.nd
        if d.dp < m {
            m = d.dp
        }
        let i = 0
        while i < m {
            b.putb(48 + d.d[i])
            i = i + 1
        }
        while m < d.dp {
            b.putb(48)
            m = m + 1
        }
    } else {
        b.putb(48)
    }
    if prec > 0 {
        b.putb(46)
        let i = 0
        while i < prec {
            let j = d.dp + i
            let ch = 48
            if j >= 0 && j < d.nd {
                ch = 48 + d.d[j]
            }
            b.putb(ch)
            i = i + 1
        }
    }
    return b.text()
}

// %b: -ddddddddp±ddd
function strconv_fmt_b(neg: boolean, mant: integer, exp: integer, mantbits: integer) -> string {
    let b = strconv_Builder(32)
    if neg {
        b.putb(45)
    }
    b.puts(strconv_format_uint(mant, 10))
    b.putb(112)
    exp = exp - mantbits
    if exp >= 0 {
        b.putb(43)
    }
    b.puts(strconv_format_int(exp, 10))
    return b.text()
}

// %x: -0x1.yyyyyyyyp±ddd
function strconv_fmt_x(neg: boolean, mant: integer, exp: integer, prec: integer, fmt: integer, mantbits: integer) -> string {
    let b = strconv_Builder(32)
    if mant == 0 {
        exp = 0
    }
    mant = mant << (60 - mantbits)
    while mant != 0 && (mant & (1 << 60)) == 0 {
        mant = mant << 1
        exp = exp - 1
    }
    if prec >= 0 && prec < 15 {
        let shift = prec * 4
        let extra = (mant << shift) & ((1 << 60) - 1)
        mant = strconv_lshr(mant, 60 - shift)
        if (extra | (mant & 1)) > (1 << 59) {
            mant = mant + 1
        }
        mant = mant << (60 - shift)
        if (mant & (1 << 61)) != 0 {
            mant = strconv_lshr(mant, 1)
            exp = exp + 1
        }
    }
    let hex = strconv_lowerhex
    if fmt == 88 {
        hex = strconv_upperhex
    }
    if neg {
        b.putb(45)
    }
    b.putb(48)
    b.putb(fmt)
    b.putb(48 + (strconv_lshr(mant, 60) & 1))
    mant = mant << 4
    if prec < 0 && mant != 0 {
        b.putb(46)
        while mant != 0 {
            b.putb(strconv_byte(hex, strconv_lshr(mant, 60) & 15))
            mant = mant << 4
        }
    } else if prec > 0 {
        b.putb(46)
        let i = 0
        while i < prec {
            b.putb(strconv_byte(hex, strconv_lshr(mant, 60) & 15))
            mant = mant << 4
            i = i + 1
        }
    }
    let pch = 80
    if fmt == 120 {
        pch = 112
    }
    b.putb(pch)
    if exp < 0 {
        b.putb(45)
        exp = 0 - exp
    } else {
        b.putb(43)
    }
    if exp < 100 {
        b.putb(48 + exp / 10)
        b.putb(48 + exp % 10)
    } else if exp < 1000 {
        b.putb(48 + exp / 100)
        b.putb(48 + (exp / 10) % 10)
        b.putb(48 + exp % 10)
    } else {
        b.putb(48 + exp / 1000)
        b.putb(48 + (exp / 100) % 10)
        b.putb(48 + (exp / 10) % 10)
        b.putb(48 + exp % 10)
    }
    return b.text()
}

function strconv_format_digits(shortest: boolean, neg: boolean, d: strconv_Decimal, prec: integer, fmt: integer) -> string {
    if fmt == 101 || fmt == 69 {
        return strconv_fmt_e(neg, d, prec, fmt)
    }
    if fmt == 102 {
        return strconv_fmt_f(neg, d, prec)
    }
    if fmt == 103 || fmt == 71 {
        let eprec = prec
        if eprec > d.nd && d.nd >= d.dp {
            eprec = d.nd
        }
        if shortest {
            eprec = 6
        }
        let exp = d.dp - 1
        if exp < 0 - 4 || exp >= eprec {
            if prec > d.nd {
                prec = d.nd
            }
            return strconv_fmt_e(neg, d, prec - 1, fmt - 2)
        }
        if prec > d.dp {
            prec = d.nd
        }
        let fprec = prec - d.dp
        if fprec < 0 {
            fprec = 0
        }
        return strconv_fmt_f(neg, d, fprec)
    }
    let b = strconv_Builder(4)
    b.putb(37)
    b.putb(fmt)
    return b.text()
}

function strconv_big_ftoa(neg: boolean, mant: integer, exp: integer, prec: integer, fmt: integer, mantbits: integer, expbits: integer, bias: integer) -> string {
    let d = strconv_Decimal()
    strconv_decimal_assign(d, mant)
    strconv_decimal_shift(d, exp - mantbits)
    let shortest = prec < 0
    if shortest {
        strconv_round_shortest(d, mant, exp, mantbits, bias)
        if fmt == 101 || fmt == 69 {
            prec = d.nd - 1
        } else if fmt == 102 {
            prec = d.nd - d.dp
            if prec < 0 {
                prec = 0
            }
        } else if fmt == 103 || fmt == 71 {
            prec = d.nd
        }
    } else {
        if fmt == 101 || fmt == 69 {
            strconv_decimal_round(d, prec + 1)
        } else if fmt == 102 {
            strconv_decimal_round(d, d.dp + prec)
        } else if fmt == 103 || fmt == 71 {
            if prec == 0 {
                prec = 1
            }
            strconv_decimal_round(d, prec)
        }
    }
    return strconv_format_digits(shortest, neg, d, prec, fmt)
}

export function strconv_format_float(f: float, fmt: integer, prec: integer, bit_size: integer) -> string {
    let v = f
    let mantbits = 52
    let expbits = 11
    let bias = 0 - 1023
    if bit_size == 32 {
        v = strconv_round_float32(f)
        mantbits = 23
        expbits = 8
        bias = 0 - 127
    }
    let neg = strconv_lshr(strconv_float_bits(v), 63) != 0
    if !(v == v) {
        return "NaN"
    }
    let pinf = strconv_pos_inf()
    if v == pinf {
        return "+Inf"
    }
    if v == 0.0 - pinf {
        return "-Inf"
    }
    let mant = 0
    let exp = 0
    if bit_size == 32 {
        let x = v
        if neg {
            x = 0.0 - x
        }
        if x == 0.0 {
            mant = 0
            exp = bias
        } else {
            let e = 0
            let m = c.frexp(x, address_of(e))
            e = strconv_se32(e)
            if e - 1 < bias + 1 {
                // Denormal float32: value = mant * 2^(bias+1 - mantbits).
                mant = c.ldexp(x, mantbits - bias - 1) as integer
                exp = bias + 1
            } else {
                mant = c.ldexp(m, 24) as integer
                exp = e - 1
            }
        }
    } else {
        let bits = strconv_float_bits(v)
        let efield = strconv_lshr(bits, 52) & 2047
        let m = bits & 4503599627370495
        if efield == 0 {
            // Denormal: value = mant * 2^(bias+1 - mantbits).
            exp = bias + 1
            mant = m
        } else {
            exp = efield - 1023
            mant = m | 4503599627370496
        }
    }
    if fmt == 98 {
        return strconv_fmt_b(neg, mant, exp, mantbits)
    }
    if fmt == 120 || fmt == 88 {
        return strconv_fmt_x(neg, mant, exp, prec, fmt, mantbits)
    }
    return strconv_big_ftoa(neg, mant, exp, prec, fmt, mantbits, expbits, bias)
}

// ---- quoting --------------------------------------------------------------

export function strconv_is_print(r: integer) -> boolean {
    if r <= 0xFF {
        if r >= 0x20 && r <= 0x7E {
            return true
        }
        if r >= 0xA1 && r <= 0xFF {
            return r != 0xAD
        }
        return false
    }
    return unicode_is_print(r)
}

function strconv_is_in_graphic_list(r: integer) -> boolean {
    if r < 0 || r > 0xFFFF {
        return false
    }
    return unicode_is_graphic(r)
}

export function strconv_is_graphic(r: integer) -> boolean {
    if strconv_is_print(r) {
        return true
    }
    return strconv_is_in_graphic_list(r)
}

function strconv_builder_put_rune(b: strconv_Builder, r: integer) {
    if r < 0x80 {
        b.putb(r)
    } else if r < 0x800 {
        b.putb(0xC0 | (r >> 6))
        b.putb(0x80 | (r & 0x3F))
    } else if r < 0x10000 {
        b.putb(0xE0 | (r >> 12))
        b.putb(0x80 | ((r >> 6) & 0x3F))
        b.putb(0x80 | (r & 0x3F))
    } else {
        b.putb(0xF0 | (r >> 18))
        b.putb(0x80 | ((r >> 12) & 0x3F))
        b.putb(0x80 | ((r >> 6) & 0x3F))
        b.putb(0x80 | (r & 0x3F))
    }
    return
}

function strconv_append_u_escape(b: strconv_Builder, r: integer) {
    b.puts("\\u")
    let s = 12
    while s >= 0 {
        b.putb(strconv_byte(strconv_lowerhex, strconv_lshr(r, s) & 15))
        s = s - 4
    }
}

function strconv_append_escaped_rune(b: strconv_Builder, r: integer, quote: integer, ascii_only: boolean, graphic_only: boolean) {
    if r == quote || r == 92 {
        b.putb(92)
        b.putb(r)
        return
    }
    if ascii_only {
        if r < 0x80 && strconv_is_print(r) {
            b.putb(r)
            return
        }
    } else if strconv_is_print(r) || (graphic_only && strconv_is_in_graphic_list(r)) {
        strconv_builder_put_rune(b, r)
        return
    }
    if r == 7 {
        b.puts("\\a")
    } else if r == 8 {
        b.puts("\\b")
    } else if r == 12 {
        b.puts("\\f")
    } else if r == 10 {
        b.puts("\\n")
    } else if r == 13 {
        b.puts("\\r")
    } else if r == 9 {
        b.puts("\\t")
    } else if r == 11 {
        b.puts("\\v")
    } else if r < 32 || r == 127 {
        b.puts("\\x")
        b.putb(strconv_byte(strconv_lowerhex, strconv_lshr(r, 4) & 15))
        b.putb(strconv_byte(strconv_lowerhex, r & 15))
    } else if !utf8.valid_rune(r) {
        strconv_append_u_escape(b, 0xFFFD)
    } else if r < 0x10000 {
        strconv_append_u_escape(b, r)
    } else {
        b.puts("\\U")
        let s = 28
        while s >= 0 {
            b.putb(strconv_byte(strconv_lowerhex, strconv_lshr(r, s) & 15))
            s = s - 4
        }
    }
    return
}

function strconv_append_quoted(b: strconv_Builder, s: string, quote: integer, ascii_only: boolean, graphic_only: boolean) {
    b.putb(quote)
    let i = 0
    let n = string_length(s)
    while i < n {
        let out: [integer] = [0]
        let r = utf8.decode_at(s, i, out)
        let width = out[0]
        if width == 1 && r == 0xFFFD {
            b.puts("\\x")
            let cv = strconv_byte(s, i)
            b.putb(strconv_byte(strconv_lowerhex, (cv >> 4) & 15))
            b.putb(strconv_byte(strconv_lowerhex, cv & 15))
            i = i + 1
        } else {
            strconv_append_escaped_rune(b, r, quote, ascii_only, graphic_only)
            i = i + width
        }
    }
    b.putb(quote)
}

function strconv_append_quoted_rune(b: strconv_Builder, r: integer, quote: integer, ascii_only: boolean, graphic_only: boolean) {
    b.putb(quote)
    if !utf8.valid_rune(r) {
        r = 0xFFFD
    }
    strconv_append_escaped_rune(b, r, quote, ascii_only, graphic_only)
    b.putb(quote)
}

export function strconv_quote(s: string) -> string {
    let b = strconv_Builder(3 * string_length(s) / 2 + 8)
    strconv_append_quoted(b, s, 34, false, false)
    return b.text()
}

export function strconv_quote_to_ascii(s: string) -> string {
    let b = strconv_Builder(3 * string_length(s) / 2 + 8)
    strconv_append_quoted(b, s, 34, true, false)
    return b.text()
}

export function strconv_quote_to_graphic(s: string) -> string {
    let b = strconv_Builder(3 * string_length(s) / 2 + 8)
    strconv_append_quoted(b, s, 34, false, true)
    return b.text()
}

export function strconv_quote_rune(r: integer) -> string {
    let b = strconv_Builder(12)
    strconv_append_quoted_rune(b, r, 39, false, false)
    return b.text()
}

export function strconv_quote_rune_to_ascii(r: integer) -> string {
    let b = strconv_Builder(12)
    strconv_append_quoted_rune(b, r, 39, true, false)
    return b.text()
}

export function strconv_quote_rune_to_graphic(r: integer) -> string {
    let b = strconv_Builder(12)
    strconv_append_quoted_rune(b, r, 39, false, true)
    return b.text()
}

export function strconv_can_backquote(s: string) -> boolean {
    let i = 0
    let n = string_length(s)
    while i < n {
        let out: [integer] = [0]
        let r = utf8.decode_at(s, i, out)
        let wid = out[0]
        i = i + wid
        if wid > 1 {
            if r == 0xFEFF {
                return false
            }
        } else {
            if r == 0xFFFD {
                return false
            }
            if (r < 32 && r != 9) || r == 96 || r == 127 {
                return false
            }
        }
    }
    return true
}

function strconv_unhex(c: integer) -> integer {
    if c >= 48 && c <= 57 {
        return c - 48
    }
    if c >= 97 && c <= 102 {
        return c - 97 + 10
    }
    if c >= 65 && c <= 70 {
        return c - 65 + 10
    }
    return 0 - 1
}

export function strconv_unquote_char(s: string, quote: integer) -> strconv_CharResult {
    let n = string_length(s)
    if n == 0 {
        return strconv_CharResult(0, false, "", strconv_ErrSyntax)
    }
    let c = strconv_byte(s, 0)
    if c == quote && (quote == 39 || quote == 34) {
        return strconv_CharResult(0, false, "", strconv_ErrSyntax)
    }
    if c >= 0x80 {
        let out: [integer] = [0]
        let r = utf8.decode_at(s, 0, out)
        let size = out[0]
        return strconv_CharResult(r, true, s.substring(size, n), null)
    }
    if c != 92 {
        return strconv_CharResult(c, false, s.substring(1, n), null)
    }
    if n <= 1 {
        return strconv_CharResult(0, false, "", strconv_ErrSyntax)
    }
    let esc = strconv_byte(s, 1)
    let rest = s.substring(2, n)
    let rn = string_length(rest)
    let value = 0
    let multibyte = false
    if esc == 97 {
        value = 7
    } else if esc == 98 {
        value = 8
    } else if esc == 102 {
        value = 12
    } else if esc == 110 {
        value = 10
    } else if esc == 114 {
        value = 13
    } else if esc == 116 {
        value = 9
    } else if esc == 118 {
        value = 11
    } else if esc == 120 || esc == 117 || esc == 85 {
        let digits = 2
        if esc == 117 {
            digits = 4
        } else if esc == 85 {
            digits = 8
        }
        let v = 0
        if rn < digits {
            return strconv_CharResult(0, false, "", strconv_ErrSyntax)
        }
        let j = 0
        while j < digits {
            let x = strconv_unhex(strconv_byte(rest, j))
            if x < 0 {
                return strconv_CharResult(0, false, "", strconv_ErrSyntax)
            }
            v = (v << 4) | x
            j = j + 1
        }
        let tail = rest.substring(digits, rn)
        if esc == 120 {
            return strconv_CharResult(v, false, tail, null)
        }
        if !utf8.valid_rune(v) {
            return strconv_CharResult(0, false, "", strconv_ErrSyntax)
        }
        return strconv_CharResult(v, true, tail, null)
    } else if esc >= 48 && esc <= 55 {
        let v = esc - 48
        if rn < 2 {
            return strconv_CharResult(0, false, "", strconv_ErrSyntax)
        }
        let j = 0
        while j < 2 {
            let x = strconv_byte(rest, j) - 48
            if x < 0 || x > 7 {
                return strconv_CharResult(0, false, "", strconv_ErrSyntax)
            }
            v = (v << 3) | x
            j = j + 1
        }
        if v > 255 {
            return strconv_CharResult(0, false, "", strconv_ErrSyntax)
        }
        return strconv_CharResult(v, false, rest.substring(2, rn), null)
    } else if esc == 92 {
        value = 92
    } else if esc == 39 || esc == 34 {
        if esc != quote {
            return strconv_CharResult(0, false, "", strconv_ErrSyntax)
        }
        value = esc
    } else {
        return strconv_CharResult(0, false, "", strconv_ErrSyntax)
    }
    return strconv_CharResult(value, multibyte, rest, null)
}

function strconv_index_byte_from(s: string, from: integer, c: integer) -> integer {
    let n = string_length(s)
    let i = from
    while i < n {
        if strconv_byte(s, i) == c {
            return i
        }
        i = i + 1
    }
    return 0 - 1
}

function strconv_index_byte(s: string, c: integer) -> integer {
    return strconv_index_byte_from(s, 0, c)
}

function strconv_contains_byte(s: string, c: integer) -> boolean {
    return strconv_index_byte(s, c) >= 0
}

function strconv_unquote_prefix(inp: string, unescape: boolean) -> strconv_UnquoteResult {
    let n = string_length(inp)
    if n < 2 {
        return strconv_UnquoteResult("", inp, strconv_ErrSyntax)
    }
    let quote = strconv_byte(inp, 0)
    let end = strconv_index_byte_from(inp, 1, quote)
    if end < 0 {
        return strconv_UnquoteResult("", inp, strconv_ErrSyntax)
    }
    // end is the index of the terminating quote; Go computes it on in[1:].
    end = end + 1
    if quote == 96 {
        let out = ""
        if !unescape {
            out = inp.substring(0, end)
        } else if !strconv_contains_byte(inp.substring(0, end), 13) {
            out = inp.substring(1, end - 1)
        } else {
            let b = strconv_Builder(end - 1)
            let i = 1
            while i < end - 1 {
                let cv = strconv_byte(inp, i)
                if cv != 13 {
                    b.putb(cv)
                }
                i = i + 1
            }
            out = b.text()
        }
        return strconv_UnquoteResult(out, inp.substring(end, n), null)
    }
    if quote == 34 || quote == 39 {
        let head = inp.substring(0, end)
        if !strconv_contains_byte(head, 92) && !strconv_contains_byte(head, 10) {
            let valid = false
            if quote == 34 {
                valid = utf8.valid_string(inp.substring(1, end - 1))
            } else {
                let out: [integer] = [0]
                let r = utf8.decode_at(inp.substring(1, end - 1), 0, out)
                let width = out[0]
                valid = 1 + width + 1 == end && (r != 0xFFFD || width != 1)
            }
            if valid {
                let out = head
                if unescape {
                    out = inp.substring(1, end - 1)
                }
                return strconv_UnquoteResult(out, inp.substring(end, n), null)
            }
        }
        let in0 = inp
        let i = 1
        let b = strconv_Builder(end + 8)
        loop {
            if i >= n {
                break
            }
            let ch = strconv_byte(inp, i)
            if ch == quote {
                break
            }
            if ch == 10 {
                return strconv_UnquoteResult("", in0, strconv_ErrSyntax)
            }
            let ur = strconv_unquote_char(inp.substring(i, n), quote)
            if ur.err != null {
                return strconv_UnquoteResult("", in0, strconv_ErrSyntax)
            }
            if unescape {
                if ur.value < 0x80 || (!ur.multibyte && quote == 34) {
                    b.putb(ur.value & 0xFF)
                } else {
                    strconv_builder_put_rune(b, ur.value)
                }
            }
            i = i + (string_length(inp.substring(i, n)) - string_length(ur.tail))
            if quote == 39 {
                break
            }
        }
        if !(i < n && strconv_byte(inp, i) == quote) {
            return strconv_UnquoteResult("", in0, strconv_ErrSyntax)
        }
        let rem = inp.substring(i + 1, n)
        if unescape {
            return strconv_UnquoteResult(b.text(), rem, null)
        }
        return strconv_UnquoteResult(inp.substring(0, n - string_length(rem)), rem, null)
    }
    return strconv_UnquoteResult("", inp, strconv_ErrSyntax)
}

export function strconv_unquote(s: string) -> strconv_StringResult {
    let r = strconv_unquote_prefix(s, true)
    if string_length(r.rem) > 0 {
        return strconv_StringResult("", strconv_ErrSyntax)
    }
    return strconv_StringResult(r.value, r.err)
}

export function strconv_quoted_prefix(s: string) -> strconv_StringResult {
    let r = strconv_unquote_prefix(s, false)
    return strconv_StringResult(r.value, r.err)
}
