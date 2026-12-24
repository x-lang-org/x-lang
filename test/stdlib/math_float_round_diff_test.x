// Differential test: pure-X math rounding/classification helpers against the
// historical runtime libm primitives.
import math
import testing
import limits

function check_one(x: float) -> boolean {
    testing.equal(math.is_nan(x), _runtime_math_is_nan(x), "is_nan")
    testing.equal(math.is_infinite(x), _runtime_math_is_infinite(x), "is_infinite")
    testing.equal(math.is_finite(x), _runtime_math_is_finite(x), "is_finite")
    if math.is_nan(x) then {
        testing.is_true(math.is_nan(math.floor(x)), "floor nan")
        testing.is_true(math.is_nan(math.ceil(x)), "ceil nan")
        testing.is_true(math.is_nan(math.round(x)), "round nan")
        testing.is_true(math.is_nan(math.trunc(x)), "trunc nan")
        testing.is_true(math.is_nan(math.roundeven(x)), "roundeven nan")
        testing.is_true(math.is_nan(math.rint(x)), "rint nan")
        testing.is_true(math.is_nan(math.round_ties_even(x)), "round_ties_even nan")
        return true
    }
    testing.equal(math.floor(x), _runtime_math_floor(x), "floor")
    testing.equal(math.ceil(x), _runtime_math_ceil(x), "ceil")
    testing.equal(math.round(x), _runtime_math_round(x), "round")
    testing.equal(math.trunc(x), _runtime_math_trunc(x), "trunc")
    testing.equal(math.roundeven(x), _runtime_math_roundeven(x), "roundeven")
    testing.equal(math.rint(x), _runtime_math_rint(x), "rint")
    testing.equal(math.round_ties_even(x), _runtime_math_roundeven(x), "round_ties_even")
    testing.equal(math.signbit(x), _runtime_math_signbit(x), "signbit")
    let frac = math.fract(x)
    let expected_frac = x - _runtime_math_trunc(x)
    if math.is_finite(x) then {
        testing.close_enough(frac, expected_frac, 1.0e-300, "fract")
    }
    return true
}

function main() -> integer {
    let z = 0.0
    let inf = 1.0 / z
    let nanv = z / z
    let values = [
        0.0, -0.0, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 3.5, -3.5,
        0.4, -0.4, 0.6, -0.6, 1.0, -1.0, 2.0, -2.0, 12.345, -12.345,
        0.0000001, -0.0000001, 1e-300, -1e-300, 5e-324, -5e-324,
        4503599627370495.5, -4503599627370495.5,
        9007199254740991.0, -9007199254740991.0, 9007199254740992.0, -9007199254740992.0,
        1e20, -1e20, 1e300, -1e300, 1.7976931348623157e308, -1.7976931348623157e308,
        inf, -inf, inf - inf, -(inf - inf), inf,
    ]
    let mutable i = 0
    while i < values.length() {
        check_one(values[i])
        i += 1
    }
    print("math float round diff ok")
    return 0
}
