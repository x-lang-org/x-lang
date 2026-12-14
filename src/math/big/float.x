// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements multi-precision floating-point numbers.
// Like in the GNU MPFR library (https://www.mpfr.org/), operands
// can be of mixed precision. Unlike MPFR, the rounding mode is
// not specified with each operation, but with each operand. The
// rounding mode of the result operand determines the rounding
// mode of an operation. This is a from-scratch implementation.

// Translated from go1.27.5 src/math/big/float.go
module big

import fmt
import math
import math.bits
import unsafe as _

const DEBUG_FLOAT = false

// A nonzero finite Float represents a multi-precision floating point number
// sign × mantissa × 2**exponent
// with 0.5 <= mantissa < 1.0, and MinExp <= exponent <= MaxExp.
// A Float may also be zero (+0, -0) or infinite (+Inf, -Inf).
// All Floats are ordered, and the ordering of two Floats x and y
// is defined by x.Cmp(y).
// Each Float value also has a precision, rounding mode, and accuracy.
// The precision is the maximum number of mantissa bits available to
// represent the value. The rounding mode specifies how a result should
// be rounded to fit into the mantissa bits, and accuracy describes the
// rounding error with respect to the exact result.
// Unless specified otherwise, all operations (including setters) that
// specify a *Float variable for the result (usually via the receiver
// with the exception of `FloatValue.mant_exp`), round the numeric result according
// to the precision and rounding mode of the result variable.
// If the provided result precision is 0 (see below), it is set to the
// precision of the argument with the largest precision value before any
// rounding takes place, and the rounding mode remains unchanged. Thus,
// uninitialized Floats provided as result arguments will have their
// precision set to a reasonable value determined by the operands, and
// their mode is the zero value for RoundingMode (ToNearestEven).
// By setting the desired precision to 24 or 53 and using matching rounding
// mode (typically `TO_NEAREST_EVEN`), Float operations produce the same results
// as the corresponding float32 or float64 IEEE 754 arithmetic for operands
// that correspond to normal (i.e., not denormal) float32 or float64 numbers.
// Exponent underflow and overflow lead to a 0 or an Infinity for different
// values than IEEE 754 because Float exponents have a much larger range.
// The zero (uninitialized) value for a Float is ready to use and represents
// the number +0.0 exactly, with precision 0 and rounding mode `TO_NEAREST_EVEN`.
// Operations always take pointer arguments (*Float) rather
// than Float values, and each unique Float value requires
// its own unique *Float pointer. To "copy" a Float value,
// an existing (or newly allocated) Float must be set to
// a new value using the `FloatValue.set` method; shallow copies
// of Floats are not supported and may lead to errors.
export struct FloatValue {
    prec_field: uint32,
    mode_field: RoundingMode,
    acc_field: Accuracy,
    form: Form,
    neg_field: boolean,
    mant: Nat,
    exp: int32,
}

// An ErrNaN panic is raised by a `FloatValue` operation that would lead to
// a NaN under IEEE 754 rules. An ErrNaN implements the error interface.
export struct ErrNaN {
    msg: string,
}

export function (err: ErrNaN).error() -> string {
    return err.msg
}

//go:linkname new_float math/big.NewFloat
// new_float allocates and returns a new `FloatValue` set to x,
// with precision 53 and rounding mode `TO_NEAREST_EVEN`.
// NewFloat panics with `ErrNaN` if x is a NaN.
export function new_float(x: float) -> &FloatValue {
    if math::is_nan(x) {
        panic(ErrNaN { msg: "NewFloat(NaN)" })
    }
    return (&FloatValue {}).set_float64(x)
}

export const MAX_EXP = math::MAX_INT32

export const MIN_EXP = math::MIN_INT32

export const MAX_PREC = math::MAX_UINT32

// A form value describes the internal representation.
type Form = byte

const ZERO: Form = 0

const FINITE: Form = 1

const INF: Form = 2

// RoundingMode determines how a `FloatValue` value is rounded to the
// desired precision. Rounding may change the `FloatValue` value; the
// rounding error is described by the `FloatValue`'s `Accuracy`.
export type RoundingMode = byte

export const TO_NEAREST_EVEN: RoundingMode = 0

export const TO_NEAREST_AWAY: RoundingMode = 1

export const TO_ZERO: RoundingMode = 2

export const AWAY_FROM_ZERO: RoundingMode = 3

export const TO_NEGATIVE_INF: RoundingMode = 4

export const TO_POSITIVE_INF: RoundingMode = 5

// Accuracy describes the rounding error produced by the most recent
// operation that generated a `FloatValue` value, relative to the exact value.
export type Accuracy = int8

export const BELOW: Accuracy = -1

export const EXACT: Accuracy = 0

export const ABOVE: Accuracy = +1

// FloatValue.set_prec sets z's precision to prec and returns the (possibly) rounded
// value of z. Rounding occurs according to z's rounding mode if the mantissa
// cannot be represented in prec bits without loss of precision.
// SetPrec(0) maps all finite values to ±0; infinite values remain unchanged.
// If prec > `MAX_PREC`, it is set to `MAX_PREC`.
export function (mutable z: &FloatValue).set_prec(mutable prec: uint) -> &FloatValue {
    z.acc_field = EXACT
    if prec == 0 {
        z.prec_field = 0
        if z.form == FINITE {
            z.acc_field = make_acc(z.neg_field)
            z.form = ZERO
        }
        return z
    }
    if prec > MAX_PREC {
        prec = MAX_PREC
    }
    let old = z.prec_field
    z.prec_field = prec as uint32
    if z.prec_field < old {
        z.round(0)
    }
    return z
}

