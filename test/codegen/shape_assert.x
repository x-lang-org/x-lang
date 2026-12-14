// asmcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type assertions and type switch cases that are impossible
// based on shape type analysis are eliminated from generated code.

// X 0.0.1 — test/codegen/shape_assert.x
module codegen

function switch_string_or_bytes<S: string | [byte]>(x: S) -> string {
    when x as any is {
        string => {
            return "string"
        }
        [byte] => {
            return "[]byte"
        }
    }
    return ""
}

// In the string instantiation, the [byte] case is impossible
// and should be eliminated.
export function switch_string_inst(x: string) -> string {
    return switch_string_or_bytes(x)
}

// In the [byte] instantiation, the string case is impossible
// and should be eliminated.
export function switch_bytes_inst(x: [byte]) -> string {
    return switch_string_or_bytes(x)
}

function comma_ok_string<S: string | [byte]>(x: S) -> (string, boolean) {
    let (v, ok) = try_as<string>(x as any)
    return (v, ok)
}

// In the [byte] instantiation, .(string) always fails.
// The type comparison against type:string should be eliminated.
export function comma_ok_string_bytes_inst(x: [byte]) -> (string, boolean) {
    return comma_ok_string(x)
}

// In the string instantiation, the comparison against type:string
// is also eliminated because the assertion always succeeds.
export function comma_ok_string_string_inst(x: string) -> (string, boolean) {
    return comma_ok_string(x)
}

function comma_ok_via_var<S: string | [byte]>(x: S) -> (string, boolean) {
    let iface = x as any
    let (v, ok) = try_as<string>(iface)
    return (v, ok)
}

export function comma_ok_via_var_bytes_inst(x: [byte]) -> (string, boolean) {
    return comma_ok_via_var(x)
}

function switch_via_var<S: string | [byte]>(x: S) -> string {
    let iface = x as any
    when iface is {
        string => {
            return "string"
        }
        [byte] => {
            return "[]byte"
        }
    }
    return ""
}

export function switch_via_var_string_inst(x: string) -> string {
    return switch_via_var(x)
}

export function switch_via_var_bytes_inst(x: [byte]) -> string {
    return switch_via_var(x)
}

function switch_falls_to_default<S: string | [byte] | integer>(x: S) -> string {
    when x as any is {
        string => {
            return "string"
        }
        [byte] => {
            return "[]byte"
        }
    }
    return "other"
}

// int instantiation: both cases are impossible.
export function switch_falls_to_default_int_inst(x: integer) -> string {
    return switch_falls_to_default(x)
}
