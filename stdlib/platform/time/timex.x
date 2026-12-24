// X standard library: extended Duration/SystemTime helpers (module timex)
//
// The time module provides the core Duration and wall-clock operations.  This
// module adds the Rust duration constructors and arithmetic helpers that need
// overflow-aware combinations (Duration::new, from_days/from_weeks, checked
// and saturating arithmetic, float scaling, subsecond fields) plus a
// SystemTime-style view over the DateTime record.

module timex

import errors
import limits
import math
import time

constant TIMEX_NANOS_PER_SECOND = 1000000000
constant TIMEX_NANOS_PER_MILLI = 1000000
constant TIMEX_NANOS_PER_MICRO = 1000

function timex_duration_zero() -> Duration {
    return time.nanoseconds(0)
}

function timex_nanosecond() -> Duration {
    return time.nanoseconds(1)
}

function timex_microsecond() -> Duration {
    return time.nanoseconds(1000)
}

function timex_millisecond() -> Duration {
    return time.nanoseconds(1000000)
}

function timex_second() -> Duration {
    return time.seconds(1)
}

function timex_duration_max() -> Duration {
    return time.nanoseconds(limits.INTEGER_MAX)
}

function timex_duration_new(secs: integer, nanos: integer) -> Duration {
    let seconds_nanos = math.checked_mul(secs, 1000000000)
    when seconds_nanos is {
        Option.some(value: base) => {
            let total = math.checked_add(base, nanos)
            when total is {
                Option.some(value: value) => { return time.nanoseconds(value) }
                Option.none => {
                    _runtime_fail("timex.duration_new: duration overflow")
                    return time.nanoseconds(0)
                }
            }
        }
        Option.none => {
            _runtime_fail("timex.duration_new: duration overflow")
            return time.nanoseconds(0)
        }
    }
}

function timex_duration_from_days(days: integer) -> Duration {
    when math.checked_mul(days, 86400000000000) is {
        Option.some(value: nanos) => { return time.nanoseconds(nanos) }
        Option.none => {
            _runtime_fail("timex.duration_from_days: duration overflow")
            return time.nanoseconds(0)
        }
    }
}

function timex_duration_from_weeks(weeks: integer) -> Duration {
    when math.checked_mul(weeks, 604800000000000) is {
        Option.some(value: nanos) => { return time.nanoseconds(nanos) }
        Option.none => {
            _runtime_fail("timex.duration_from_weeks: duration overflow")
            return time.nanoseconds(0)
        }
    }
}

function timex_duration_from_micros(micros: integer) -> Duration {
    when math.checked_mul(micros, 1000) is {
        Option.some(value: nanos) => { return time.nanoseconds(nanos) }
        Option.none => {
            _runtime_fail("timex.duration_from_micros: duration overflow")
            return time.nanoseconds(0)
        }
    }
}

function timex_duration_from_nanos_u128(nanos: integer) -> Duration {
    return time.nanoseconds(nanos)
}

function timex_duration_nanos_abs(duration: Duration) -> integer {
    let nanos = time.duration_nanoseconds(duration)
    if nanos < 0 then { return -nanos }
    return nanos
}

function timex_duration_subsec_nanos(duration: Duration) -> integer {
    return timex_duration_nanos_abs(duration) % TIMEX_NANOS_PER_SECOND
}

function timex_duration_subsec_micros(duration: Duration) -> integer {
    return timex_duration_subsec_nanos(duration) / TIMEX_NANOS_PER_MICRO
}

function timex_duration_subsec_millis(duration: Duration) -> integer {
    return timex_duration_subsec_nanos(duration) / TIMEX_NANOS_PER_MILLI
}

function timex_duration_abs_diff(a: Duration, b: Duration) -> Duration {
    let left = time.duration_nanoseconds(a)
    let right = time.duration_nanoseconds(b)
    return time.nanoseconds(math.abs_diff(left, right))
}