//go:linkname make_acc math/big.makeAcc
function make_acc(above: boolean) -> Accuracy {
    if above {
        return ABOVE
    }
    return BELOW
}

// FloatValue.set_mode sets z's rounding mode to mode and returns an exact z.
// z remains unchanged otherwise.
// z.SetMode(z.Mode()) is a cheap way to set z's accuracy to `EXACT`.
export function (mutable z: &FloatValue).set_mode(mode: RoundingMode) -> &FloatValue {
    z.mode_field = mode
    z.acc_field = EXACT
    return z
}

// FloatValue.prec returns the mantissa precision of x in bits.
// The result may be 0 for |x| == 0 and |x| == Inf.
export function (x: &FloatValue).prec() -> uint {
    return x.prec_field as uint
}

// FloatValue.min_prec returns the minimum precision required to represent x exactly
// (i.e., the smallest prec before x.SetPrec(prec) would start rounding x).
// The result is 0 for |x| == 0 and |x| == Inf.
export function (x: &FloatValue).min_prec() -> uint {
    if x.form != FINITE {
        return 0
    }
    return (x.mant.length() as uint) * W - x.mant.trailing_zero_bits()
}

// FloatValue.mode returns the rounding mode of x.
export function (x: &FloatValue).mode() -> RoundingMode {
    return x.mode_field
}

// FloatValue.acc returns the accuracy of x produced by the most recent
// operation, unless explicitly documented otherwise by that
// operation.
export function (x: &FloatValue).acc() -> Accuracy {
    return x.acc_field
}

// FloatValue.sign returns:
// - -1 if x < 0;
// - 0 if x is ±0;
// - +1 if x > 0.
export function (mutable x: &FloatValue).sign() -> integer {
    if DEBUG_FLOAT {
        x.validate()
    }
    if x.form == ZERO {
        return 0
    }
    if x.neg_field {
        return -1
    }
    return 1
}

// FloatValue.mant_exp breaks x into its mantissa and exponent components
// and returns the exponent. If a non-nil mant argument is
// provided its value is set to the mantissa of x, with the
// same precision and rounding mode as x. The components
// satisfy x == mant × 2**exp, with 0.5 <= |mant| < 1.0.
// Calling MantExp with a nil argument is an efficient way to
// get the exponent of the receiver.
// Special cases are:
// (  ±0).MantExp(mant) = 0, with mant set to   ±0
// (±Inf).MantExp(mant) = 0, with mant set to ±Inf
// x and mant may be the same in which case x is set to its
// mantissa value.
export function (mutable x: &FloatValue).mant_exp(mutable mant: &FloatValue) -> integer {
    let mutable exp: integer = 0
    if DEBUG_FLOAT {
        x.validate()
    }
    if x.form == FINITE {
        exp = x.exp as integer
    }
    if mant != nil {
        mant.copy(x)
        if mant.form == FINITE {
            mant.exp = 0
        }
    }
    return exp
}

function (mutable z: &FloatValue).set_exp_and_round(exp: int64, sbit: uint) {
    if exp < MIN_EXP {
        z.acc_field = make_acc(z.neg_field)
        z.form = ZERO
        return
    }
    if exp > MAX_EXP {
        z.acc_field = make_acc(not z.neg_field)
        z.form = INF
        return
    }
    z.form = FINITE
    z.exp = exp as int32
    z.round(sbit)
}

// FloatValue.set_mant_exp sets z to mant × 2**exp and returns z.
// The result z has the same precision and rounding mode
// as mant. SetMantExp is an inverse of `FloatValue.mant_exp` but does
// not require 0.5 <= |mant| < 1.0. Specifically, for a
// given x of type *`FloatValue`, SetMantExp relates to `FloatValue.mant_exp`
// as follows:
// mant := new(Float)
// new(Float).SetMantExp(mant, x.MantExp(mant)).Cmp(x) == 0
// Special cases are:
// z.SetMantExp(  ±0, exp) =   ±0
// z.SetMantExp(±Inf, exp) = ±Inf
// z and mant may be the same in which case z's exponent
// is set to exp.
export function (mutable z: &FloatValue).set_mant_exp(mutable mant: &FloatValue, exp: integer) -> &FloatValue {
    if DEBUG_FLOAT {
        z.validate()
        mant.validate()
    }
    z.copy(mant)
    if z.form == FINITE {
        z.set_exp_and_round((z.exp as int64) + (exp as int64), 0)
    }
    return z
}

// FloatValue.signbit reports whether x is negative or negative zero.
export function (x: &FloatValue).signbit() -> boolean {
    return x.neg_field
}

// FloatValue.is_inf reports whether x is +Inf or -Inf.
export function (x: &FloatValue).is_inf() -> boolean {
    return x.form == INF
}

// FloatValue.is_int reports whether x is an integer.
// ±Inf values are not integers.
export function (mutable x: &FloatValue).is_int() -> boolean {
    if DEBUG_FLOAT {
        x.validate()
    }
    if x.form != FINITE {
        return x.form == ZERO
    }
    if x.exp <= 0 {
        return false
    }
    return x.prec_field <= x.exp as uint32 or x.min_prec() <= x.exp as uint
}

// debugging support
function (mutable x: &FloatValue).validate() {
    if not DEBUG_FLOAT {
        panic("validate called but debugFloat is not set")
    }
    {
        let msg = x.validate0()
        if msg != "" {
            panic(msg)
        }
    }
}

