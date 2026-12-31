// X standard library: errors, Option and Result (module errors)
//
// Standard recoverable failures use Result<T, Error>.  Programmer errors and
// broken invariants are reported by the runtime panic/throw path instead.

module errors

choice ErrorKind {
    not_found,
    permission_denied,
    already_exists,
    invalid_input,
    invalid_data,
    out_of_range,
    unsupported,
    interrupted,
    would_block,
    io_failure,
    invalid_state,
    other,
}

record Error {
    kind: ErrorKind,
    message: string,
    code: integer,
}

choice Option<T> {
    some(value: T),
    none,
}

choice Result<T, E> {
    ok(value: T),
    error(problem: E),
}

function errors_new(kind: ErrorKind, message: string, code: integer = 0) -> Error {
    return Error(kind: kind, message: message, code: code)
}

function errors_is_ok<T, E>(result: Result<T, E>) -> boolean {
    when result is {
        Result.ok(value: v) => {
            return true
        }
        Result.error(problem: e) => {
            return false
        }
    }
}

function errors_is_error<T, E>(result: Result<T, E>) -> boolean {
    when result is {
        Result.ok(value: v) => {
            return false
        }
        Result.error(problem: e) => {
            return true
        }
    }
}

function errors_kind_code(kind: ErrorKind) -> integer {
    when kind is {
        ErrorKind.not_found => { return 0 }
        ErrorKind.permission_denied => { return 1 }
        ErrorKind.already_exists => { return 2 }
        ErrorKind.invalid_input => { return 3 }
        ErrorKind.invalid_data => { return 4 }
        ErrorKind.out_of_range => { return 5 }
        ErrorKind.unsupported => { return 6 }
        ErrorKind.interrupted => { return 7 }
        ErrorKind.would_block => { return 8 }
        ErrorKind.io_failure => { return 9 }
        ErrorKind.invalid_state => { return 10 }
        ErrorKind.other => { return 11 }
    }
}

function errors_kind_from_code(code: integer) -> ErrorKind {
    if code == 0 then { return ErrorKind.not_found }
    if code == 1 then { return ErrorKind.permission_denied }
    if code == 2 then { return ErrorKind.already_exists }
    if code == 3 then { return ErrorKind.invalid_input }
    if code == 4 then { return ErrorKind.invalid_data }
    if code == 5 then { return ErrorKind.out_of_range }
    if code == 6 then { return ErrorKind.unsupported }
    if code == 7 then { return ErrorKind.interrupted }
    if code == 8 then { return ErrorKind.would_block }
    if code == 9 then { return ErrorKind.io_failure }
    if code == 10 then { return ErrorKind.invalid_state }
    return ErrorKind.other
}

// Runtime primitives reserve status 0 for success; recoverable failures carry
// errors_kind_code(kind) + 1 so every failure status is non-zero.
function errors_from_runtime(status: integer, message: string) -> Error {
    return errors_new(kind: errors_kind_from_code(status - 1), message: message)
}

function errors_is_kind<T>(result: Result<T, Error>, kind: ErrorKind) -> boolean {
    when result is {
        Result.ok(value: v) => {
            return false
        }
        Result.error(problem: problem) => {
            return errors_kind_code(problem.kind) == errors_kind_code(kind)
        }
    }
}

function errors_value_or<T, E>(result: Result<T, E>, fallback: T) -> T {
    when result is {
        Result.ok(value: v) => {
            return v
        }
        Result.error(problem: e) => {
            return fallback
        }
    }
}

function errors_is_some<T>(value: Option<T>) -> boolean {
    when value is {
        Option.some(value: v) => {
            return true
        }
        Option.none => {
            return false
        }
    }
}

function errors_option_or<T>(value: Option<T>, fallback: T) -> T {
    when value is {
        Option.some(value: v) => {
            return v
        }
        Option.none => {
            return fallback
        }
    }
}

// Combinators for Option and Result.  These use function values and are
// general-purpose transformations; errors are propagated unchanged.

function errors_option_map<T, U>(value: Option<T>, transform: function(T) -> U) -> Option<U> {
    when value is {
        Option.some(value: v) => {
            return Option.some(value: transform(v))
        }
        Option.none => {
            return Option.none
        }
    }
}

function errors_option_and_then<T, U>(value: Option<T>, transform: function(T) -> Option<U>) -> Option<U> {
    when value is {
        Option.some(value: v) => {
            return transform(v)
        }
        Option.none => {
            return Option.none
        }
    }
}

function errors_option_else<T>(value: Option<T>, fallback: Option<T>) -> Option<T> {
    when value is {
        Option.some(value: v) => {
            return Option.some(value: v)
        }
        Option.none => {
            return fallback
        }
    }
}

function errors_option_is_none<T>(value: Option<T>) -> boolean {
    return not errors_is_some(value)
}

function errors_result_map<T, U, E>(result: Result<T, E>, transform: function(T) -> U) -> Result<U, E> {
    when result is {
        Result.ok(value: v) => {
            return Result.ok(value: transform(v))
        }
        Result.error(problem: problem) => {
            return Result.error(problem: problem)
        }
    }
}

function errors_result_map_error<T, E, F>(result: Result<T, E>, transform: function(E) -> F) -> Result<T, F> {
    when result is {
        Result.ok(value: v) => {
            return Result.ok(value: v)
        }
        Result.error(problem: problem) => {
            return Result.error(problem: transform(problem))
        }
    }
}

function errors_result_and_then<T, U, E>(result: Result<T, E>, transform: function(T) -> Result<U, E>) -> Result<U, E> {
    when result is {
        Result.ok(value: v) => {
            return transform(v)
        }
        Result.error(problem: problem) => {
            return Result.error(problem: problem)
        }
    }
}

function errors_result_map_or<T, U, E>(result: Result<T, E>, fallback: U, transform: function(T) -> U) -> U {
    when result is {
        Result.ok(value: v) => {
            return transform(v)
        }
        Result.error(problem: problem) => {
            return fallback
        }
    }
}

function errors_result_err<T, E>(result: Result<T, E>) -> Option<E> {
    when result is {
        Result.ok(value: v) => {
            return Option.none
        }
        Result.error(problem: problem) => {
            return Option.some(value: problem)
        }
    }
}

function errors_result_ok<T, E>(result: Result<T, E>) -> Option<T> {
    when result is {
        Result.ok(value: v) => {
            return Option.some(value: v)
        }
        Result.error(problem: problem) => {
            return Option.none
        }
    }
}

// ---------------------------------------------------------------- panic sink
//
// Single pure-X panic entry point for the standard library.  Programming
// errors (broken invariants, out-of-range indices, negative counts) call
// errors.panic(message).  It writes the same "X runtime error: <message>"
// line the C runtime's fail primitive produced to stderr and exits with
// status 1, after flushing stdout so output already written appears first.
//
// The sink is expressed in X using the byte/stream builtins the language
// already exposes (_runtime_bytes_from_string, _runtime_io_write/flush on the
// standard handle numbers 1/2/3 and exit_program); the C runtime's
// _runtime_fail is no longer referenced by the standard library.  errors is a
// leaf module, so this file cannot import bytes or io; the sink therefore
// uses those builtins directly instead of the higher-level modules.

function errors_panic(message: string) {
    let (flush_status, flush_payload) = _runtime_io_flush(2)
    let text = "X runtime error: " + message + "\n"
    let data = _runtime_bytes_from_string(text)
    let (write_status, write_payload) = _runtime_io_write(3, data)
    let (flush_err_status, flush_err_payload) = _runtime_io_flush(3)
    exit_program(1)
}
