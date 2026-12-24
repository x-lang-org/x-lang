// X standard library: operating system signal polling interface (module signal)
//
// Signal support is deliberately a polling interface rather than a callback
// API: invoking X function values directly from asynchronous signal context
// is restricted, and the runtime lock cannot be held across a signal.  signal.watch installs a runtime handler
// that only sets an atomic flag; callers poll with signal.pending or consume
// the flag with signal.take.  The six signals below form the cross-platform
// subset supported on both Windows C runtime and POSIX systems.  Calling
// signal.default restores the operating system default action.

module signal

import errors

choice Signal {
    interrupt,
    terminate,
    abort_process,
    floating_point_error,
    illegal_instruction,
    segmentation_violation,
}

function signal_code(sig: Signal) -> integer {
    when sig is {
        Signal.interrupt => { return 0 }
        Signal.terminate => { return 1 }
        Signal.abort_process => { return 2 }
        Signal.floating_point_error => { return 3 }
        Signal.illegal_instruction => { return 4 }
        Signal.segmentation_violation => { return 5 }
    }
}

function signal_watch(sig: Signal) -> Result<unit, Error> {
    let (status, payload) = _runtime_signal_watch(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function signal_raise(sig: Signal) -> Result<unit, Error> {
    let (status, payload) = _runtime_signal_raise(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function signal_pending(sig: Signal) -> Result<boolean, Error> {
    let (status, payload) = _runtime_signal_pending(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function signal_take(sig: Signal) -> Result<boolean, Error> {
    let (status, payload) = _runtime_signal_take(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function signal_ignore(sig: Signal) -> Result<unit, Error> {
    let (status, payload) = _runtime_signal_ignore(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function signal_default(sig: Signal) -> Result<unit, Error> {
    let (status, payload) = _runtime_signal_default(signal_code(sig))
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}