function (mutable x: &FloatValue).validate0() -> string {
    if x.form != FINITE {
        return ""
    }
    let m = x.mant.length()
    if m == 0 {
        return "nonzero finite number with empty mantissa"
    }
    const MSB = 1 << (W - 1)
    if x.mant[m - 1] & MSB == 0 {
        return fmt::sprintf("msb not set in last word %#x of %s", x.mant[m - 1], x.text('p', 0))
    }
    if x.prec_field == 0 {
        return "zero precision finite number"
    }
    return ""
}

// FloatValue.round rounds z according to z.mode to z.prec bits and sets z.acc accordingly.
// sbit must be 0 or 1 and summarizes any "sticky bit" information one might
// have before calling round. z's mantissa must be normalized (with the msb set)
// or empty.
// CAUTION: The rounding modes `TO_NEGATIVE_INF`, `TO_POSITIVE_INF` are affected by the
// sign of z. For correct rounding, the sign of z must be set correctly before
// calling round.
function (mutable z: &FloatValue).round(mutable sbit: uint) {
    if DEBUG_FLOAT {
        z.validate()
    }
    z.acc_field = EXACT
    if z.form != FINITE {
        return
    }
    let m = z.mant.length() as uint32
    let bits = m * W
    if bits <= z.prec_field {
        return
    }
    let r = (bits - z.prec_field - 1) as uint
    let rbit = z.mant.bit(r) & 1
    if sbit == 0 and (rbit == 0 or z.mode_field == TO_NEAREST_EVEN) {
        sbit = z.mant.sticky(r)
    }
    sbit &= 1
    let n = (z.prec_field + W - 1) / W
    if m > n {
        z.mant.copy_from(z.mant[m - n..])
        z.mant = z.mant[..<n]
    }
    let ntz = n * W - z.prec_field
    let lsb = (1 as Word) << ntz
    if rbit | sbit != 0 {
        let mutable inc = false
        when z.mode_field is {
            TO_NEGATIVE_INF => {
                inc = z.neg_field
            }
            TO_ZERO => {
            }
            TO_NEAREST_EVEN => {
                inc = rbit != 0 and (sbit != 0 or z.mant[0] & lsb != 0)
            }
            TO_NEAREST_AWAY => {
                inc = rbit != 0
            }
            AWAY_FROM_ZERO => {
                inc = true
            }
            TO_POSITIVE_INF => {
                inc = not z.neg_field
            }
            _ => {
                panic("unreachable")
            }
        }
        z.acc_field = make_acc(inc != z.neg_field)
        if inc {
            if add_vw(z.mant, z.mant, lsb) != 0 {
                if z.exp >= MAX_EXP {
                    z.form = INF
                    return
                }
                z.exp += 1
                rsh_vu(z.mant, z.mant, 1)
                // set msb == carry == 1 from the mantissa overflow above
                const MSB = 1 << (W - 1)
                z.mant[n - 1] |= MSB
            }
        }
    }
    z.mant[0] &= ~(lsb - 1)
    if DEBUG_FLOAT {
        z.validate()
    }
}

function (mutable z: &FloatValue).set_bits64(neg: boolean, x: uint64) -> &FloatValue {
    if z.prec_field == 0 {
        z.prec_field = 64
    }
    z.acc_field = EXACT
    z.neg_field = neg
    if x == 0 {
        z.form = ZERO
        return z
    }
    z.form = FINITE
    let s = bits::leading_zeros64(x)
    z.mant = z.mant.set_uint64(x << (s as uint))
    z.exp = (64 - s) as int32
    if z.prec_field < 64 {
        z.round(0)
    }
    return z
}

// FloatValue.set_uint64 sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to 64 (and rounding will have
// no effect).
export function (mutable z: &FloatValue).set_uint64(x: uint64) -> &FloatValue {
    return z.set_bits64(false, x)
}

// FloatValue.set_int64 sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to 64 (and rounding will have
// no effect).
export function (mutable z: &FloatValue).set_int64(x: int64) -> &FloatValue {
    let mutable u = x
    if u < 0 {
        u = -u
    }
    return z.set_bits64(x < 0, u as uint64)
}

// FloatValue.set_float64 sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to 53 (and rounding will have
// no effect). SetFloat64 panics with `ErrNaN` if x is a NaN.
export function (mutable z: &FloatValue).set_float64(x: float) -> &FloatValue {
    if z.prec_field == 0 {
        z.prec_field = 53
    }
    if math::is_nan(x) {
        panic(ErrNaN { msg: "Float.SetFloat64(NaN)" })
    }
    z.acc_field = EXACT
    z.neg_field = math::signbit(x)
    if x == 0 {
        z.form = ZERO
        return z
    }
    if math::is_inf(x, 0) {
        z.form = INF
        return z
    }
    z.form = FINITE
    let (fmant, exp) = math::frexp(x)
    z.mant = z.mant.set_uint64((1 << 63) | (math::float64bits(fmant) << 11))
    z.exp = exp as int32
    if z.prec_field < 53 {
        z.round(0)
    }
    return z
}

// fnorm normalizes mantissa m by shifting it to the left
// such that the msb of the most-significant word (msw) is 1.
// It returns the shift amount. It assumes that m.length() != 0.
function fnorm(m: Nat) -> int64 {
    if DEBUG_FLOAT and (m.length() == 0 or m[m.length() - 1] == 0) {
        panic("msw of mantissa is 0")
    }
    let s = nlz(m[m.length() - 1])
    if s > 0 {
        let c = lsh_vu(m, m, s)
        if DEBUG_FLOAT and c != 0 {
            panic("nlz or lshVU incorrect")
        }
    }
    return s as int64
}

