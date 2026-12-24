import cmath
import errors
import fenv
import math
import testing

function main() {
    testing.equal(cmath.fpclassify(0.0 / 0.0), cmath.FP_NAN)
    testing.equal(cmath.fpclassify(1.0 / 0.0), cmath.FP_INFINITE)
    testing.equal(cmath.fpclassify(0.0), cmath.FP_ZERO)
    testing.equal(cmath.fpclassify(1.0e-320), cmath.FP_SUBNORMAL)
    testing.equal(cmath.fpclassify(1.0), cmath.FP_NORMAL)
    testing.is_true(cmath.isgreater(2.0, 1.0))
    testing.is_false(cmath.isgreater(0.0 / 0.0, 1.0))
    testing.is_true(cmath.isunordered(0.0 / 0.0, 1.0))
    testing.is_false(cmath.isunordered(1.0, 2.0))
    testing.is_true(cmath.islessgreater(1.0, 2.0))
    testing.is_false(cmath.islessgreater(1.0, 1.0))
    testing.is_true(cmath.isgreaterequal(2.0, 2.0))
    testing.is_true(cmath.islessequal(2.0, 2.0))
    when cmath.fromfp(2.5, fenv.TONEAREST, 0) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(2.5, fenv.UPWARD, 0) is {
        Result.ok(value: v) => { testing.equal(v, 3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(2.5, fenv.DOWNWARD, 0) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.fromfp(-2.5, fenv.DOWNWARD, 0) is {
        Result.ok(value: v) => { testing.equal(v, -3) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(2.5, fenv.TONEAREST, 0) is {
        Result.ok(value: v) => { testing.equal(v, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(-1.0, fenv.TONEAREST, 0) is {
        Result.ok(value: v) => { testing.fail("negative") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cmath.fromfp(0.0 / 0.0, fenv.TONEAREST, 0) is {
        Result.ok(value: v) => { testing.fail("nan") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cmath.fromfp(300.0, fenv.TONEAREST, 8) is {
        Result.ok(value: v) => { testing.fail("range") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    testing.equal(cmath.ilogb_zero(), math.ilogb(0.0))
    testing.equal(cmath.ilogb_nan(), math.ilogb(0.0 / 0.0))
    print("cmath ok")
}
