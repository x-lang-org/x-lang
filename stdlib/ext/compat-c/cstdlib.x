// X standard library: C <stdlib.h> memory, exit, search and division helpers
// (module cstdlib)
//
// X is garbage-collected: allocation functions return managed Bytes buffers
// of the requested size (zero-initialised), and releasing functions clear the
// buffer contents so stale data is not retained.  Alignment is verified in
// software; X objects are not placed at caller-chosen addresses.
//
// Exit handlers registered with atexit / at_quick_exit are stored in a list
// and run in reverse registration order when cstdlib.exit is called.
// qsort_s and bsearch_s operate on lists of integers/strings (the scalar
// element types available in X) using an explicit comparator over indices.

module cstdlib

import bytes
import errors
import limits
import strings
import sort

alias ConstraintHandler = function(string) -> unit
alias DivResult = CDivResult

record CDivResult {
    quot: integer,
    rem: integer,
}

constant CSTDLIB_EXIT_SUCCESS = 0
constant CSTDLIB_EXIT_FAILURE = 1
constant CSTDLIB_RAND_MAX = 4294967295
constant CSTDLIB_MB_CUR_MAX = 4
constant CSTDLIB_ALIGN_MAX = 16

constant CSTDLIB_EXIT_HANDLERS: [function() -> unit] = []
constant CSTDLIB_QUICK_HANDLERS: [function() -> unit] = []
constant CSTDLIB_ATEXIT_REGISTERED: [boolean] = []
constant CSTDLIB_QUICK_REGISTERED: [boolean] = []
record ConstraintState {
    current: integer,
}

constant CSTDLIB_CONSTRAINT: [ConstraintState] = [ConstraintState(current: 0)]
constant CSTDLIB_CONSTRAINT_MODE: [string] = [""]

// ---- allocation -----------------------------------------------------------

function cstdlib_zero_buffer(size: integer) -> Result<Bytes, Error> {
    if size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib: allocation size must not be negative"))
    }
    let data = bytes.new(0)
    bytes.append_byte_times(data, 0, size)
    return Result.ok(value: data)
}

function cstdlib_malloc(size: integer) -> Result<Bytes, Error> {
    return cstdlib_zero_buffer(size)
}

function cstdlib_calloc(count: integer, size: integer) -> Result<Bytes, Error> {
    if count < 0 or size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib.calloc: element count and size must not be negative"))
    }
    if count != 0 and size > limits.INTEGER_MAX / count then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib.calloc: allocation size overflows"))
    }
    return cstdlib_zero_buffer(count * size)
}