// FloatValue.set_int sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to the larger of x.BitLen()
// or 64 (and rounding will have no effect).
export function (mutable z: &FloatValue).set_int(mutable x: &Int) -> &FloatValue {
    let bits = x.bit_len() as uint32
    if z.prec_field == 0 {
        z.prec_field = max(bits, 64)
    }
    z.acc_field = EXACT
    z.neg_field = x.neg_field
    if x.abs_field.length() == 0 {
        z.form = ZERO
        return z
    }
    z.mant = z.mant.set(x.abs_field)
    fnorm(z.mant)
    z.set_exp_and_round(bits as int64, 0)
    return z
}

// FloatValue.set_rat sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to the largest of a.BitLen(),
// b.BitLen(), or 64; with x = a/b.
export function (mutable z: &FloatValue).set_rat(mutable x: &Rat) -> &FloatValue {
    if x.is_int() {
        return z.set_int(x.num())
    }
    let mutable a = FloatValue {}
    let mutable b = FloatValue {}
    a.set_int(x.num())
    b.set_int(x.denom())
    if z.prec_field == 0 {
        z.prec_field = max(a.prec_field, b.prec_field)
    }
    return z.quo(&a, &b)
}

// FloatValue.set_inf sets z to the infinite Float -Inf if signbit is
// set, or +Inf if signbit is not set, and returns z. The
// precision of z is unchanged and the result is always
// `EXACT`.
export function (mutable z: &FloatValue).set_inf(signbit: boolean) -> &FloatValue {
    z.acc_field = EXACT
    z.form = INF
    z.neg_field = signbit
    return z
}

// FloatValue.set sets z to the (possibly rounded) value of x and returns z.
// If z's precision is 0, it is changed to the precision of x
// before setting z (and rounding will have no effect).
// Rounding is performed according to z's precision and rounding
// mode; and z's accuracy reports the result error relative to the
// exact (not rounded) result.
export function (mutable z: &FloatValue).set(mutable x: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
    }
    z.acc_field = EXACT
    if z != x {
        z.form = x.form
        z.neg_field = x.neg_field
        if x.form == FINITE {
            z.exp = x.exp
            z.mant = z.mant.set(x.mant)
        }
        if z.prec_field == 0 {
            z.prec_field = x.prec_field
        } else if z.prec_field < x.prec_field {
            z.round(0)
        }
    }
    return z
}

// FloatValue.copy sets z to x, with the same precision, rounding mode, and accuracy as x.
// Copy returns z. If x and z are identical, Copy is a no-op.
export function (mutable z: &FloatValue).copy(mutable x: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
    }
    if z != x {
        z.prec_field = x.prec_field
        z.mode_field = x.mode_field
        z.acc_field = x.acc_field
        z.form = x.form
        z.neg_field = x.neg_field
        if z.form == FINITE {
            z.mant = z.mant.set(x.mant)
            z.exp = x.exp
        }
    }
    return z
}

// msb32 returns the 32 most significant bits of x.
function msb32(x: Nat) -> uint32 {
    let i = x.length() - 1
    if i < 0 {
        return 0
    }
    if DEBUG_FLOAT and x[i] & (1 << (W - 1)) == 0 {
        panic("x not normalized")
    }
    when W is {
        32 => {
            return x[i] as uint32
        }
        64 => {
            return (x[i] >> 32) as uint32
        }
    }
    panic("unreachable")
}

// msb64 returns the 64 most significant bits of x.
function msb64(x: Nat) -> uint64 {
    let i = x.length() - 1
    if i < 0 {
        return 0
    }
    if DEBUG_FLOAT and x[i] & (1 << (W - 1)) == 0 {
        panic("x not normalized")
    }
    when W is {
        32 => {
            let mutable v = (x[i] as uint64) << 32
            if i > 0 {
                v |= x[i - 1] as uint64
            }
            return v
        }
        64 => {
            return x[i] as uint64
        }
    }
    panic("unreachable")
}

// FloatValue.uint64 returns the unsigned integer resulting from truncating x
// towards zero. If 0 <= x <= `math::MAX_UINT64`, the result is `EXACT`
// if x is an integer and `BELOW` otherwise.
// The result is (0, `ABOVE`) for x < 0, and (`math::MAX_UINT64`, `BELOW`)
// for x > `math::MAX_UINT64`.
export function (mutable x: &FloatValue).uint64() -> (uint64, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    when x.form is {
        FINITE => {
            if x.neg_field {
                return (0, ABOVE)
            }
            if x.exp <= 0 {
                return (0, BELOW)
            }
            if x.exp <= 64 {
                let u = msb64(x.mant) >> (64 - (x.exp as uint32))
                if x.min_prec() <= 64 {
                    return (u, EXACT)
                }
                return (u, BELOW)
            }
            return (math::MAX_UINT64, BELOW)
        }
        ZERO => {
            return (0, EXACT)
        }
        INF => {
            if x.neg_field {
                return (0, ABOVE)
            }
            return (math::MAX_UINT64, BELOW)
        }
    }
    panic("unreachable")
}

// FloatValue.int64 returns the integer resulting from truncating x towards zero.
// If `math::MIN_INT64` <= x <= `math::MAX_INT64`, the result is `EXACT` if x is
// an integer, and `ABOVE` (x < 0) or `BELOW` (x > 0) otherwise.
// The result is (`math::MIN_INT64`, `ABOVE`) for x < `math::MIN_INT64`,
// and (`math::MAX_INT64`, `BELOW`) for x > `math::MAX_INT64`.
export function (mutable x: &FloatValue).int64() -> (int64, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    when x.form is {
        FINITE => {
            let mutable acc = make_acc(x.neg_field)
            if x.exp <= 0 {
                return (0, acc)
            }
            if x.exp <= 63 {
                let mutable i = (msb64(x.mant) >> (64 - (x.exp as uint32))) as int64
                if x.neg_field {
                    i = -i
                }
                if x.min_prec() <= x.exp as uint {
                    return (i, EXACT)
                }
                return (i, acc)
            }
            if x.neg_field {
                if x.exp == 64 and x.min_prec() == 1 {
                    acc = EXACT
                }
                return (math::MIN_INT64, acc)
            }
            return (math::MAX_INT64, BELOW)
        }
        ZERO => {
            return (0, EXACT)
        }
        INF => {
            if x.neg_field {
                return (math::MIN_INT64, ABOVE)
            }
            return (math::MAX_INT64, BELOW)
        }
    }
    panic("unreachable")
}