function timex_duration_checked_add(a: Duration, b: Duration) -> Option<Duration> {
    let sum = math.checked_add(time.duration_nanoseconds(a), time.duration_nanoseconds(b))
    when sum is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_sub(a: Duration, b: Duration) -> Option<Duration> {
    let diff = math.checked_sub(time.duration_nanoseconds(a), time.duration_nanoseconds(b))
    when diff is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_saturating_add(a: Duration, b: Duration) -> Duration {
    return time.nanoseconds(math.saturating_add(time.duration_nanoseconds(a), time.duration_nanoseconds(b)))
}

function timex_duration_saturating_sub(a: Duration, b: Duration) -> Duration {
    return time.nanoseconds(math.saturating_sub(time.duration_nanoseconds(a), time.duration_nanoseconds(b)))
}

function timex_duration_mul_f64(duration: Duration, factor: float) -> Duration {
    let nanos = time.duration_nanoseconds(duration)
    let result = nanos as float * factor
    if math.is_nan(result) or math.is_infinite(result) then {
        _runtime_fail("timex.duration_mul_f64: non-finite result")
    }
    if result < limits.INTEGER_MIN as float or result > limits.INTEGER_MAX as float then {
        _runtime_fail("timex.duration_mul_f64: duration overflow")
    }
    return time.nanoseconds(math.trunc(result) as integer)
}

function timex_duration_mul_f32(duration: Duration, factor: float) -> Duration {
    return timex_duration_mul_f64(duration, factor)
}

function timex_duration_div_f64(duration: Duration, divisor: float) -> Duration {
    let nanos = time.duration_nanoseconds(duration)
    let result = nanos as float / divisor
    if math.is_nan(result) or math.is_infinite(result) then {
        _runtime_fail("timex.duration_div_f64: non-finite result")
    }
    if result < limits.INTEGER_MIN as float or result > limits.INTEGER_MAX as float then {
        _runtime_fail("timex.duration_div_f64: duration overflow")
    }
    return time.nanoseconds(math.trunc(result) as integer)
}

function timex_duration_div_f32(duration: Duration, divisor: float) -> Duration {
    return timex_duration_div_f64(duration, divisor)
}

function timex_duration_div_duration_f64(a: Duration, b: Duration) -> float {
    let left = time.duration_nanoseconds(a) as float
    let right = time.duration_nanoseconds(b) as float
    return left / right
}

function timex_duration_div_duration_f32(a: Duration, b: Duration) -> float {
    return timex_duration_div_duration_f64(a, b)
}

function timex_duration_div_duration_floor(a: Duration, b: Duration) -> integer {
    let left = time.duration_nanoseconds(a)
    let right = time.duration_nanoseconds(b)
    if right == 0 then { _runtime_fail("timex.duration_div_duration_floor: division by zero") }
    return timex_floor_div(left, right)
}

function timex_duration_div_duration_ceil(a: Duration, b: Duration) -> integer {
    let left = time.duration_nanoseconds(a)
    let right = time.duration_nanoseconds(b)
    if right == 0 then { _runtime_fail("timex.duration_div_duration_ceil: division by zero") }
    let quotient = left / right
    let remainder = left % right
    if remainder != 0 and ((remainder > 0) == (right > 0)) then { return quotient + 1 }
    return quotient
}

function timex_floor_div(a: integer, b: integer) -> integer {
    let quotient = a / b
    let remainder = a % b
    if remainder != 0 and ((remainder > 0) != (b > 0)) then { return quotient - 1 }
    return quotient
}

function timex_duration_as_millis_f64(duration: Duration) -> float {
    return time.duration_nanoseconds(duration) as float / 1000000.0
}

function timex_duration_as_millis_f32(duration: Duration) -> float {
    return timex_duration_as_millis_f64(duration)
}

function timex_duration_from_secs_f64(secs: float) -> Result<Duration, Error> {
    if math.is_nan(secs) or math.is_infinite(secs) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "timex: non-finite seconds"))
    }
    if secs < 0.0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "timex: negative seconds"))
    }
    let nanos = secs * 1000000000.0
    if nanos >= limits.INTEGER_MAX as float then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "timex: duration overflow"))
    }
    return Result.ok(value: time.nanoseconds(math.round(nanos) as integer))
}

function timex_duration_from_secs_f32(secs: float) -> Result<Duration, Error> {
    return timex_duration_from_secs_f64(secs)
}

function timex_try_from_secs_f64(secs: float) -> Result<Duration, Error> {
    return timex_duration_from_secs_f64(secs)
}

function timex_try_from_secs_f32(secs: float) -> Result<Duration, Error> {
    return timex_duration_from_secs_f64(secs)
}

