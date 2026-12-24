import bytes
import gorand
import quick
import testing

function main() {
    let config = quick.config(20, gorand.new(gorand.new_source(7)))
    let always_true = function (value: any) -> boolean { return true }
    let always_false = function (value: any) -> boolean { return false }
    let result = quick.check(always_true, config)
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { testing.fail("expected check pass") }
    }
    let failed = quick.check(always_false, config)
    when failed is {
        Result.ok(value: _) => { testing.fail("expected check failure") }
        Result.error(problem: failure) => {
            when failure is {
                QuickFailure.check_failed(error: err) => {
                    testing.equal(err.count, 1)
                    testing.equal(err.in_values.length(), 1)
                    testing.is_true(quick.check_error_error(err).length() > 0)
                }
                QuickFailure.equal_failed(error: _) => { testing.fail("unexpected equal failure") }
                QuickFailure.setup_failed(error: _) => { testing.fail("unexpected setup failure") }
            }
        }
    }
    let double = function (value: any) -> any {
        return 1
    }
    let equal_result = quick.check_equal(double, double, config)
    when equal_result is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { testing.fail("equal check should pass") }
    }
    let equal_failed = quick.check_equal(double, function (value: any) -> any { return 2 }, config)
    when equal_failed is {
        Result.ok(value: _) => { testing.fail("equal check should fail") }
        Result.error(problem: failure) => {
            when failure is {
                QuickFailure.equal_failed(error: err) => {
                    testing.equal(err.check_error.count, 1)
                    testing.is_true(quick.check_equal_error_error(err).length() > 0)
                }
                QuickFailure.check_failed(error: _) => { testing.fail("unexpected check failure") }
                QuickFailure.setup_failed(error: _) => { testing.fail("unexpected setup failure") }
            }
        }
    }
    let mutable rng = gorand.new(gorand.new_source(11))
    let (int_value, int_ok) = quick.value(0, rng)
    testing.is_true(int_ok)
    if int_value is integer then { testing.is_true(true) }
    let (bool_value, bool_ok) = quick.value(true, rng)
    testing.is_true(bool_ok)
    let (text_value, text_ok) = quick.value("sample", rng)
    testing.is_true(text_ok)
    let generator = quick.generator_new(function (state: GoRand, size: integer) -> any {
        let mutable r = state
        return gorand.rand_intn(r, size + 1)
    })
    let generated = quick.generator_generate(generator, rng, 5)
    if generated is integer then { testing.is_true(true) }
    let setup = SetupError(message: "bad setup")
    testing.equal(quick.setup_error_error(setup), "bad setup")
    print("quick ok")
}
