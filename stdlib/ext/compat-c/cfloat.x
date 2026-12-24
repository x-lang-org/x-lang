// X standard library: C <float.h> NaN sentinels (module cfloat)
//
// X has a single binary64 `float` type.  The runtime canonicalizes every NaN
// produced by arithmetic or bit conversion into one quiet NaN value, so
// signaling-NaN payloads are not preserved as distinct values.  The C macro
// FLT_SNAN / DBL_SNAN / LDBL_SNAN denotes a float/double/long-double NaN
// value; cfloat exposes the corresponding X NaN sentinel values and a
// signaling predicate (math.is_signaling detects a signaling NaN bit pattern
// when one is present in a value).

module cfloat

import math

constant CFLOAT_SNAN_BITS = 9218868437227405313
constant CFLOAT_NAN_BITS = 9221120237041090560

// The NaN value corresponding to C's *_SNAN constants.  X floats do not keep
// a distinct signaling payload (the runtime canonicalizes NaN), so this is
// the canonical NaN value; use cfloat.is_snan to test a bit pattern.
constant CFLOAT_SNAN = 0.0 / 0.0
constant CFLOAT_NAN = 0.0 / 0.0
constant CFLOAT_FLT_SNAN = 0.0 / 0.0
constant CFLOAT_DBL_SNAN = 0.0 / 0.0
constant CFLOAT_LDBL_SNAN = 0.0 / 0.0

function cfloat_snan() -> float {
    return CFLOAT_DBL_SNAN
}

function cfloat_nan() -> float {
    return CFLOAT_NAN
}

function cfloat_flt_snan() -> float {
    return CFLOAT_SNAN
}

function cfloat_dbl_snan() -> float {
    return CFLOAT_SNAN
}

function cfloat_ldbl_snan() -> float {
    return CFLOAT_SNAN
}

// Reports whether x carries an IEEE 754 signaling-NaN payload (quiet bit 0,
// non-zero mantissa).  Values created by X arithmetic are quiet NaNs.
function cfloat_is_snan(x: float) -> boolean {
    return math.is_signaling(x)
}

// The signaling-NaN IEEE 754 bit pattern for binary64 (0x7FF0000000000001).
function cfloat_snan_bits() -> integer {
    return CFLOAT_SNAN_BITS
}