function timex_duration_checked_mul(duration: Duration, factor: integer) -> Option<Duration> {
    let product = math.checked_mul(time.duration_nanoseconds(duration), factor)
    when product is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_div(duration: Duration, divisor: integer) -> Option<Duration> {
    let quotient = math.checked_div(time.duration_nanoseconds(duration), divisor)
    when quotient is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_saturating_mul(duration: Duration, factor: integer) -> Duration {
    return time.nanoseconds(math.saturating_mul(time.duration_nanoseconds(duration), factor))
}

function timex_unix_epoch() -> DateTime {
    let created = time.from_unix_seconds(0, 0, 0)
    when created is {
        Result.ok(value: value) => { return value }
        Result.error(problem: e) => {
            _runtime_fail("timex: unix epoch unavailable")
            return time.now_utc()
        }
    }
}

function timex_duration_checked_neg(duration: Duration) -> Option<Duration> {
    let nanos = time.duration_nanoseconds(duration)
    if nanos == limits.INTEGER_MIN then { return Option.none }
    return Option.some(value: time.nanoseconds(-nanos))
}

function timex_duration_checked_abs(duration: Duration) -> Option<Duration> {
    let nanos = time.duration_nanoseconds(duration)
    if nanos < 0 then {
        return timex_duration_checked_neg(duration)
    }
    return Option.some(value: duration)
}

function timex_duration_checked_from_days(days: integer) -> Option<Duration> {
    when math.checked_mul(days, 86400000000000) is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_from_weeks(weeks: integer) -> Option<Duration> {
    when math.checked_mul(weeks, 604800000000000) is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_from_micros(micros: integer) -> Option<Duration> {
    when math.checked_mul(micros, 1000) is {
        Option.some(value: nanos) => { return Option.some(value: time.nanoseconds(nanos)) }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_from_nanos(secs: integer, nanos: integer) -> Option<Duration> {
    let seconds_nanos = math.checked_mul(secs, 1000000000)
    when seconds_nanos is {
        Option.some(value: base) => {
            let total = math.checked_add(base, nanos)
            when total is {
                Option.some(value: value) => { return Option.some(value: time.nanoseconds(value)) }
                Option.none => { return Option.none }
            }
        }
        Option.none => { return Option.none }
    }
}

function timex_duration_checked_div_duration_floor(a: Duration, b: Duration) -> Option<integer> {
    let left = time.duration_nanoseconds(a)
    let right = time.duration_nanoseconds(b)
    if right == 0 then { return Option.none }
    return Option.some(value: timex_floor_div(left, right))
}

function timex_duration_checked_div_duration_ceil(a: Duration, b: Duration) -> Option<integer> {
    let left = time.duration_nanoseconds(a)
    let right = time.duration_nanoseconds(b)
    if right == 0 then { return Option.none }
    let quotient = left / right
    let remainder = left % right
    if remainder != 0 and ((remainder > 0) == (right > 0)) then {
        return Option.some(value: quotient + 1)
    }
    return Option.some(value: quotient)
}

function timex_duration_as_secs_f64(duration: Duration) -> float {
    return (time.duration_nanoseconds(duration) as float) / 1000000000.0
}

function timex_duration_as_secs_f32(duration: Duration) -> float {
    return timex_duration_as_secs_f64(duration)
}

function timex_duration_as_micros_f64(duration: Duration) -> float {
    return (time.duration_nanoseconds(duration) as float) / 1000.0
}

function timex_duration_as_micros_f32(duration: Duration) -> float {
    return timex_duration_as_micros_f64(duration)
}

function timex_duration_from_millis_f64(millis: float) -> Result<Duration, Error> {
    if math.is_nan(millis) or math.is_infinite(millis) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "timex: non-finite milliseconds"))
    }
    if millis < 0.0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "timex: negative milliseconds"))
    }
    let nanos = millis * 1000000.0
    if nanos >= limits.INTEGER_MAX as float then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "timex: duration overflow"))
    }
    return Result.ok(value: time.nanoseconds(math.round(nanos) as integer))
}

function timex_duration_from_millis_f32(millis: float) -> Result<Duration, Error> {
    return timex_duration_from_millis_f64(millis)
}
