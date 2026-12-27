// X standard library: C <errno.h> error codes and the errno accessor (module
// cerrno)
//
// X reports errors as Result<T, Error> values rather than a thread-global
// errno.  This module maps the C error-code macros onto X ErrorKind values
// and provides a per-thread errno cell so C-style code can still read and
// write errno: the cell is stored per runtime thread id in CERRNO_CELLS and
// errno maps to the current thread's cell (initially 0).

module cerrno

import errors
import thread

constant CERRNO_EOK = 0
constant CERRNO_EPERM = 1
constant CERRNO_ENOENT = 2
constant CERRNO_EIO = 5
constant CERRNO_EBADF = 9
constant CERRNO_EAGAIN = 11
constant CERRNO_ENOMEM = 12
constant CERRNO_EACCES = 13
constant CERRNO_EEXIST = 17
constant CERRNO_EINVAL = 22
constant CERRNO_ENOSPC = 28
constant CERRNO_EPIPE = 32
constant CERRNO_EDOM = 33
constant CERRNO_ERANGE = 34
// Portable C errno codes.  X exports the common POSIX/Linux numbering for
// error codes shared across platforms (EPERM..EILSEQ) so C-style errno
// comparisons are stable; platform-specific aliases for EILSEQ/EOVERFLOW are
// normalized through cerrno_normalize below.
constant CERRNO_EILSEQ = 84
constant CERRNO_E2BIG = 7
constant CERRNO_EXDEV = 18
constant CERRNO_EOVERFLOW = 75

record ErrnoEntry {
    thread_id: integer,
    value: integer,
}

constant CERRNO_CELLS: [ErrnoEntry] = []

// errno: current value of the calling thread's error cell.  Until the cell is
// explicitly set, the value mirrors the host runtime's last OS error
// (_runtime_posix_errno: errno on POSIX, GetLastError on Windows) so C-style
// code observing a failed runtime call sees a real error code instead of a
// fabricated zero.  Explicit cerrono_set_errno/clear_errno values take
// precedence for that thread.
function cerrno_errno() -> integer {
    let tid = thread.current_id()
    let mutable i = 0
    while i < CERRNO_CELLS.length() {
        if CERRNO_CELLS[i].thread_id == tid then {
            return CERRNO_CELLS[i].value
        }
        i += 1
    }
    return _runtime_posix_errno()
}

function cerrno_set_errno(value: integer) {
    let tid = thread.current_id()
    let mutable i = 0
    while i < CERRNO_CELLS.length() {
        if CERRNO_CELLS[i].thread_id == tid then {
            let mutable entry = CERRNO_CELLS[i]
            entry.value = value
            return
        }
        i += 1
    }
    CERRNO_CELLS.push(ErrnoEntry(thread_id: tid, value: value))
}

function cerrno_clear_errno() {
    cerrno_set_errno(0)
}

// Maps an X ErrorKind to the closest C errno value.
function cerrno_from_kind(kind: ErrorKind) -> integer {
    when kind is {
        ErrorKind.not_found => { return CERRNO_ENOENT }
        ErrorKind.permission_denied => { return CERRNO_EACCES }
        ErrorKind.already_exists => { return CERRNO_EEXIST }
        ErrorKind.invalid_input => { return CERRNO_EINVAL }
        ErrorKind.invalid_data => { return CERRNO_EILSEQ }
        ErrorKind.out_of_range => { return CERRNO_ERANGE }
        ErrorKind.unsupported => { return CERRNO_EINVAL }
        ErrorKind.interrupted => { return CERRNO_EAGAIN }
        ErrorKind.would_block => { return CERRNO_EAGAIN }
        ErrorKind.io_failure => { return CERRNO_EIO }
        ErrorKind.invalid_state => { return CERRNO_EINVAL }
        ErrorKind.other => { return CERRNO_EIO }
    }
}

// Maps a C errno value onto the X ErrorKind with matching semantics.
function cerrno_to_kind(code: integer) -> ErrorKind {
    if code == CERRNO_EPERM or code == CERRNO_EACCES then {
        return ErrorKind.permission_denied
    }
    if code == CERRNO_ENOENT then {
        return ErrorKind.not_found
    }
    if code == CERRNO_EEXIST then {
        return ErrorKind.already_exists
    }
    if code == CERRNO_EDOM or code == CERRNO_ERANGE or code == CERRNO_EOVERFLOW then {
        return ErrorKind.out_of_range
    }
    if code == CERRNO_EILSEQ then {
        return ErrorKind.invalid_data
    }
    if code == CERRNO_EAGAIN then {
        return ErrorKind.would_block
    }
    if code == CERRNO_EBADF or code == CERRNO_EINVAL or code == CERRNO_E2BIG then {
        return ErrorKind.invalid_input
    }
    if code == CERRNO_ENOMEM or code == CERRNO_EIO or code == CERRNO_EPIPE or code == CERRNO_ENOSPC or code == CERRNO_EXDEV then {
        return ErrorKind.io_failure
    }
    return ErrorKind.other
}

// Stores an Error's kind mapping in errno and returns the Result unchanged.
function cerrno_set_from_error<T>(result: Result<T, Error>) -> Result<T, Error> {
    when result is {
        Result.ok(value: v) => {
            cerrno_clear_errno()
            return Result.ok(value: v)
        }
        Result.error(problem: e) => {
            cerrno_set_errno(cerrno_from_kind(e.kind))
            return Result.error(problem: e)
        }
    }
}
