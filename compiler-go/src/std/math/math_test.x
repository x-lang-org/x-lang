module std.math_test

import std.math
import testing

export function test_math_core(t: &testing::T) {
    if math::abs(-7.5) != 7.5 or math::sqrt(9.0) != 3.0 {
        t.Errorf("abs/sqrt failed")
    }
    if math::floor(2.9) != 2.0 or math::ceil(2.1) != 3.0 or math::trunc(-2.9) != -2.0 {
        t.Errorf("floor/ceil/trunc failed")
    }
    if math::max(3.0, 9.0) != 9.0 or math::min(3.0, 9.0) != 3.0 {
        t.Errorf("max/min failed")
    }
    let (ip, fp) = math::modf(-3.25)
    if ip != -3.0 or fp != -0.25 {
        t.Errorf("modf(-3.25) = (%v, %v)", ip, fp)
    }
    if math::hypot(3.0, 4.0) != 5.0 {
        t.Errorf("hypot(3,4) = %v, want 5", math::hypot(3.0, 4.0))
    }
    if math::abs(math::log(math::E) - 1.0) > 1e-12 {
        t.Errorf("log(E) failed")
    }
    if math::abs(math::exp(0.0) - 1.0) > 1e-12 or math::abs(math::pow(2.0, 10.0) - 1024.0) > 1e-9 {
        t.Errorf("exp/pow failed")
    }
    if math::abs(math::sin(0.0)) > 1e-12 or math::abs(math::cos(0.0) - 1.0) > 1e-12 {
        t.Errorf("sin/cos failed")
    }
    if not math::is_nan(math::nan()) or not math::is_inf(math::inf(1), 1) {
        t.Errorf("is_nan/is_inf failed")
    }
    if math::float64frombits(math::float64bits(3.14)) != 3.14 {
        t.Errorf("float64bits roundtrip failed")
    }
}
