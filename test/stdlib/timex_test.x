import errors
import testing
import time
import timex

function main() {
    let d = timex.duration_new(1, 500000000)
    testing.equal(timex.duration_subsec_nanos(d), 500000000)
    testing.equal(timex.duration_subsec_millis(d), 500)
    testing.equal(timex.duration_subsec_micros(d), 500000)
    let zero = timex.duration_zero()
    testing.is_true(time.duration_is_zero(zero))
    testing.equal(time.duration_nanoseconds(timex.duration_from_days(2)), time.duration_nanoseconds(time.hours(48)))
    testing.equal(time.duration_nanoseconds(timex.duration_from_weeks(1)), time.duration_nanoseconds(time.hours(168)))
    let a = time.seconds(3)
    let b = time.seconds(1)
    let diff = timex.duration_abs_diff(a, b)
    testing.equal(time.duration_nanoseconds(diff), 2000000000)
    let sum = timex.duration_checked_add(a, b)
    when sum is {
        Option.some(value: value) => { testing.equal(time.duration_nanoseconds(value), 4000000000) }
        Option.none => { testing.fail("checked add expected") }
    }
    let product = timex.duration_mul_f64(b, 2.5)
    testing.equal(time.duration_nanoseconds(product), 2500000000)
    let parsed = timex.duration_from_secs_f64(1.5)
    when parsed is {
        Result.ok(value: value) => { testing.equal(timex.duration_subsec_millis(value), 500) }
        Result.error(problem: e) => { testing.fail("from secs failed") }
    }
    let epoch = timex.unix_epoch()
    testing.is_true(time.datetime_equal(epoch, timex.unix_epoch()))
    testing.equal(timex.duration_div_duration_floor(time.seconds(7), time.seconds(2)), 3)
    testing.equal(timex.duration_div_duration_ceil(time.seconds(7), time.seconds(2)), 4)
}
