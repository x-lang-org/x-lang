// X standard library compatibility layer: stack backtraces (module stacktrace)
//
// Captures return addresses with CaptureStackBackTrace on Windows or
// backtrace() on POSIX, and symbolizes them with DbgHelp or dladdr.

module stacktrace

import errors
import strings

function stacktrace_addresses(skip: integer = 0, max_frames: integer = 32) -> Result<[integer], Error> {
    let (status, payload) = _runtime_backtrace_addresses(skip, max_frames)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function stacktrace_symbolize(address: integer) -> string {
    return _runtime_backtrace_symbolize(address)
}

function stacktrace_capture(skip: integer = 0) -> Result<[string], Error> {
    let (status, payload) = _runtime_backtrace_capture(skip)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function stacktrace_capture_text(skip: integer = 0) -> Result<string, Error> {
    let result = stacktrace_capture(skip)
    when result is {
        Result.ok(value: lines) => {
            return Result.ok(value: strings.join(lines, "\n"))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
}