// FloatValue.float32 returns the float32 value nearest to x. If x is too small to be
// represented by a float32 (|x| < `math::SMALLEST_NONZERO_FLOAT32`), the result
// is (0, `BELOW`) or (-0, `ABOVE`), respectively, depending on the sign of x.
// If x is too large to be represented by a float32 (|x| > `math::MAX_FLOAT32`),
// the result is (+Inf, `ABOVE`) or (-Inf, `BELOW`), depending on the sign of x.
export function (mutable x: &FloatValue).float32() -> (float32, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    when x.form is {
        FINITE => {
            const FBITS = 32
            const MBITS = 23
            const EBITS = FBITS - MBITS - 1
            const BIAS = (1 << (EBITS - 1)) - 1
            const DMIN = 1 - BIAS - MBITS
            const EMIN = 1 - BIAS
            const EMAX = BIAS
            let mutable e = x.exp - 1
            let mutable p = MBITS + 1
            if e < EMIN {
                p = MBITS + 1 - EMIN + (e as integer)
                if p < 0 or (p == 0 and x.mant.sticky((x.mant.length() as uint) * W - 1) == 0) {
                    if x.neg_field {
                        let z: float32 = 0.0
                        return (-z, ABOVE)
                    }
                    return (0.0, BELOW)
                }
                if p == 0 {
                    if x.neg_field {
                        return (-math::SMALLEST_NONZERO_FLOAT32, BELOW)
                    }
                    return (math::SMALLEST_NONZERO_FLOAT32, ABOVE)
                }
            }
            let mutable r = FloatValue {}
            r.prec_field = p as uint32
            r.set(x)
            e = r.exp - 1
            if r.form == INF or e > EMAX {
                if x.neg_field {
                    return (math::inf(-1) as float32, BELOW)
                }
                return (math::inf(+1) as float32, ABOVE)
            }
            let mutable sign: uint32 = 0
            let mutable bexp: uint32 = 0
            let mutable mant: uint32 = 0
            if x.neg_field {
                sign = 1 << (FBITS - 1)
            }
            if e < EMIN {
                p = MBITS + 1 - EMIN + (e as integer)
                mant = msb32(r.mant) >> ((FBITS - p) as uint)
            } else {
                bexp = ((e + BIAS) as uint32) << MBITS
                mant = (msb32(r.mant) >> EBITS) & ((1 << MBITS) - 1)
            }
            return (math::float32frombits(sign | bexp | mant), r.acc_field)
        }
        ZERO => {
            if x.neg_field {
                let z: float32 = 0.0
                return (-z, EXACT)
            }
            return (0.0, EXACT)
        }
        INF => {
            if x.neg_field {
                return (math::inf(-1) as float32, EXACT)
            }
            return (math::inf(+1) as float32, EXACT)
        }
    }
    panic("unreachable")
}

// FloatValue.float64 returns the float64 value nearest to x. If x is too small to be
// represented by a float64 (|x| < `math::SMALLEST_NONZERO_FLOAT64`), the result
// is (0, `BELOW`) or (-0, `ABOVE`), respectively, depending on the sign of x.
// If x is too large to be represented by a float64 (|x| > `math::MAX_FLOAT64`),
// the result is (+Inf, `ABOVE`) or (-Inf, `BELOW`), depending on the sign of x.
export function (mutable x: &FloatValue).float64() -> (float, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    when x.form is {
        FINITE => {
            const FBITS = 64
            const MBITS = 52
            const EBITS = FBITS - MBITS - 1
            const BIAS = (1 << (EBITS - 1)) - 1
            const DMIN = 1 - BIAS - MBITS
            const EMIN = 1 - BIAS
            const EMAX = BIAS
            let mutable e = x.exp - 1
            let mutable p = MBITS + 1
            if e < EMIN {
                p = MBITS + 1 - EMIN + (e as integer)
                if p < 0 or (p == 0 and x.mant.sticky((x.mant.length() as uint) * W - 1) == 0) {
                    if x.neg_field {
                        let z: float = 0.0
                        return (-z, ABOVE)
                    }
                    return (0.0, BELOW)
                }
                if p == 0 {
                    if x.neg_field {
                        return (-math::SMALLEST_NONZERO_FLOAT64, BELOW)
                    }
                    return (math::SMALLEST_NONZERO_FLOAT64, ABOVE)
                }
            }
            let mutable r = FloatValue {}
            r.prec_field = p as uint32
            r.set(x)
            e = r.exp - 1
            if r.form == INF or e > EMAX {
                if x.neg_field {
                    return (math::inf(-1), BELOW)
                }
                return (math::inf(+1), ABOVE)
            }
            let mutable sign: uint64 = 0
            let mutable bexp: uint64 = 0
            let mutable mant: uint64 = 0
            if x.neg_field {
                sign = 1 << (FBITS - 1)
            }
            if e < EMIN {
                p = MBITS + 1 - EMIN + (e as integer)
                mant = msb64(r.mant) >> ((FBITS - p) as uint)
            } else {
                bexp = ((e + BIAS) as uint64) << MBITS
                mant = (msb64(r.mant) >> EBITS) & ((1 << MBITS) - 1)
            }
            return (math::float64frombits(sign | bexp | mant), r.acc_field)
        }
        ZERO => {
            if x.neg_field {
                let z: float = 0.0
                return (-z, EXACT)
            }
            return (0.0, EXACT)
        }
        INF => {
            if x.neg_field {
                return (math::inf(-1), EXACT)
            }
            return (math::inf(+1), EXACT)
        }
    }
    panic("unreachable")
}

