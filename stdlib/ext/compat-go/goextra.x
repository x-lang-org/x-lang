// X standard library: remaining small Go standard library helpers (module goextra)
//
// Small counterparts for Go APIs that do not need a full dedicated module:
// unsafe.Pointer, bytes.Buffer.AvailableBuffer, strings.Builder capacity
// helpers, os.Process handle access, and testing/cryptotest seeding.

module goextra

import bytes
import errors
import random

// Go's unsafe.Pointer is represented as an opaque integer address.
alias GoUnsafePointer = integer

// Go's Buffer.AvailableBuffer returns a zero-length slice whose spare
// capacity is Cap - Len.  X Bytes is a fixed-length value without an
// exposed spare-capacity view, so the observable zero-length result is
// returned; a subsequent Buffer.Write appends into that spare capacity.
function goextra_buffer_available_buffer(b: GoBytesBuffer) -> Bytes {
    return bytes.new(0)
}

function goextra_builder_cap(sb: StringBuilder) -> integer {
    return _runtime_builder_capacity(sb)
}

function goextra_builder_grow(mutable sb: StringBuilder, n: integer) {
    if n < 0 then {
        _runtime_fail("goextra: negative Builder.Grow count")
    }
    _runtime_builder_reserve(sb, n)
}

function goextra_with_handle(cmd: ExecCmd) -> Result<integer, Error> {
    if not cmd.started then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "goextra: process has not been started"))
    }
    if cmd.finished then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "goextra: process already finished"))
    }
    return Result.ok(value: cmd.handle)
}

function goextra_set_global_random(seed: integer) -> Random {
    return random.from_seed(seed)
}
