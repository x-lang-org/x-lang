// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package constant implements Values representing untyped
// Go constants and their corresponding operations.
//
// A special Unknown value may be used when a value
// is unknown due to an error. Operations on unknown
// values produce unknown values unless specified
// otherwise.

// Translated from go1.27.5 src/go/constant/value.go
module constant

import fmt
import go.token
import math
import math.big
import math.bits
import strconv
import strings
import sync
import unicode.utf8

// Kind specifies the kind of value represented by a `Value`.
export type Kind = integer

// unknown values
export const UNKNOWN: Kind = 0

// non-numeric values
export const BOOL: Kind = 1

export const STRING: Kind = 2

// numeric values
export const INT: Kind = 3

export const FLOAT: Kind = 4

export const COMPLEX: Kind = 5

// A Value represents the value of a Go constant.
export interface Value {
    function kind() -> Kind
    function string() -> string
    function exact_string() -> string
    private function implements_value()
}

// Maximum supported mantissa precision.
// The spec requires at least 256 bits; typical implementations use 512 bits.
const PREC = 512

struct UnknownVal {}

type BoolVal = boolean

struct StringVal {
    mu: sync::Mutex,
    s: string,
    l: &StringVal,
    r: &StringVal,
}

type Int64Val = int64

struct IntVal {
    val: &big::Int,
}

struct RatVal {
    val: &big::Rat,
}

struct FloatVal {
    val: &big::FloatValue,
}

struct ComplexVal {
    re: Value,
    im: Value,
}

export function (UnknownVal).kind() -> Kind {
    return UNKNOWN
}

export function (BoolVal).kind() -> Kind {
    return BOOL
}

export function (&StringVal).kind() -> Kind {
    return STRING
}

export function (Int64Val).kind() -> Kind {
    return INT
}

export function (IntVal).kind() -> Kind {
    return INT
}

export function (RatVal).kind() -> Kind {
    return FLOAT
}

export function (FloatVal).kind() -> Kind {
    return FLOAT
}

export function (ComplexVal).kind() -> Kind {
    return COMPLEX
}

export function (UnknownVal).string() -> string {
    return "unknown"
}

export function (x: BoolVal).string() -> string {
    return strconv::format_bool(x as boolean)
}

// StringVal.string returns a possibly shortened quoted form of the String value.
export function (mutable x: &StringVal).string() -> string {
    const MAX_LEN = 72
    let mutable s = strconv::quote(x.string_inner())
    if utf8::rune_count_in_string(s) > MAX_LEN {
        let mutable i = 0
        {
            let mutable n = 0
            while n < MAX_LEN - 3 {
                let (_, size) = utf8::decode_rune_in_string(s[i..])
                i += size
                n += 1
            }
        }
        s = s[..<i] + "..."
    }
    return s
}

// StringVal.string_inner constructs and returns the actual string literal value.
// If x represents an addition, then it rewrites x to be a single
// string, to speed future calls. This lazy construction avoids
// building different string values for all subpieces of a large
// concatenation. See golang.org/issue/23348.
function (mutable x: &StringVal).string_inner() -> string {
    x.mu.lock()
    defer x.mu.unlock()
    if x.l != nil {
        x.s = strings::join(reverse(x.append_reverse(nil)), "")
        x.l = nil
        x.r = nil
    }
    return x.s
}

// reverse reverses x in place and returns it.
function reverse(mutable x: [string]) -> [string] {
    let n = x.length()
    {
        let mutable i = 0
        while i + i < n {
            (x[i], x[n - 1 - i]) = (x[n - 1 - i], x[i])
            i += 1
        }
    }
    return x
}

// StringVal.append_reverse appends to list all of x's subpieces, but in reverse,
// and returns the result. Appending the reversal allows processing
// the right side in a recursive call and the left side in a loop.
// Because a chain like a + b + c + d + e is actually represented
// as ((((a + b) + c) + d) + e), the left-side loop avoids deep recursion.
// x must be locked.
function (x: &StringVal).append_reverse(mutable list: [string]) -> [string] {
    let mutable y = x
    while y.r != nil {
        y.r.mu.lock()
        list = y.r.append_reverse(list)
        y.r.mu.unlock()
        let mutable l = y.l
        if y != x {
            y.mu.unlock()
        }
        l.mu.lock()
        y = l
    }
    let s = y.s
    if y != x {
        y.mu.unlock()
    }
    return list.appending(s)
}

export function (x: Int64Val).string() -> string {
    return strconv::format_int(x as int64, 10)
}

export function (mutable x: IntVal).string() -> string {
    return x.val.string()
}

export function (x: RatVal).string() -> string {
    return rtof(x).string()
}

// FloatVal.string returns a decimal approximation of the Float value.
export function (x: FloatVal).string() -> string {
    let mutable f = x.val
    if f.is_inf() {
        return f.string()
    }
    {
        let (x, _) = f.float64()
        if (f.sign() == 0) == (x == 0) and not math::is_inf(x, 0) {
            let mutable s = fmt::sprintf("%.6g", x)
            if not f.is_int() and strings::index_byte(s, '.') < 0 {
                s = fmt::sprintf("%g", x)
            }
            return s
        }
    }
    let mutable mant = big::FloatValue {}
    let exp = f.mant_exp(&mant)
    let (mutable m, _) = mant.float64()
    let d = (exp as float) * math::LN2 / math::LN10
    let mutable e = d as int64
    m *= math::pow(10, d - (e as float))
    {
        let am = math::abs(m)
        when {
            am < 1 - 0.5e-6 => {
                m *= 10
                e -= 1
            }
            am >= 10 => {
                m /= 10
                e += 1
            }
        }
    }
    return fmt::sprintf("%.6ge%+d", m, e)
}