// FloatValue.int returns the result of truncating x towards zero;
// or nil if x is an infinity.
// The result is `EXACT` if x.IsInt(); otherwise it is `BELOW`
// for x > 0, and `ABOVE` for x < 0.
// If a non-nil *`Int` argument z is provided, `Int` stores
// the result in z instead of allocating a new `Int`.
export function (mutable x: &FloatValue).int(mutable z: &Int) -> (&Int, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    if z == nil and x.form <= FINITE {
        z = &Int {}
    }
    when x.form is {
        FINITE => {
            let mutable acc = make_acc(x.neg_field)
            if x.exp <= 0 {
                return (z.set_int64(0), acc)
            }
            let all_bits = (x.mant.length() as uint) * W
            let exp = x.exp as uint
            if x.min_prec() <= exp {
                acc = EXACT
            }
            if z == nil {
                z = &Int {}
            }
            z.neg_field = x.neg_field
            when {
                exp > all_bits => {
                    z.abs_field = z.abs_field.lsh(x.mant, exp - all_bits)
                }
                exp < all_bits => {
                    z.abs_field = z.abs_field.rsh(x.mant, all_bits - exp)
                }
                _ => {
                    z.abs_field = z.abs_field.set(x.mant)
                }
            }
            return (z, acc)
        }
        ZERO => {
            return (z.set_int64(0), EXACT)
        }
        INF => {
            return (nil, make_acc(x.neg_field))
        }
    }
    panic("unreachable")
}

// FloatValue.rat returns the rational number corresponding to x;
// or nil if x is an infinity.
// The result is `EXACT` if x is not an Inf.
// If a non-nil *`Rat` argument z is provided, `Rat` stores
// the result in z instead of allocating a new `Rat`.
export function (mutable x: &FloatValue).rat(mutable z: &Rat) -> (&Rat, Accuracy) {
    if DEBUG_FLOAT {
        x.validate()
    }
    if z == nil and x.form <= FINITE {
        z = &Rat {}
    }
    when x.form is {
        FINITE => {
            let all_bits = (x.mant.length() as int32) * W
            z.a.neg_field = x.neg_field
            when {
                x.exp > all_bits => {
                    z.a.abs_field = z.a.abs_field.lsh(x.mant, (x.exp - all_bits) as uint)
                    z.b.abs_field = z.b.abs_field[..<0]
                }
                x.exp < all_bits => {
                    z.a.abs_field = z.a.abs_field.set(x.mant)
                    let t = z.b.abs_field.set_uint64(1)
                    z.b.abs_field = t.lsh(t, (all_bits - x.exp) as uint)
                    z.norm()
                }
                _ => {
                    z.a.abs_field = z.a.abs_field.set(x.mant)
                    z.b.abs_field = z.b.abs_field[..<0]
                }
            }
            return (z, EXACT)
        }
        ZERO => {
            return (z.set_int64(0), EXACT)
        }
        INF => {
            return (nil, make_acc(x.neg_field))
        }
    }
    panic("unreachable")
}

// FloatValue.abs sets z to the (possibly rounded) value |x| (the absolute value of x)
// and returns z.
export function (mutable z: &FloatValue).abs(x: &FloatValue) -> &FloatValue {
    z.set(x)
    z.neg_field = false
    return z
}

// FloatValue.neg sets z to the (possibly rounded) value of x with its sign negated,
// and returns z.
export function (mutable z: &FloatValue).neg(x: &FloatValue) -> &FloatValue {
    z.set(x)
    z.neg_field = not z.neg_field
    return z
}

//go:linkname validate_binary_operands math/big.validateBinaryOperands
function validate_binary_operands(x: &FloatValue, y: &FloatValue) {
    if not DEBUG_FLOAT {
        panic("validateBinaryOperands called but debugFloat is not set")
    }
    if x.mant.length() == 0 {
        panic("empty mantissa for x")
    }
    if y.mant.length() == 0 {
        panic("empty mantissa for y")
    }
}

// z = x + y, ignoring signs of x and y for the addition
// but using the sign of z for rounding the result.
// x and y must have a non-empty mantissa and valid exponent.
function (mutable z: &FloatValue).uadd(x: &FloatValue, y: &FloatValue) {
    if DEBUG_FLOAT {
        validate_binary_operands(x, y)
    }
    let mutable ex = (x.exp as int64) - (x.mant.length() as int64) * W
    let ey = (y.exp as int64) - (y.mant.length() as int64) * W
    let al = alias(z.mant, x.mant) or alias(z.mant, y.mant)
    when {
        ex < ey => {
            if al {
                let t = (nil as Nat).lsh(y.mant, (ey - ex) as uint)
                z.mant = z.mant.add(x.mant, t)
            } else {
                z.mant = z.mant.lsh(y.mant, (ey - ex) as uint)
                z.mant = z.mant.add(x.mant, z.mant)
            }
        }
        ex > ey => {
            if al {
                let t = (nil as Nat).lsh(x.mant, (ex - ey) as uint)
                z.mant = z.mant.add(t, y.mant)
            } else {
                z.mant = z.mant.lsh(x.mant, (ex - ey) as uint)
                z.mant = z.mant.add(z.mant, y.mant)
            }
            ex = ey
        }
        _ => {
            z.mant = z.mant.add(x.mant, y.mant)
        }
    }
    z.set_exp_and_round(ex + (z.mant.length() as int64) * W - fnorm(z.mant), 0)
}

