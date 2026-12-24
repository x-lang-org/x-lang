// Differential test: pure-X math float helpers vs historical runtime libm
// primitives (frexp, modf, ldexp/scalbn, copysign, lrint/llrint/lround/llround,
// is_normal, canonicalize, nan/inf).
import math
import testing
import limits

function same_float(a: float, b: float) -> boolean {
    if a != a and b != b then { return true }
    if a != a or b != b then { return false }
    return a == b
}

function check_helper(x: float) -> boolean {
    let (fa, fb) = math.frexp(x)
    let rf = _runtime_math_frexp_frac(x)
    let re = _runtime_math_frexp_exp(x)
    testing.is_true(same_float(fa, rf), "frexp frac")
    testing.equal(fb, re, "frexp exp")
    let (mf, mi) = math.modf(x)
    testing.is_true(same_float(mf, _runtime_math_modf_frac(x)), "modf frac")
    testing.is_true(same_float(mi, _runtime_math_modf_int(x)), "modf int")
    testing.equal(math.is_normal(x), _runtime_math_is_normal(x), "is_normal")
    let c = math.copysign(x, -1.0)
    let rc = _runtime_math_copysign(x, -1.0)
    testing.is_true(same_float(c, rc), "copysign -1")
    let c2 = math.copysign(x, 1.0)
    let rc2 = _runtime_math_copysign(x, 1.0)
    testing.is_true(same_float(c2, rc2), "copysign 1")
    if math.is_finite(x) and abs(x) < 4.0e18 then {
        testing.equal(math.lrint(x), _runtime_math_lrint(x), "lrint")
        testing.equal(math.llrint(x), _runtime_math_llrint(x), "llrint")
        testing.equal(math.lround(x), _runtime_math_lround(x), "lround")
        testing.equal(math.llround(x), _runtime_math_llround(x), "llround")
    }
    if math.is_finite(x) then {
        let exps = [-1074, -1070, -64, -1, 0, 1, 10, 63, 100, 1023]
        let mutable k = 0
        while k < exps.length() {
            let e = exps[k]
            let scaled = math.ldexp(x, e)
            let expected = _runtime_math_ldexp(x, e)
            testing.is_true(same_float(scaled, expected), "ldexp")
            testing.is_true(same_float(math.scalbn(x, e), expected), "scalbn")
            k += 1
        }
    }
    return true
}

function main() -> integer {
    let z = 0.0
    let inf = math.inf(1)
    let nanv = math.nan()
    let values = [
        0.0, -0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5, 2.5, -2.5, 3.5, -3.5,
        0.75, -0.75, 0.1, -0.1, 12.345, -12.345, 1e-300, -1e-300, 5e-324, -5e-324,
        1e-320, -1e-320, limits.FLOAT_MIN, -limits.FLOAT_MIN, limits.FLOAT_MAX, -limits.FLOAT_MAX,
        1e20, -1e20, 1e300, -1e300, 4503599627370495.5, 9007199254740991.0,
        inf, -inf, nanv, nanv - nanv,
    ]
    let mutable i = 0
    while i < values.length() {
        check_helper(values[i])
        i += 1
    }
    testing.is_true(same_float(math.canonicalize(nanv), nanv), "canonicalize")
    testing.is_false(math.is_signaling(nanv), "is_signaling")
    testing.is_true(math.is_nan(math.canonicalize(nanv)))
    print("math float helper diff ok")
    return 0
}
