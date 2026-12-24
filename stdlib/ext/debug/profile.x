// X standard library compatibility layer: cooperative CPU profiling hooks
// (module profile)
//
// Provides process/thread CPU clocks, an on-demand stack sample recorder, and
// retrieval of recorded samples as raw or symbolized stack strings.

module profile

import errors
import stacktrace

function profile_cpu_ns() -> integer {
    return _runtime_profile_cpu_ns()
}

function profile_thread_ns() -> integer {
    return _runtime_profile_thread_ns()
}

function profile_reset() {
    _runtime_profile_reset()
}

function profile_record(skip: integer = 0) -> Result<unit, Error> {
    let (status, payload) = _runtime_profile_record(skip)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function profile_take() -> Result<[string], Error> {
    let (status, payload) = _runtime_profile_take()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function profile_take_raw() -> Result<[string], Error> {
    let (status, payload) = _runtime_profile_take_raw()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function profile_sample(skip: integer = 0) -> Result<[string], Error> {
    return stacktrace.capture(skip + 1)
}

function profile_cpu_delta_ns(before: integer) -> integer {
    return profile_cpu_ns() - before
}
