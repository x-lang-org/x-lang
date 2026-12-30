// X standard library: compiler-intrinsic capability helpers (module intrinsics)
//
// Rust's core::intrinsics names low-level operations; many have direct X
// counterparts in math/bits/intops/sync/threadx and are mapped there by the
// coverage table.  This module provides the small set of runtime-behaviour
// helpers that do not live elsewhere: abort/unreachable/panic traps through
// the runtime failure path, assume/assert checks, likely/unlikely hints,
// black_box identity, catch_unwind through X try/catch, needs_drop (X values
// are garbage-collected), raw_eq, prefetch no-ops and caller_location.

module intrinsics

import bits
import errors
import math
import thread

function intrinsics_abort() {
    errors.panic("intrinsics: abort")
}

function intrinsics_unreachable() {
    errors.panic("entered unreachable code")
}

function intrinsics_panic() {
    errors.panic("intrinsics: panic")
}

function intrinsics_assume(condition: boolean) {
    if not condition then {
        errors.panic("intrinsics: assumption failed")
    }
}

function intrinsics_assert_unchecked(condition: boolean) {
    if not condition then {
        errors.panic("intrinsics: unchecked assertion failed")
    }
}

function intrinsics_likely<T>(value: T) -> T {
    return value
}

function intrinsics_unlikely<T>(value: T) -> T {
    return value
}

function intrinsics_black_box<T>(value: T) -> T {
    return value
}

function intrinsics_breakpoint() {
    // X has no debugger break instruction; yield cooperatively so a host
    // debugger can inspect the thread.
    thread.yield()
}

function intrinsics_cold_path() -> boolean {
    return false
}

function intrinsics_select_unpredictable<T>(condition: boolean, a: T, b: T) -> T {
    if condition then { return a }
    return b
}

function intrinsics_float_to_int_unchecked(value: float) -> integer {
    return value as integer
}

function intrinsics_needs_drop<T>() -> boolean {
    return false
}

function intrinsics_raw_eq<T>(a: T, b: T) -> boolean {
    return a == b
}

function intrinsics_catch_unwind<T>(action: function() -> T) -> Result<T, string> {
    try {
        let value = action()
        return Result.ok(value: value)
    } catch problem {
        return Result.error(problem: string(problem))
    }
}

function intrinsics_contains_text(text: string, needle: string) -> boolean {
    let n = text.length()
    let m = needle.length()
    if m == 0 then { return true }
    let mutable i = 0
    while i + m <= n {
        let mutable j = 0
        let mutable ok = true
        while j < m {
            if text[i + j] != needle[j] then {
                ok = false
                break
            }
            j += 1
        }
        if ok then { return true }
        i += 1
    }
    return false
}

function intrinsics_caller_location() -> string {
    // The X runtime exposes symbol-level backtraces rather than source line
    // tables; report the symbolized immediate caller frame when it resolves
    // to a generated X function (x_fn_*), skipping this helper and the
    // intrinsic frame itself.  On platforms where the backtrace only resolves
    // an outer C frame (or cannot unwind at all), fall back to a stable marker.
    let (status, payload) = _runtime_backtrace_capture(0)
    if status == 0 and payload.length() > 0 then {
        let frame = payload[0]
        if intrinsics_contains_text(frame, "x_fn_") then {
            return frame
        }
    }
    return "<caller location unavailable>"
}

// X exposes neither addressable references nor a runtime/asm prefetch or
// nontemporal-store primitive (these helpers receive a value, not an address),
// so the hints intentionally have no observable effect.
function intrinsics_prefetch_read_data<T>(value: T) {
    let ignored = value
}

function intrinsics_prefetch_read_instruction<T>(value: T) {
    let ignored = value
}

function intrinsics_prefetch_write_data<T>(value: T) {
    let ignored = value
}

function intrinsics_prefetch_write_instruction<T>(value: T) {
    let ignored = value
}

function intrinsics_nontemporal_store<T>(value: T) {
    let ignored = value
}

function intrinsics_ub_checks() -> boolean {
    return true
}

function intrinsics_overflow_checks() -> boolean {
    return true
}

function intrinsics_is_val_statically_known<T>(value: T) -> boolean {
    return false
}