// z = x - y for |x| > |y|, ignoring signs of x and y for the subtraction
// but using the sign of z for rounding the result.
// x and y must have a non-empty mantissa and valid exponent.
function (mutable z: &FloatValue).usub(x: &FloatValue, y: &FloatValue) {
    if DEBUG_FLOAT {
        validate_binary_operands(x, y)
    }
    let mutable ex = (x.exp as int64) - (x.mant.length() as int64) * W
    let ey = (y.exp as int64) - (y.mant.length() as int64) * W
    let al = alias(z.mant, x.mant) or alias(z.mant, y.mant)
    when {
        ex < ey => {
            if al {
                let t = (nil as Nat).lsh(y.mant, (ey - ex) as uint)
                z.mant = t.sub(x.mant, t)
            } else {
                z.mant = z.mant.lsh(y.mant, (ey - ex) as uint)
                z.mant = z.mant.sub(x.mant, z.mant)
            }
        }
        ex > ey => {
            if al {
                let t = (nil as Nat).lsh(x.mant, (ex - ey) as uint)
                z.mant = t.sub(t, y.mant)
            } else {
                z.mant = z.mant.lsh(x.mant, (ex - ey) as uint)
                z.mant = z.mant.sub(z.mant, y.mant)
            }
            ex = ey
        }
        _ => {
            z.mant = z.mant.sub(x.mant, y.mant)
        }
    }
    if z.mant.length() == 0 {
        z.acc_field = EXACT
        z.form = ZERO
        z.neg_field = false
        return
    }
    z.set_exp_and_round(ex + (z.mant.length() as int64) * W - fnorm(z.mant), 0)
}

// z = x * y, ignoring signs of x and y for the multiplication
// but using the sign of z for rounding the result.
// x and y must have a non-empty mantissa and valid exponent.
function (mutable z: &FloatValue).umul(x: &FloatValue, y: &FloatValue) {
    if DEBUG_FLOAT {
        validate_binary_operands(x, y)
    }
    let e = (x.exp as int64) + (y.exp as int64)
    if x == y {
        z.mant = z.mant.sqr(nil, x.mant)
    } else {
        z.mant = z.mant.mul(nil, x.mant, y.mant)
    }
    z.set_exp_and_round(e - fnorm(z.mant), 0)
}

// z = x / y, ignoring signs of x and y for the division
// but using the sign of z for rounding the result.
// x and y must have a non-empty mantissa and valid exponent.
function (mutable z: &FloatValue).uquo(x: &FloatValue, y: &FloatValue) {
    if DEBUG_FLOAT {
        validate_binary_operands(x, y)
    }
    let n = ((z.prec_field / W) as integer) + 1
    let mutable xadj = x.mant
    {
        let d = n - x.mant.length() + y.mant.length()
        if d > 0 {
            xadj = Nat::with_length(x.mant.length() + d)
            xadj[d..].copy_from(x.mant)
        }
    }
    let d = xadj.length() - y.mant.length()
    let mutable stk = get_stack()
    defer stk.free()
    let mutable r: Nat = nil
    (z.mant, r) = z.mant.div(stk, nil, xadj, y.mant)
    let e = (x.exp as int64) - (y.exp as int64) - ((d - z.mant.length()) as int64) * W
    let mutable sbit: uint = 0
    if r.length() > 0 {
        sbit = 1
    }
    z.set_exp_and_round(e - fnorm(z.mant), sbit)
}

// FloatValue.ucmp returns -1, 0, or +1, depending on whether
// |x| < |y|, |x| == |y|, or |x| > |y|.
// x and y must have a non-empty mantissa and valid exponent.
function (x: &FloatValue).ucmp(y: &FloatValue) -> integer {
    if DEBUG_FLOAT {
        validate_binary_operands(x, y)
    }
    when {
        x.exp < y.exp => {
            return -1
        }
        x.exp > y.exp => {
            return +1
        }
    }
    let mutable i = x.mant.length()
    let mutable j = y.mant.length()
    while i > 0 or j > 0 {
        let mutable xm: Word = 0
        let mutable ym: Word = 0
        if i > 0 {
            i -= 1
            xm = x.mant[i]
        }
        if j > 0 {
            j -= 1
            ym = y.mant[j]
        }
        when {
            xm < ym => {
                return -1
            }
            xm > ym => {
                return +1
            }
        }
    }
    return 0
}

// FloatValue.add sets z to the rounded sum x+y and returns z. If z's precision is 0,
// it is changed to the larger of x's or y's precision before the operation.
// Rounding is performed according to z's precision and rounding mode; and
// z's accuracy reports the result error relative to the exact (not rounded)
// result. Add panics with `ErrNaN` if x and y are infinities with opposite
// signs. The value of z is undefined in that case.
export function (mutable z: &FloatValue).add(mutable x: &FloatValue, mutable y: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
        y.validate()
    }
    if z.prec_field == 0 {
        z.prec_field = max(x.prec_field, y.prec_field)
    }
    if x.form == FINITE and y.form == FINITE {
        let yneg = y.neg_field
        z.neg_field = x.neg_field
        if x.neg_field == yneg {
            z.uadd(x, y)
        } else {
            if x.ucmp(y) > 0 {
                z.usub(x, y)
            } else {
                z.neg_field = not z.neg_field
                z.usub(y, x)
            }
        }
        if z.form == ZERO and z.mode_field == TO_NEGATIVE_INF and z.acc_field == EXACT {
            z.neg_field = true
        }
        return z
    }
    if x.form == INF and y.form == INF and x.neg_field != y.neg_field {
        z.acc_field = EXACT
        z.form = ZERO
        z.neg_field = false
        panic(ErrNaN { msg: "addition of infinities with opposite signs" })
    }
    if x.form == ZERO and y.form == ZERO {
        z.acc_field = EXACT
        z.form = ZERO
        z.neg_field = x.neg_field and y.neg_field
        return z
    }
    if x.form == INF or y.form == ZERO {
        return z.set(x)
    }
    return z.set(y)
}