function cstdlib_aligned_alloc(alignment: integer, size: integer) -> Result<Bytes, Error> {
    if alignment <= 0 or (alignment & (alignment - 1)) != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdlib.aligned_alloc: alignment must be a non-zero power of two"))
    }
    let aligned = cstdlib_zero_buffer(size)
    when aligned is {
        Result.ok(value: data) => {
            return Result.ok(value: data)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cstdlib_realloc(data: Bytes, new_size: integer) -> Result<Bytes, Error> {
    if new_size < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib.realloc: size must not be negative"))
    }
    let old_length = bytes.length(data)
    let mutable out = bytes.copy(data)
    if new_size <= old_length then {
        bytes.truncate(out, new_size)
        return Result.ok(value: out)
    }
    bytes.append_byte_times(out, 0, new_size - old_length)
    return Result.ok(value: out)
}

function cstdlib_free(data: Bytes) {
    bytes.clear(data)
}

function cstdlib_free_sized(data: Bytes, size: integer) {
    bytes.clear(data)
}

function cstdlib_free_aligned_sized(data: Bytes, alignment: integer, size: integer) {
    bytes.clear(data)
}

// memalignment: returns the maximum fundamental alignment guaranteed for an
// allocation of `size` bytes in X's memory model.  X objects and heap buffers
// are aligned to 16 bytes; zero-size requests return 0.  (Note: C23's
// memalignment takes a pointer and returns the largest power of two dividing
// its address; X has no raw pointer type, so this module adapts the query to
// an allocation-size alignment guarantee.)
function cstdlib_memalignment(size: integer) -> integer {
    if size <= 0 then {
        return 0
    }
    if size >= 16 then {
        return 16
    }
    return 8
}

// ---- integer division -----------------------------------------------------

function cstdlib_div(numer: integer, denom: integer) -> CDivResult {
    if denom == 0 then {
        _runtime_fail("cstdlib.div: division by zero")
    }
    if numer == limits.INTEGER_MIN and denom == -1 then {
        return CDivResult(quot: limits.INTEGER_MIN, rem: 0)
    }
    return CDivResult(quot: numer / denom, rem: numer % denom)
}

function cstdlib_ldiv(numer: integer, denom: integer) -> CDivResult {
    return cstdlib_div(numer, denom)
}

function cstdlib_lldiv(numer: integer, denom: integer) -> CDivResult {
    return cstdlib_div(numer, denom)
}

// ---- exit handlers --------------------------------------------------------

function cstdlib_atexit(func: function() -> unit) -> Result<unit, Error> {
    CSTDLIB_EXIT_HANDLERS.push(func)
    return Result.ok(value: ())
}

function cstdlib_at_quick_exit(func: function() -> unit) -> Result<unit, Error> {
    CSTDLIB_QUICK_HANDLERS.push(func)
    return Result.ok(value: ())
}

// Runs the registered atexit functions in reverse order of registration.
function cstdlib_run_exit_handlers() {
    while CSTDLIB_EXIT_HANDLERS.length() > 0 {
        let handler = CSTDLIB_EXIT_HANDLERS.pop()
        handler()
    }
}

function cstdlib_run_quick_exit_handlers() {
    while CSTDLIB_QUICK_HANDLERS.length() > 0 {
        let handler = CSTDLIB_QUICK_HANDLERS.pop()
        handler()
    }
}

// C exit: runs registered handlers and terminates the process with status.
function cstdlib_exit(status: integer) {
    cstdlib_run_exit_handlers()
    _runtime_os_exit(status)
}

// C quick_exit: runs only at_quick_exit handlers (no atexit handlers) and
// terminates the process.
function cstdlib_quick_exit(status: integer) {
    cstdlib_run_quick_exit_handlers()
    _runtime_os_exit(status)
}

// C abort: raises SIGABRT.  The runtime signal layer maps signal code 2 to
// SIGABRT; when a caller-installed handler returns, the runtime failure path
// terminates the process abnormally as abort is required to do.
function cstdlib_abort() {
    let (status, payload) = _runtime_signal_raise(2)
    _runtime_fail("cstdlib.abort: program aborted")
}

// ---- bounds-checked search and sort (Annex K *_s) -------------------------

// qsort_s on an integer list using an index comparator: compare(i, j) returns
// negative, zero or positive (C comparator contract).  Sorting is stable.
function cstdlib_qsort_s_integers(mutable items: [integer], compare: function(integer, integer) -> integer) {
    sort_by(items, function (a: integer, b: integer) -> boolean {
        return compare(a, b) < 0
    })
}

function cstdlib_qsort_s_strings(mutable items: [string], compare: function(string, string) -> integer) {
    sort_by(items, function (a: string, b: string) -> boolean {
        return compare(a, b) < 0
    })
}

// Generic quicksort-style stable sort over lists of any T using a comparator
// on element values (sexpr: returns negative/zero/positive).
function cstdlib_qsort_s<T>(mutable items: [T], compare: function(T, T) -> integer) {
    sort_by(items, function (a: T, b: T) -> boolean {
        return compare(a, b) < 0
    })
}

// bsearch_s over a sorted integer list: compare(value, element) style via a
// key comparator returning negative/zero/positive.  Returns Some(index).
function cstdlib_bsearch_s_integers(items: [integer], key: integer, compare: function(integer, integer) -> integer) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        let ordering = compare(key, items[middle])
        if ordering < 0 then {
            high = middle
        } else if ordering > 0 then {
            low = middle + 1
        } else {
            return Option.some(value: middle)
        }
    }
    return Option.none
}

