// std.array — built-in array (`[T]`) operations via the list representation FFI.
// Language surface: `xs.length()`, `xs.push(x)` resolve here through UFCS / method desugar.

module std.array

import std.prelude
import std.types

/// Runtime list length (representation for `[T]`).
external "c" function x_list_len(list: any) -> integer

/// Runtime list push (element must already be representation-compatible).
external "c" function x_list_push(list: any, item: any) -> unit

/// Typed list of `n` copies of one value, allocated and filled in one step.
external "c" function x_list_new_filled_int(n: integer, value: integer) -> Array<integer>
external "c" function x_list_new_filled_double(n: integer, value: float) -> Array<float>

/// Length of an array.
export function array_length(xs: any) -> integer {
    unsafe {
        x_list_len(xs)
    }
}

/// Append one element to an array (in place when uniquely owned).
export function array_push(xs: any, item: any) -> unit {
    unsafe {
        x_list_push(xs, item)
    }
}

/// A list of `n` integer copies of `value`.
export function array_filled_int(n: integer, value: integer) -> [integer] {
    unsafe {
        x_list_new_filled_int(n, value)
    }
}

/// A list of `n` float copies of `value`.
export function array_filled_double(n: integer, value: float) -> [float] {
    unsafe {
        x_list_new_filled_double(n, value)
    }
}