export function (x: ComplexVal).string() -> string {
    return fmt::sprintf("(%s + %si)", x.re, x.im)
}

export function (x: UnknownVal).exact_string() -> string {
    return x.string()
}

export function (x: BoolVal).exact_string() -> string {
    return x.string()
}

export function (mutable x: &StringVal).exact_string() -> string {
    return strconv::quote(x.string_inner())
}

export function (x: Int64Val).exact_string() -> string {
    return x.string()
}

export function (x: IntVal).exact_string() -> string {
    return x.string()
}

export function (x: RatVal).exact_string() -> string {
    let mutable r = x.val
    if r.is_int() {
        return r.num().string()
    }
    return r.string()
}

export function (mutable x: FloatVal).exact_string() -> string {
    return x.val.text('p', 0)
}

export function (x: ComplexVal).exact_string() -> string {
    return fmt::sprintf("(%s + %si)", x.re.exact_string(), x.im.exact_string())
}

function (UnknownVal).implements_value() {
}

function (BoolVal).implements_value() {
}

function (&StringVal).implements_value() {
}

function (Int64Val).implements_value() {
}

function (RatVal).implements_value() {
}

function (IntVal).implements_value() {
}

function (FloatVal).implements_value() {
}

function (ComplexVal).implements_value() {
}

function new_int() -> &big::Int {
    return &big::Int {}
}

function new_rat() -> &big::Rat {
    return &big::Rat {}
}

function new_float() -> &big::FloatValue {
    return (&big::FloatValue {}).set_prec(PREC)
}

function i64toi(x: Int64Val) -> IntVal {
    return IntVal { val: new_int().set_int64(x as int64) }
}

function i64tor(x: Int64Val) -> RatVal {
    return RatVal { val: new_rat().set_int64(x as int64) }
}

function i64tof(x: Int64Val) -> FloatVal {
    return FloatVal { val: new_float().set_int64(x as int64) }
}

function itor(x: IntVal) -> RatVal {
    return RatVal { val: new_rat().set_int(x.val) }
}

function itof(x: IntVal) -> FloatVal {
    return FloatVal { val: new_float().set_int(x.val) }
}

function rtof(x: RatVal) -> FloatVal {
    return FloatVal { val: new_float().set_rat(x.val) }
}

function vtoc(x: Value) -> ComplexVal {
    return ComplexVal { re: x, im: 0 as Int64Val }
}

function make_int(mutable x: &big::Int) -> Value {
    if x.is_int64() {
        return x.int64() as Int64Val
    }
    return IntVal { val: x }
}

function make_rat(mutable x: &big::Rat) -> Value {
    let a = x.num()
    let b = x.denom()
    if small_int(a) and small_int(b) {
        return RatVal { val: x }
    }
    return FloatVal { val: new_float().set_rat(x) }
}

let float_val0 = FloatVal { val: new_float() }

function make_float(mutable x: &big::FloatValue) -> Value {
    if x.sign() == 0 {
        return float_val0
    }
    if x.is_inf() {
        return UnknownVal {}
    }
    return FloatVal { val: x }
}

function make_complex(re: Value, im: Value) -> Value {
    if re.kind() == UNKNOWN or im.kind() == UNKNOWN {
        return UnknownVal {}
    }
    return ComplexVal { re: re, im: im }
}

function make_float_from_literal(mutable lit: string) -> Value {
    {
        let (mutable f, ok) = new_float().set_string(lit)
        if ok {
            if small_float(f) {
                if f.sign() == 0 {
                    lit = "0"
                }
                {
                    let (r, ok) = new_rat().set_string(lit)
                    if ok {
                        return RatVal { val: r }
                    }
                }
            }
            return make_float(f)
        }
    }
    return nil
}

// Permit fractions with component sizes up to maxExp
// before switching to using floating-point numbers.
const MAX_EXP = 4 << 10

// small_int reports whether x would lead to "reasonably"-sized fraction
// if converted to a *big.Rat.
function small_int(mutable x: &big::Int) -> boolean {
    return x.bit_len() < MAX_EXP
}

// small_float64 reports whether x would lead to "reasonably"-sized fraction
// if converted to a *big.Rat.
function small_float64(x: float) -> boolean {
    if math::is_inf(x, 0) {
        return false
    }
    let (_, e) = math::frexp(x)
    return -MAX_EXP < e and e < MAX_EXP
}

// small_float reports whether x would lead to "reasonably"-sized fraction
// if converted to a *big.Rat.
function small_float(mutable x: &big::FloatValue) -> boolean {
    if x.is_inf() {
        return false
    }
    let e = x.mant_exp(nil)
    return -MAX_EXP < e and e < MAX_EXP
}

// make_unknown returns the `UNKNOWN` value.
export function make_unknown() -> Value {
    return UnknownVal {}
}

