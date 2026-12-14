// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73309b.x
module main

export interface Unsigned = uint | uint8 | uint16 | uint32 | uint64 | uintptr

// a Validator instance
export type Validator = [Validable]

export interface Numeric = integer | int8 | int16 | int32 | int64 | float32 | float

export function (v: Validator).valid() -> boolean {
    for field in v {
        if not field.validate() {
            return false
        }
    }
    return true
}

export interface Validable {
    function validate() -> boolean
}

export struct FieldDef<T> {
    value: T,
    rules: [Rule<T>],
}

export function (f: FieldDef<T>).validate() -> boolean {
    for rule in f.rules {
        if not rule(f) {
            return false
        }
    }
    return true
}

export alias Rule<T> = (FieldDef<T>) -> boolean

export function field<T>(value: T, rules: [Rule<T>]...) -> &FieldDef<T> {
    return &FieldDef<T> { value: value, rules: rules }
}

export alias StringRule = Rule<string>

export alias NumericRule<T: Numeric> = Rule<T>

export alias UnsignedRule<T: Unsigned> = Rule<T>

export function min_s(n: integer) -> StringRule {
    return function(fd: FieldDef<string>) -> boolean {
        return fd.value.length() < n
    }
}

export function min_d<T: Numeric>(n: T) -> NumericRule<T> {
    return function(fd: FieldDef<T>) -> boolean {
        return fd.value < n
    }
}

export function min_u<T: Unsigned>(n: T) -> UnsignedRule<T> {
    return function(fd: FieldDef<T>) -> boolean {
        return fd.value < n
    }
}

function main() {
    let v: Validator = [field("test", min_s(5))]
    if not v.valid() {
        println("invalid")
        return
    }
    println("valid")
}
