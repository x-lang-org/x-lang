// Differential test: pure-X elementary functions in math.x against the
// historical runtime libm primitives (accepting NaN agreement, relative
// tolerance as documented in each group).
import math
import testing

function relative_error(a: float, b: float) -> float {
    if a == b then {
        return 0.0
    }
    let d = abs(a - b)
    let mutable m = abs(a)
    if abs(b) > m then {
        m = abs(b)
    }
    if m == 0.0 then {
        return d
    }
    return d / m
}

function agree_close(a: float, b: float, tolerance: float) -> boolean {
    if a != a and b != b then {
        return true
    }
    if a != a or b != b then {
        return false
    }
    let e = relative_error(a, b)
    return e <= tolerance
}

function check_real(x: float) -> boolean {
    testing.is_true(agree_close(math.sin(x), _runtime_math_sin(x), 1.0e-9), "sin")
    testing.is_true(agree_close(math.cos(x), _runtime_math_cos(x), 1.0e-9), "cos")
    testing.is_true(agree_close(math.tan(x), _runtime_math_tan(x), 1.0e-8), "tan")
    testing.is_true(agree_close(math.atan(x), _runtime_math_atan(x), 1.0e-9), "atan")
    testing.is_true(agree_close(math.sinh(x), _runtime_math_sinh(x), 1.0e-9), "sinh")
    testing.is_true(agree_close(math.cosh(x), _runtime_math_cosh(x), 1.0e-9), "cosh")
    testing.is_true(agree_close(math.tanh(x), _runtime_math_tanh(x), 1.0e-9), "tanh")
    testing.is_true(agree_close(math.exp(x), _runtime_math_exp(x), 1.0e-9), "exp")
    testing.is_true(agree_close(math.exp2(x), _runtime_math_exp2(x), 1.0e-9), "exp2")
    testing.is_true(agree_close(math.expm1(x), _runtime_math_expm1(x), 1.0e-8), "expm1")
    testing.is_true(agree_close(math.asinpi(x), _runtime_math_asinpi(x), 1.0e-8), "asinpi")
    testing.is_true(agree_close(math.acospi(x), _runtime_math_acospi(x), 1.0e-8), "acospi")
    testing.is_true(agree_close(math.atanpi(x), _runtime_math_atanpi(x), 1.0e-8), "atanpi")
    testing.is_true(agree_close(math.erf(x), _runtime_math_erf(x), 1.0e-6), "erf")
    testing.is_true(agree_close(math.erfc(x), _runtime_math_erfc(x), 1.0e-6), "erfc")
    testing.is_true(agree_close(math.tgamma(x + 0.1), _runtime_math_tgamma(x + 0.1), 1.0e-7), "tgamma")
    testing.is_true(agree_close(math.lgamma(x + 0.1), _runtime_math_lgamma(x + 0.1), 1.0e-6), "lgamma")
    if x >= -1.0 and x <= 1.0 then {
        testing.is_true(agree_close(math.asin(x), _runtime_math_asin(x), 1.0e-9), "asin")
        testing.is_true(agree_close(math.acos(x), _runtime_math_acos(x), 1.0e-9), "acos")
        testing.is_true(agree_close(math.atanh(x), _runtime_math_atanh(x), 1.0e-8), "atanh")
    }
    return true
}

function check_positive(x: float) -> boolean {
    testing.is_true(agree_close(math.log(x), _runtime_math_log(x), 1.0e-9), "log")
    testing.is_true(agree_close(math.log10(x), _runtime_math_log10(x), 1.0e-8), "log10")
    testing.is_true(agree_close(math.log2(x), _runtime_math_log2(x), 1.0e-8), "log2")
    testing.is_true(agree_close(math.log1p(x), _runtime_math_log1p(x), 1.0e-8), "log1p")
    testing.is_true(agree_close(math.rsqrt(x), _runtime_math_rsqrt(x), 1.0e-9), "rsqrt")
    testing.is_true(agree_close(math.cbrt(x), _runtime_math_cbrt(x), 1.0e-9), "cbrt")
    testing.is_true(agree_close(math.acosh(x + 1.0), _runtime_math_acosh(x + 1.0), 1.0e-8), "acosh")
    testing.is_true(agree_close(math.asinh(x), _runtime_math_asinh(x), 1.0e-8), "asinh")
    testing.is_true(agree_close(math.hypot(x, 1.0), _runtime_math_hypot(x, 1.0), 1.0e-9), "hypot")
    testing.is_true(agree_close(math.pow(x, 2.5), _runtime_math_pow(x, 2.5), 1.0e-8), "pow")
    testing.is_true(agree_close(math.quantum(x), _runtime_math_quantum(x), 1.0e-12), "quantum")
    testing.is_true(agree_close(math.quantize(x, 0.01), _runtime_math_quantize(x, 0.01), 1.0e-9), "quantize")
    testing.is_true(agree_close(math.remainder(x, 0.3), _runtime_math_remainder(x, 0.3), 1.0e-9), "remainder")
    testing.is_true(agree_close(math.fmod(x, 0.3), _runtime_math_fmod(x, 0.3), 1.0e-9), "fmod")
    testing.is_true(agree_close(math.next_up(x), _runtime_math_nextup(x), 1.0e-12), "next_up")
    return true
}

function main() -> integer {
    let reals = [-10.0, -3.141592653589793, -2.0, -1.5, -1.0, -0.5, -0.1, 0.0, 0.1, 0.5, 0.999, 1.0, 1.5, 2.0, 3.0, 3.141592653589793, 4.0, 10.0, 100.0]
    let positives = [0.001, 0.01, 0.1, 0.5, 1.0, 1.5, 2.0, 3.0, 10.0, 100.0, 1000.0]
    let mutable i = 0
    while i < reals.length() {
        check_real(reals[i])
        i += 1
    }
    i = 0
    while i < positives.length() {
        check_positive(positives[i])
        i += 1
    }
    print("math elementary diff ok")
    return 0
}