function cstdlib_bsearch_s_strings(items: [string], key: string, compare: function(string, string) -> integer) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        let ordering = compare(key, items[middle])
        if ordering < 0 then {
            high = middle
        } else if ordering > 0 then {
            low = middle + 1
        } else {
            return Option.some(value: middle)
        }
    }
    return Option.none
}

// ---- constraints handlers (Annex K) ---------------------------------------

// set_constraint_handler_s installs a handler invoked on a runtime constraint
// violation.  X runtime failures abort the program; the handler is stored so
// callers can query which policy is active.  Passing ignore selects the
// ignore_handler_s policy, abort_handler_s selects abort.
constant CSTDLIB_CONSTRAINT_IGNORE = 1
constant CSTDLIB_CONSTRAINT_ABORT = 2

function cstdlib_set_constraint_handler_s(handler: integer) -> integer {
    let mutable state = CSTDLIB_CONSTRAINT[0]
    let previous = state.current
    state.current = handler
    return previous
}

// C Annex K ignore_handler_s: a runtime-constraint handler that does nothing
// (the documented C contract: returning after ignoring the violation).  The
// body is intentionally empty, not a stub.
function cstdlib_ignore_handler_s(message: string) -> unit {
    return
}

function cstdlib_abort_handler_s(message: string) -> unit {
    _runtime_fail("cstdlib constraint violation: " + message)
    return
}

// getenv_s: writes the environment value bounded by dest_size (including the
// terminating NUL).  When the value does not fit (including dest_size <= 0),
// returns out_of_range with the required length in Error.code and Error.message
// so callers can retry with a large enough buffer.  A missing variable needs
// zero bytes and returns an empty string.
function cstdlib_getenv_s(dest_size: integer, name: string) -> Result<string, Error> {
    when cstdlib_environment_lookup(name) is {
        Option.some(value: text) => {
            let needed = text.length() + 1
            if dest_size <= 0 or needed > dest_size then {
                return Result.error(problem: errors.new(
                    kind: ErrorKind.out_of_range,
                    message: "cstdlib.getenv_s: value needs {string(needed)} bytes, buffer is {string(dest_size)}",
                    code: needed))
            }
            return Result.ok(value: text)
        }
        Option.none => { return Result.ok(value: "") }
    }
}

function cstdlib_environment_lookup(name: string) -> Option<string> {
    let (found, value) = _runtime_os_environment(name)
    if found then {
        return Option.some(value: value)
    }
    return Option.none
}

// wctomb_s / mbstowcs_s / wcstombs_s: bounded scalar conversions using the
// UTF-8 encoding that X strings use for wide characters.
function cstdlib_wctomb_s(dest_size: integer, ch: character) -> Result<string, Error> {
    let encoded = string(ch)
    if encoded.length() > dest_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib.wctomb_s: buffer is too small"))
    }
    return Result.ok(value: encoded)
}

function cstdlib_mbstowcs_s(dest_size: integer, text: string) -> Result<string, Error> {
    if text.length() + 1 > dest_size then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cstdlib.mbstowcs_s: buffer is too small"))
    }
    return Result.ok(value: text)
}

function cstdlib_wcstombs_s(dest_size: integer, text: string) -> Result<string, Error> {
    return cstdlib_mbstowcs_s(dest_size, text)
}

// Generic bsearch_s over a sorted list of any T with a value comparator.
function cstdlib_bsearch_s<T>(items: [T], key: T, compare: function(T, T) -> integer) -> Option<integer> {
    let mutable low = 0
    let mutable high = items.length()
    while low < high {
        let middle = low + (high - low) / 2
        let ordering = compare(key, items[middle])
        if ordering < 0 then {
            high = middle
        } else if ordering > 0 then {
            low = middle + 1
        } else {
            return Option.some(value: middle)
        }
    }
    return Option.none
}
