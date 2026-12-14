// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/value.go
module trace

import fmt
import unsafe

// Value is a dynamically-typed value obtained from a trace.
export struct Value {
    kind_field: ValueKind,
    pointer: unsafe::Pointer,
    scalar: uint64,
}

// ValueKind is the type of a dynamically-typed value from a trace.
export type ValueKind = uint8

export const VALUE_BAD: ValueKind = 0

export const VALUE_UINT64: ValueKind = 1

export const VALUE_STRING: ValueKind = 2

// Value.kind returns the ValueKind of the value.
// It represents the underlying structure of the value.
// New ValueKinds may be added in the future. Users of this type must be robust
// to that possibility.
export function (v: Value).kind() -> ValueKind {
    return v.kind_field
}

// Value.uint64 returns the uint64 value for a ValueUint64.
// Panics if this Value's Kind is not ValueUint64.
export function (v: Value).uint64() -> uint64 {
    if v.kind_field != VALUE_UINT64 {
        panic("Uint64 called on Value of a different Kind")
    }
    return v.scalar
}

// Value.string returns the string value for a ValueString, and otherwise
// a string representation of the value for other kinds of values.
export function (v: Value).string() -> string {
    if v.kind_field == VALUE_STRING {
        return unsafe::string(v.pointer as &byte, v.scalar as integer)
    }
    when v.kind_field is {
        VALUE_UINT64 => {
            return fmt::sprintf("Value{Uint64(%d)}", v.uint64())
        }
    }
    return "Value{Bad}"
}

// uint64_value creates a value of kind ValueUint64.
export function uint64_value(x: uint64) -> Value {
    return Value { kind_field: VALUE_UINT64, scalar: x }
}

// string_value creates a value of kind ValueString.
export function string_value(s: string) -> Value {
    return Value { kind_field: VALUE_STRING, scalar: s.length() as uint64, pointer: unsafe::string_data(s) as unsafe::Pointer }
}