// make_bool returns the `BOOL` value for b.
export function make_bool(b: boolean) -> Value {
    return b as BoolVal
}

// make_string returns the `STRING` value for s.
export function make_string(s: string) -> Value {
    if s == "" {
        return &empty_string
    }
    return &StringVal { s: s }
}

let mutable empty_string: StringVal

// make_int64 returns the `INT` value for x.
export function make_int64(x: int64) -> Value {
    return x as Int64Val
}

// make_uint64 returns the `INT` value for x.
export function make_uint64(x: uint64) -> Value {
    if x < 1 << 63 {
        return x as int64 as Int64Val
    }
    return IntVal { val: new_int().set_uint64(x) }
}

// make_float64 returns the `FLOAT` value for x.
// If x is -0.0, the result is 0.0.
// If x is not finite, the result is an `UNKNOWN`.
export function make_float64(x: float) -> Value {
    if math::is_inf(x, 0) or math::is_nan(x) {
        return UnknownVal {}
    }
    if small_float64(x) {
        return RatVal { val: new_rat().set_float64(x + 0) }
    }
    return FloatVal { val: new_float().set_float64(x + 0) }
}

// make_from_literal returns the corresponding integer, floating-point,
// imaginary, character, or string value for a Go literal string. The
// tok value must be one of `token::INT`, `token::FLOAT`, `token::IMAG`,
// `token::CHAR`, or `token::STRING`. The final argument must be zero.
// If the literal string syntax is invalid, the result is an `UNKNOWN`.
export function make_from_literal(lit: string, tok: token::Token, zero: uint) -> Value {
    if zero != 0 {
        panic("MakeFromLiteral called with non-zero last argument")
    }
    when tok is {
        token::INT => {
            {
                let (x, err) = strconv::parse_int(lit, 0, 64)
                if err == nil {
                    return x as Int64Val
                }
            }
            {
                let (x, ok) = new_int().set_string(lit, 0)
                if ok {
                    return IntVal { val: x }
                }
            }
        }
        token::FLOAT => {
            {
                let x = make_float_from_literal(lit)
                if x != nil {
                    return x
                }
            }
        }
        token::IMAG => {
            {
                let n = lit.length()
                if n > 0 and lit[n - 1] == 'i' {
                    {
                        let im = make_float_from_literal(lit[..<n - 1])
                        if im != nil {
                            return make_complex(0 as Int64Val, im)
                        }
                    }
                }
            }
        }
        token::CHAR => {
            {
                let n = lit.length()
                if n >= 2 {
                    {
                        let (code, _, _, err) = strconv::unquote_char(lit[1..<n - 1], '\'')
                        if err == nil {
                            return make_int64(code as int64)
                        }
                    }
                }
            }
        }
        token::STRING => {
            {
                let (s, err) = strconv::unquote(lit)
                if err == nil {
                    return make_string(s)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("%v is not a valid token", tok))
        }
    }
    return UnknownVal {}
}

// bool_val returns the Go boolean value of x, which must be a `BOOL` or an `UNKNOWN`.
// If x is `UNKNOWN`, the result is false.
export function bool_val(x: Value) -> boolean {
    {
        let x = x
        when x is {
            BoolVal as x => {
                return x as boolean
            }
            UnknownVal => {
                return false
            }
            _ => {
                panic(fmt::sprintf("%v not a Bool", x))
            }
        }
    }
}

// string_val returns the Go string value of x, which must be a `STRING` or an `UNKNOWN`.
// If x is `UNKNOWN`, the result is "".
export function string_val(x: Value) -> string {
    {
        let x = x
        when x is {
            &StringVal as x => {
                return x.string_inner()
            }
            UnknownVal => {
                return ""
            }
            _ => {
                panic(fmt::sprintf("%v not a String", x))
            }
        }
    }
}

// int64_val returns the Go int64 value of x and whether the result is exact;
// x must be an `INT` or an `UNKNOWN`. If the result is not exact, its value is undefined.
// If x is `UNKNOWN`, the result is (0, false).
export function int64_val(x: Value) -> (int64, boolean) {
    {
        let x = x
        when x is {
            Int64Val as x => {
                return (x as int64, true)
            }
            IntVal as x => {
                return (x.val.int64(), false)
            }
            UnknownVal => {
                return (0, false)
            }
            _ => {
                panic(fmt::sprintf("%v not an Int", x))
            }
        }
    }
}

// uint64_val returns the Go uint64 value of x and whether the result is exact;
// x must be an `INT` or an `UNKNOWN`. If the result is not exact, its value is undefined.
// If x is `UNKNOWN`, the result is (0, false).
export function uint64_val(x: Value) -> (uint64, boolean) {
    {
        let x = x
        when x is {
            Int64Val as x => {
                return (x as uint64, x >= 0)
            }
            IntVal as x => {
                return (x.val.uint64(), x.val.is_uint64())
            }
            UnknownVal => {
                return (0, false)
            }
            _ => {
                panic(fmt::sprintf("%v not an Int", x))
            }
        }
    }
}

// float32_val is like `float64_val` but for float32 instead of float64.
export function float32_val(x: Value) -> (float32, boolean) {
    {
        let x = x
        when x is {
            Int64Val as x => {
                let f = x as float32
                return (f, f as Int64Val == x)
            }
            IntVal as x => {
                let (f, acc) = new_float().set_int(x.val).float32()
                return (f, acc == big::EXACT)
            }
            RatVal as x => {
                return x.val.float32()
            }
            FloatVal as x => {
                let (f, acc) = x.val.float32()
                return (f, acc == big::EXACT)
            }
            UnknownVal => {
                return (0, false)
            }
            _ => {
                panic(fmt::sprintf("%v not a Float", x))
            }
        }
    }
}

// float64_val returns the nearest Go float64 value of x and whether the result is exact;
// x must be numeric or an `UNKNOWN`, but not `COMPLEX`. For values too small (too close to 0)
// to represent as float64, `float64_val` silently underflows to 0. The result sign always
// matches the sign of x, even for 0.
// If x is `UNKNOWN`, the result is (0, false).
export function float64_val(x: Value) -> (float, boolean) {
    {
        let x = x
        when x is {
            Int64Val as x => {
                let f = x as int64 as float
                return (f, f as Int64Val == x)
            }
            IntVal as x => {
                let (f, acc) = new_float().set_int(x.val).float64()
                return (f, acc == big::EXACT)
            }
            RatVal as x => {
                return x.val.float64()
            }
            FloatVal as x => {
                let (f, acc) = x.val.float64()
                return (f, acc == big::EXACT)
            }
            UnknownVal => {
                return (0, false)
            }
            _ => {
                panic(fmt::sprintf("%v not a Float", x))
            }
        }
    }
}

// val returns the underlying value for a given constant. Since it returns an
// interface, it is up to the caller to type assert the result to the expected
// type. The possible dynamic return types are:
// x Kind             type of result
// -----------------------------------------
// Bool               bool
// String             string
// Int                int64 or *big.Int
// Float              *big.Float or *big.Rat
// everything else    nil
export function val(x: Value) -> any {
    when x is {
        BoolVal as x => {
            return x as boolean
        }
        &StringVal as x => {
            return x.string_inner()
        }
        Int64Val as x => {
            return x as int64
        }
        IntVal as x => {
            return x.val
        }
        RatVal as x => {
            return x.val
        }
        FloatVal as x => {
            return x.val
        }
        _ => {
            return nil
        }
    }
}

// string_len returns the length of x if x is a `STRING`.
// If x is `UNKNOWN`, the result is 0.
// In all other cases, the function panics.
export function string_len(x: Value) -> int64 {
    {
        let x = x
        when x is {
            &StringVal as x => {
                return x.len()
            }
            UnknownVal => {
                return 0
            }
            _ => {
                panic(fmt::sprintf("%v not a String", x))
            }
        }
    }
}

// StringVal.len computes and returns the length of x without constructing the entire string.
function (mutable x: &StringVal).len() -> int64 {
    x.mu.lock()
    defer x.mu.unlock()
    if x.l != nil {
        return x.l.len() + x.r.len()
    }
    return x.s.length() as int64
}

// make returns the `Value` for x.
// type of x        result Kind
// ----------------------------
// bool             Bool
// string           String
// int64            Int
// *big.Int         Int
// *big.Float       Float
// *big.Rat         Float
// anything else    Unknown
export function make(x: any) -> Value {
    when x is {
        boolean as x => {
            return x as BoolVal
        }
        string as x => {
            return &StringVal { s: x }
        }
        int64 as x => {
            return x as Int64Val
        }
        &big::Int as x => {
            return make_int(x)
        }
        &big::Rat as x => {
            return make_rat(x)
        }
        &big::FloatValue as x => {
            return make_float(x)
        }
        _ => {
            return UnknownVal {}
        }
    }
}

// bit_len returns the number of bits required to represent
// the absolute value x in binary representation; x must be an `INT` or an `UNKNOWN`.
// If x is `UNKNOWN`, the result is 0.
export function bit_len(x: Value) -> integer {
    {
        let x = x
        when x is {
            Int64Val as x => {
                let mutable u = x as uint64
                if x < 0 {
                    u = (-x) as uint64
                }
                return 64 - bits::leading_zeros64(u)
            }
            IntVal as x => {
                return x.val.bit_len()
            }
            UnknownVal => {
                return 0
            }
            _ => {
                panic(fmt::sprintf("%v not an Int", x))
            }
        }
    }
}

// sign returns -1, 0, or 1 depending on whether x < 0, x == 0, or x > 0;
// x must be numeric or `UNKNOWN`. For complex values x, the sign is 0 if x == 0,
// otherwise it is != 0. If x is `UNKNOWN`, the result is 1.
export function sign(x: Value) -> integer {
    {
        let x = x
        when x is {
            Int64Val as x => {
                when {
                    x < 0 => {
                        return -1
                    }
                    x > 0 => {
                        return 1
                    }
                }
                return 0
            }
            IntVal as x => {
                return x.val.sign()
            }
            RatVal as x => {
                return x.val.sign()
            }
            FloatVal as x => {
                return x.val.sign()
            }
            ComplexVal as x => {
                return sign(x.re) | sign(x.im)
            }
            UnknownVal => {
                return 1
            }
            _ => {
                panic(fmt::sprintf("%v not numeric", x))
            }
        }
    }
}

// Compute the size of a Word in bytes.
const M = ~(0 as big::Word)

const LOG = ((M >> 8) & 1) + ((M >> 16) & 1) + ((M >> 32) & 1)

const WORD_SIZE = 1 << LOG

// bytes returns the bytes for the absolute value of x in little-
// endian binary representation; x must be an `INT`.
export function bytes(x: Value) -> [byte] {
    let mutable t = IntVal {}
    {
        let x = x
        when x is {
            Int64Val as x => {
                t = i64toi(x)
            }
            IntVal as x => {
                t = x
            }
            _ => {
                panic(fmt::sprintf("%v not an Int", x))
            }
        }
    }
    let words = t.val.bits()
    let mutable bytes = ([byte])::with_length(words.length() * WORD_SIZE)
    let mutable i = 0
    for w in words {
        {
            let mutable j = 0
            while j < WORD_SIZE {
                bytes[i] = w as byte
                w >>= 8
                i += 1
                j += 1
            }
        }
    }
    while i > 0 and bytes[i - 1] == 0 {
        i -= 1
    }
    return bytes[..<i]
}

// make_from_bytes returns the `INT` value given the bytes of its little-endian
// binary representation. An empty byte slice argument represents 0.
export function make_from_bytes(bytes: [byte]) -> Value {
    let mutable words = ([big::Word])::with_length((bytes.length() + WORD_SIZE - 1) / WORD_SIZE)
    let mutable i = 0
    let mutable w: big::Word = 0
    let mutable s: uint = 0
    for b in bytes {
        w |= (b as big::Word) << s
        {
            s += 8
            if s == WORD_SIZE * 8 {
                words[i] = w
                i += 1
                w = 0
                s = 0
            }
        }
    }
    if i < words.length() {
        words[i] = w
        i += 1
    }
    while i > 0 and words[i - 1] == 0 {
        i -= 1
    }
    return make_int(new_int().set_bits(words[..<i]))
}

// num returns the numerator of x; x must be `INT`, `FLOAT`, or `UNKNOWN`.
// If x is `UNKNOWN`, or if it is too large or small to represent as a
// fraction, the result is `UNKNOWN`. Otherwise the result is an `INT`
// with the same sign as x.
export function num(x: Value) -> Value {
    {
        let x = x
        when x is {
            Int64Val | IntVal as x => {
                return x
            }
            RatVal as x => {
                return make_int(x.val.num())
            }
            FloatVal as x => {
                if small_float(x.val) {
                    let (mutable r, _) = x.val.rat(nil)
                    return make_int(r.num())
                }
            }
            UnknownVal => {
                break
            }
            _ => {
                panic(fmt::sprintf("%v not Int or Float", x))
            }
        }
    }
    return UnknownVal {}
}

// denom returns the denominator of x; x must be `INT`, `FLOAT`, or `UNKNOWN`.
// If x is `UNKNOWN`, or if it is too large or small to represent as a
// fraction, the result is `UNKNOWN`. Otherwise the result is an `INT` >= 1.
export function denom(x: Value) -> Value {
    {
        let x = x
        when x is {
            Int64Val | IntVal => {
                return 1 as Int64Val
            }
            RatVal as x => {
                return make_int(x.val.denom())
            }
            FloatVal as x => {
                if small_float(x.val) {
                    let (mutable r, _) = x.val.rat(nil)
                    return make_int(r.denom())
                }
            }
            UnknownVal => {
                break
            }
            _ => {
                panic(fmt::sprintf("%v not Int or Float", x))
            }
        }
    }
    return UnknownVal {}
}

// make_imag returns the `COMPLEX` value x*i;
// x must be `INT`, `FLOAT`, or `UNKNOWN`.
// If x is `UNKNOWN`, the result is `UNKNOWN`.
export function make_imag(x: Value) -> Value {
    when x is {
        UnknownVal => {
            return x
        }
        Int64Val | IntVal | RatVal | FloatVal => {
            return make_complex(0 as Int64Val, x)
        }
        _ => {
            panic(fmt::sprintf("%v not Int or Float", x))
        }
    }
}

// real returns the real part of x, which must be a numeric or unknown value.
// If x is `UNKNOWN`, the result is `UNKNOWN`.
export function real(x: Value) -> Value {
    {
        let x = x
        when x is {
            UnknownVal | Int64Val | IntVal | RatVal | FloatVal as x => {
                return x
            }
            ComplexVal as x => {
                return x.re
            }
            _ => {
                panic(fmt::sprintf("%v not numeric", x))
            }
        }
    }
}

// imag returns the imaginary part of x, which must be a numeric or unknown value.
// If x is `UNKNOWN`, the result is `UNKNOWN`.
export function imag(x: Value) -> Value {
    {
        let x = x
        when x is {
            UnknownVal as x => {
                return x
            }
            Int64Val | IntVal | RatVal | FloatVal => {
                return 0 as Int64Val
            }
            ComplexVal as x => {
                return x.im
            }
            _ => {
                panic(fmt::sprintf("%v not numeric", x))
            }
        }
    }
}

// to_int converts x to an `INT` value if x is representable as an `INT`.
// Otherwise it returns an `UNKNOWN`.
export function to_int(x: Value) -> Value {
    when x is {
        Int64Val | IntVal as x => {
            return x
        }
        RatVal as x => {
            if x.val.is_int() {
                return make_int(x.val.num())
            }
        }
        FloatVal as x => {
            if small_float(x.val) {
                let i = new_int()
                {
                    let (_, acc) = x.val.int(i)
                    if acc == big::EXACT {
                        return make_int(i)
                    }
                }
                const DELTA = 4
                let mutable t = big::FloatValue {}
                t.set_prec(PREC - DELTA)
                t.set_mode(big::TO_ZERO)
                t.set(x.val)
                {
                    let (_, acc) = t.int(i)
                    if acc == big::EXACT {
                        return make_int(i)
                    }
                }
                t.set_mode(big::AWAY_FROM_ZERO)
                t.set(x.val)
                {
                    let (_, acc) = t.int(i)
                    if acc == big::EXACT {
                        return make_int(i)
                    }
                }
            }
        }
        ComplexVal as x => {
            {
                let re = to_float(x)
                if re.kind() == FLOAT {
                    return to_int(re)
                }
            }
        }
    }
    return UnknownVal {}
}

// to_float converts x to a `FLOAT` value if x is representable as a `FLOAT`.
// Otherwise it returns an `UNKNOWN`.
export function to_float(x: Value) -> Value {
    when x is {
        Int64Val as x => {
            return i64tor(x)
        }
        IntVal as x => {
            if small_int(x.val) {
                return itor(x)
            }
            return itof(x)
        }
        RatVal | FloatVal as x => {
            return x
        }
        ComplexVal as x => {
            if sign(x.im) == 0 {
                return to_float(x.re)
            }
        }
    }
    return UnknownVal {}
}

// to_complex converts x to a `COMPLEX` value if x is representable as a `COMPLEX`.
// Otherwise it returns an `UNKNOWN`.
export function to_complex(x: Value) -> Value {
    when x is {
        Int64Val | IntVal | RatVal | FloatVal as x => {
            return vtoc(x)
        }
        ComplexVal as x => {
            return x
        }
    }
    return UnknownVal {}
}

// is32bit reports whether x can be represented using 32 bits.
function is32bit(x: int64) -> boolean {
    const S = 32
    return -1 << (S - 1) <= x and x <= (1 << (S - 1)) - 1
}

// is63bit reports whether x can be represented using 63 bits.
function is63bit(x: int64) -> boolean {
    const S = 63
    return -1 << (S - 1) <= x and x <= (1 << (S - 1)) - 1
}

// unary_op returns the result of the unary expression op y.
// The operation must be defined for the operand.
// If prec > 0 it specifies the ^ (xor) result size in bits.
// If y is `UNKNOWN`, the result is `UNKNOWN`.
export function unary_op(op: token::Token, y: Value, prec: uint) -> Value {
    when op is {
        token::ADD => {
            when y is {
                UnknownVal | Int64Val | IntVal | RatVal | FloatVal | ComplexVal => {
                    return y
                }
            }
        }
        token::SUB => {
            when y is {
                UnknownVal as y => {
                    return y
                }
                Int64Val as y => {
                    {
                        let z = -y
                        if z != y {
                            return z
                        }
                    }
                    return make_int(new_int().neg(big::new_int(y as int64)))
                }
                IntVal as y => {
                    return make_int(new_int().neg(y.val))
                }
                RatVal as y => {
                    return make_rat(new_rat().neg(y.val))
                }
                FloatVal as y => {
                    return make_float(new_float().neg(y.val))
                }
                ComplexVal as y => {
                    let re = unary_op(token::SUB, y.re, 0)
                    let im = unary_op(token::SUB, y.im, 0)
                    return make_complex(re, im)
                }
            }
        }
        token::XOR => {
            let mutable z = new_int()
            when y is {
                UnknownVal as y => {
                    return y
                }
                Int64Val as y => {
                    z.not(big::new_int(y as int64))
                }
                IntVal as y => {
                    z.not(y.val)
                }
                _ => {
                    jump 'error
                }
            }
            if prec > 0 {
                z.and_not(z, new_int().lsh(big::new_int(-1), prec))
            }
            return make_int(z)
        }
        token::NOT => {
            when y is {
                UnknownVal as y => {
                    return y
                }
                BoolVal as y => {
                    return not y
                }
            }
        }
    }
    label 'error:
    panic(fmt::sprintf("invalid unary operation %s%v", op, y))
}

function ord(x: Value) -> integer {
    when x is {
        _ => {
            return -1
        }
        UnknownVal => {
            return 0
        }
        BoolVal | &StringVal => {
            return 1
        }
        Int64Val => {
            return 2
        }
        IntVal => {
            return 3
        }
        RatVal => {
            return 4
        }
        FloatVal => {
            return 5
        }
        ComplexVal => {
            return 6
        }
    }
}

// match returns the matching representation (same type) with the
// smallest complexity for two values x and y. If one of them is
// numeric, both of them must be numeric. If one of them is Unknown
// or invalid (say, nil) both results are that value.
function match(mutable x: Value, mutable y: Value) -> (Value, Value) {
    {
        let ox = ord(x)
        let oy = ord(y)
        when {
            ox < oy => {
                (x, y) = match0(x, y)
            }
            ox > oy => {
                (y, x) = match0(y, x)
            }
        }
    }
    return (x, y)
}

// match0 must only be called by match.
// Invariant: ord(x) < ord(y)
function match0(x: Value, y: Value) -> (Value, Value) {
    when y is {
        IntVal => {
            when x is {
                Int64Val as x1 => {
                    return (i64toi(x1), y)
                }
            }
        }
        RatVal => {
            when x is {
                Int64Val as x1 => {
                    return (i64tor(x1), y)
                }
                IntVal as x1 => {
                    return (itor(x1), y)
                }
            }
        }
        FloatVal => {
            when x is {
                Int64Val as x1 => {
                    return (i64tof(x1), y)
                }
                IntVal as x1 => {
                    return (itof(x1), y)
                }
                RatVal as x1 => {
                    return (rtof(x1), y)
                }
            }
        }
        ComplexVal => {
            when x is {
                Int64Val | IntVal | RatVal | FloatVal as x1 => {
                    return (vtoc(x1), y)
                }
            }
        }
    }
    return (x, x)
}

// binary_op returns the result of the binary expression x op y.
// The operation must be defined for the operands. If one of the
// operands is `UNKNOWN`, the result is `UNKNOWN`.
// BinaryOp doesn't handle comparisons or shifts; use `compare`
// or `shift` instead.
// To force integer division of `INT` operands, use op == `token::QUO_ASSIGN`
// instead of `token::QUO`; the result is guaranteed to be `INT` in this case.
// Division by zero leads to a run-time panic.
export function binary_op(x_: Value, op: token::Token, y_: Value) -> Value {
    let (x, y) = match(x_, y_)
    when x is {
        UnknownVal as x => {
            return x
        }
        BoolVal as x => {
            let y = assert_as<BoolVal>(y)
            when op is {
                token::LAND => {
                    return x and y
                }
                token::LOR => {
                    return x or y
                }
            }
        }
        Int64Val as x => {
            let a = x as int64
            let b = assert_as<Int64Val>(y) as int64
            let mutable c: int64 = 0
            when op is {
                token::ADD => {
                    if not is63bit(a) or not is63bit(b) {
                        return make_int(new_int().add(big::new_int(a), big::new_int(b)))
                    }
                    c = a + b
                }
                token::SUB => {
                    if not is63bit(a) or not is63bit(b) {
                        return make_int(new_int().sub(big::new_int(a), big::new_int(b)))
                    }
                    c = a - b
                }
                token::MUL => {
                    if not is32bit(a) or not is32bit(b) {
                        return make_int(new_int().mul(big::new_int(a), big::new_int(b)))
                    }
                    c = a * b
                }
                token::QUO => {
                    return make_rat(big::new_rat(a, b))
                }
                token::QUO_ASSIGN => {
                    c = a / b
                }
                token::REM => {
                    c = a % b
                }
                token::AND => {
                    c = a & b
                }
                token::OR => {
                    c = a | b
                }
                token::XOR => {
                    c = a ^ b
                }
                token::AND_NOT => {
                    c = a & ~b
                }
                _ => {
                    jump 'error
                }
            }
            return c as Int64Val
        }
        IntVal as x => {
            let a = x.val
            let b = (assert_as<IntVal>(y)).val
            let mutable c = new_int()
            when op is {
                token::ADD => {
                    c.add(a, b)
                }
                token::SUB => {
                    c.sub(a, b)
                }
                token::MUL => {
                    c.mul(a, b)
                }
                token::QUO => {
                    return make_rat(new_rat().set_frac(a, b))
                }
                token::QUO_ASSIGN => {
                    c.quo(a, b)
                }
                token::REM => {
                    c.rem(a, b)
                }
                token::AND => {
                    c.and(a, b)
                }
                token::OR => {
                    c.or(a, b)
                }
                token::XOR => {
                    c.xor(a, b)
                }
                token::AND_NOT => {
                    c.and_not(a, b)
                }
                _ => {
                    jump 'error
                }
            }
            return make_int(c)
        }
        RatVal as x => {
            let a = x.val
            let b = (assert_as<RatVal>(y)).val
            let mutable c = new_rat()
            when op is {
                token::ADD => {
                    c.add(a, b)
                }
                token::SUB => {
                    c.sub(a, b)
                }
                token::MUL => {
                    c.mul(a, b)
                }
                token::QUO => {
                    c.quo(a, b)
                }
                _ => {
                    jump 'error
                }
            }
            return make_rat(c)
        }
        FloatVal as x => {
            let a = x.val
            let b = (assert_as<FloatVal>(y)).val
            let mutable c = new_float()
            when op is {
                token::ADD => {
                    c.add(a, b)
                }
                token::SUB => {
                    c.sub(a, b)
                }
                token::MUL => {
                    c.mul(a, b)
                }
                token::QUO => {
                    c.quo(a, b)
                }
                _ => {
                    jump 'error
                }
            }
            return make_float(c)
        }
        ComplexVal as x => {
            let y = assert_as<ComplexVal>(y)
            let a = x.re
            let b = x.im
            let c = y.re
            let d = y.im
            let mutable re: Value = nil
            let mutable im: Value = nil
            when op is {
                token::ADD => {
                    re = add(a, c)
                    im = add(b, d)
                }
                token::SUB => {
                    re = sub(a, c)
                    im = sub(b, d)
                }
                token::MUL => {
                    let ac = mul(a, c)
                    let bd = mul(b, d)
                    let bc = mul(b, c)
                    let ad = mul(a, d)
                    re = sub(ac, bd)
                    im = add(bc, ad)
                }
                token::QUO => {
                    let ac = mul(a, c)
                    let bd = mul(b, d)
                    let bc = mul(b, c)
                    let ad = mul(a, d)
                    let cc = mul(c, c)
                    let dd = mul(d, d)
                    let s = add(cc, dd)
                    re = add(ac, bd)
                    re = quo(re, s)
                    im = sub(bc, ad)
                    im = quo(im, s)
                }
                _ => {
                    jump 'error
                }
            }
            return make_complex(re, im)
        }
        &StringVal as x => {
            if op == token::ADD {
                return &StringVal { l: x, r: assert_as<&StringVal>(y) }
            }
        }
    }
    label 'error:
    panic(fmt::sprintf("invalid binary operation %v %s %v", x_, op, y_))
}

function add(x: Value, y: Value) -> Value {
    return binary_op(x, token::ADD, y)
}

function sub(x: Value, y: Value) -> Value {
    return binary_op(x, token::SUB, y)
}

function mul(x: Value, y: Value) -> Value {
    return binary_op(x, token::MUL, y)
}

function quo(x: Value, y: Value) -> Value {
    return binary_op(x, token::QUO, y)
}

// shift returns the result of the shift expression x op s
// with op == `token::SHL` or `token::SHR` (<< or >>). x must be
// an `INT` or an `UNKNOWN`. If x is `UNKNOWN`, the result is x.
export function shift(x: Value, op: token::Token, s: uint) -> Value {
    when x is {
        UnknownVal as x => {
            return x
        }
        Int64Val as x => {
            if s == 0 {
                return x
            }
            when op is {
                token::SHL => {
                    let mutable z = i64toi(x).val
                    return make_int(z.lsh(z, s))
                }
                token::SHR => {
                    return x >> s
                }
            }
        }
        IntVal as x => {
            if s == 0 {
                return x
            }
            let mutable z = new_int()
            when op is {
                token::SHL => {
                    return make_int(z.lsh(x.val, s))
                }
                token::SHR => {
                    return make_int(z.rsh(x.val, s))
                }
            }
        }
    }
    panic(fmt::sprintf("invalid shift %v %s %d", x, op, s))
}

function cmp_zero(x: integer, op: token::Token) -> boolean {
    when op is {
        token::EQL => {
            return x == 0
        }
        token::NEQ => {
            return x != 0
        }
        token::LSS => {
            return x < 0
        }
        token::LEQ => {
            return x <= 0
        }
        token::GTR => {
            return x > 0
        }
        token::GEQ => {
            return x >= 0
        }
    }
    panic(fmt::sprintf("invalid comparison %v %s 0", x, op))
}

// compare returns the result of the comparison x op y.
// The comparison must be defined for the operands.
// If one of the operands is `UNKNOWN`, the result is
// false.
export function compare(x_: Value, op: token::Token, y_: Value) -> boolean {
    let (x, y) = match(x_, y_)
    when x is {
        UnknownVal => {
            return false
        }
        BoolVal as x => {
            let y = assert_as<BoolVal>(y)
            when op is {
                token::EQL => {
                    return x == y
                }
                token::NEQ => {
                    return x != y
                }
            }
        }
        Int64Val as x => {
            let y = assert_as<Int64Val>(y)
            when op is {
                token::EQL => {
                    return x == y
                }
                token::NEQ => {
                    return x != y
                }
                token::LSS => {
                    return x < y
                }
                token::LEQ => {
                    return x <= y
                }
                token::GTR => {
                    return x > y
                }
                token::GEQ => {
                    return x >= y
                }
            }
        }
        IntVal as x => {
            return cmp_zero(x.val.cmp((assert_as<IntVal>(y)).val), op)
        }
        RatVal as x => {
            return cmp_zero(x.val.cmp((assert_as<RatVal>(y)).val), op)
        }
        FloatVal as x => {
            return cmp_zero(x.val.cmp((assert_as<FloatVal>(y)).val), op)
        }
        ComplexVal as x => {
            let y = assert_as<ComplexVal>(y)
            let re = compare(x.re, token::EQL, y.re)
            let im = compare(x.im, token::EQL, y.im)
            when op is {
                token::EQL => {
                    return re and im
                }
                token::NEQ => {
                    return not re or not im
                }
            }
        }
        &StringVal as x => {
            let xs = x.string_inner()
            let ys = (assert_as<&StringVal>(y)).string_inner()
            when op is {
                token::EQL => {
                    return xs == ys
                }
                token::NEQ => {
                    return xs != ys
                }
                token::LSS => {
                    return xs < ys
                }
                token::LEQ => {
                    return xs <= ys
                }
                token::GTR => {
                    return xs > ys
                }
                token::GEQ => {
                    return xs >= ys
                }
            }
        }
    }
    panic(fmt::sprintf("invalid comparison %v %s %v", x_, op, y_))
}