// FloatValue.sub sets z to the rounded difference x-y and returns z.
// Precision, rounding, and accuracy reporting are as for `FloatValue.add`.
// Sub panics with `ErrNaN` if x and y are infinities with equal
// signs. The value of z is undefined in that case.
export function (mutable z: &FloatValue).sub(mutable x: &FloatValue, mutable y: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
        y.validate()
    }
    if z.prec_field == 0 {
        z.prec_field = max(x.prec_field, y.prec_field)
    }
    if x.form == FINITE and y.form == FINITE {
        let yneg = y.neg_field
        z.neg_field = x.neg_field
        if x.neg_field != yneg {
            z.uadd(x, y)
        } else {
            if x.ucmp(y) > 0 {
                z.usub(x, y)
            } else {
                z.neg_field = not z.neg_field
                z.usub(y, x)
            }
        }
        if z.form == ZERO and z.mode_field == TO_NEGATIVE_INF and z.acc_field == EXACT {
            z.neg_field = true
        }
        return z
    }
    if x.form == INF and y.form == INF and x.neg_field == y.neg_field {
        z.acc_field = EXACT
        z.form = ZERO
        z.neg_field = false
        panic(ErrNaN { msg: "subtraction of infinities with equal signs" })
    }
    if x.form == ZERO and y.form == ZERO {
        z.acc_field = EXACT
        z.form = ZERO
        z.neg_field = x.neg_field and not y.neg_field
        return z
    }
    if x.form == INF or y.form == ZERO {
        return z.set(x)
    }
    return z.neg(y)
}

// FloatValue.mul sets z to the rounded product x*y and returns z.
// Precision, rounding, and accuracy reporting are as for `FloatValue.add`.
// Mul panics with `ErrNaN` if one operand is zero and the other
// operand an infinity. The value of z is undefined in that case.
export function (mutable z: &FloatValue).mul(mutable x: &FloatValue, mutable y: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
        y.validate()
    }
    if z.prec_field == 0 {
        z.prec_field = max(x.prec_field, y.prec_field)
    }
    z.neg_field = x.neg_field != y.neg_field
    if x.form == FINITE and y.form == FINITE {
        z.umul(x, y)
        return z
    }
    z.acc_field = EXACT
    if (x.form == ZERO and y.form == INF) or (x.form == INF and y.form == ZERO) {
        z.form = ZERO
        z.neg_field = false
        panic(ErrNaN { msg: "multiplication of zero with infinity" })
    }
    if x.form == INF or y.form == INF {
        z.form = INF
        return z
    }
    z.form = ZERO
    return z
}

// FloatValue.quo sets z to the rounded quotient x/y and returns z.
// Precision, rounding, and accuracy reporting are as for `FloatValue.add`.
// Quo panics with `ErrNaN` if both operands are zero or infinities.
// The value of z is undefined in that case.
export function (mutable z: &FloatValue).quo(mutable x: &FloatValue, mutable y: &FloatValue) -> &FloatValue {
    if DEBUG_FLOAT {
        x.validate()
        y.validate()
    }
    if z.prec_field == 0 {
        z.prec_field = max(x.prec_field, y.prec_field)
    }
    z.neg_field = x.neg_field != y.neg_field
    if x.form == FINITE and y.form == FINITE {
        z.uquo(x, y)
        return z
    }
    z.acc_field = EXACT
    if (x.form == ZERO and y.form == ZERO) or (x.form == INF and y.form == INF) {
        z.form = ZERO
        z.neg_field = false
        panic(ErrNaN { msg: "division of zero by zero or infinity by infinity" })
    }
    if x.form == ZERO or y.form == INF {
        z.form = ZERO
        return z
    }
    z.form = INF
    return z
}

// FloatValue.cmp compares x and y and returns:
// - -1 if x < y;
// - 0 if x == y (incl. -0 == 0, -Inf == -Inf, and +Inf == +Inf);
// - +1 if x > y.
export function (mutable x: &FloatValue).cmp(mutable y: &FloatValue) -> integer {
    if DEBUG_FLOAT {
        x.validate()
        y.validate()
    }
    let mx = x.ord()
    let my = y.ord()
    when {
        mx < my => {
            return -1
        }
        mx > my => {
            return +1
        }
    }
    when mx is {
        -1 => {
            return y.ucmp(x)
        }
        +1 => {
            return x.ucmp(y)
        }
    }
    return 0
}

// FloatValue.ord classifies x and returns:
// -2 if -Inf == x
// -1 if -Inf < x < 0
// 0 if x == 0 (signed or unsigned)
// +1 if 0 < x < +Inf
// +2 if x == +Inf
function (x: &FloatValue).ord() -> integer {
    let mutable m: integer = 0
    when x.form is {
        FINITE => {
            m = 1
        }
        ZERO => {
            return 0
        }
        INF => {
            m = 2
        }
    }
    if x.neg_field {
        m = -m
    }
    return m
}
