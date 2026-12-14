// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type assertions and type switches in generic functions
// produce correct results when the compiler eliminates impossible
// cases based on shape type analysis.

// X 0.0.1 — test/typeparam/shape_assert.x
module main

import fmt

function switch_string_or_bytes<S: string | [byte]>(x: S) -> string {
    when x as any is {
        string => {
            return "string"
        }
        [byte] => {
            return "[]byte"
        }
    }
    return "unknown"
}

function switch_three<S: string | [byte] | integer>(x: S) -> string {
    when x as any is {
        string => {
            return "string"
        }
        [byte] => {
            return "[]byte"
        }
        integer => {
            return "int"
        }
    }
    return "unknown"
}

export type MyString = string

function switch_named<S: string | MyString>(x: S) -> string {
    when x as any is {
        string => {
            return "string"
        }
        MyString => {
            return "MyString"
        }
    }
    return "unknown"
}

function comma_ok_string<S: string | [byte]>(x: S) -> (string, boolean) {
    let (v, ok) = try_as<string>(x as any)
    return (v, ok)
}

function comma_ok_bytes<S: string | [byte]>(x: S) -> ([byte], boolean) {
    let (v, ok) = try_as<[byte]>(x as any)
    return (v, ok)
}

function comma_ok_chain<S: string | [byte] | integer>(x: S) -> string {
    {
        let (_, ok) = try_as<string>(x as any)
        if ok {
            return "string"
        }
    }
    {
        let (_, ok) = try_as<[byte]>(x as any)
        if ok {
            return "[]byte"
        }
    }
    {
        let (_, ok) = try_as<integer>(x as any)
        if ok {
            return "int"
        }
    }
    return "unknown"
}

// Intermediate variable tests.
function comma_ok_via_var<S: string | [byte]>(x: S) -> (string, boolean) {
    let iface = x as any
    let (v, ok) = try_as<string>(iface)
    return (v, ok)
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
    return "unknown"
}

// When no switch case matches the shape, the default is taken.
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

function main() {
    check("switchStringOrBytes string", switch_string_or_bytes("hello"), "string")
    check("switchStringOrBytes []byte", switch_string_or_bytes("hello" as [byte]), "[]byte")
    check("switchThree string", switch_three("x"), "string")
    check("switchThree []byte", switch_three("x" as [byte]), "[]byte")
    check("switchThree int", switch_three(42), "int")
    check("switchNamed string", switch_named("hi"), "string")
    check("switchNamed MyString", switch_named("hi" as MyString), "MyString")
    let (v1, ok1) = comma_ok_string("hello")
    check("commaOkString[string] val", v1, "hello")
    check_bool("commaOkString[string] ok", ok1, true)
    let (v2, ok2) = comma_ok_string("hello" as [byte])
    check("commaOkString[[]byte] val", v2, "")
    check_bool("commaOkString[[]byte] ok", ok2, false)
    let (v3, ok3) = comma_ok_bytes("world" as [byte])
    check("commaOkBytes[[]byte] val", v3 as string, "world")
    check_bool("commaOkBytes[[]byte] ok", ok3, true)
    let (v4, ok4) = comma_ok_bytes("world")
    check("commaOkBytes[string] val", v4 as string, "")
    check_bool("commaOkBytes[string] ok", ok4, false)
    check("commaOkChain string", comma_ok_chain("x"), "string")
    check("commaOkChain []byte", comma_ok_chain("x" as [byte]), "[]byte")
    check("commaOkChain int", comma_ok_chain(42), "int")
    let (v5, ok5) = comma_ok_via_var("hello")
    check("commaOkViaVar[string] val", v5, "hello")
    check_bool("commaOkViaVar[string] ok", ok5, true)
    let (v6, ok6) = comma_ok_via_var("hello" as [byte])
    check("commaOkViaVar[[]byte] val", v6, "")
    check_bool("commaOkViaVar[[]byte] ok", ok6, false)
    check("switchViaVar string", switch_via_var("x"), "string")
    check("switchViaVar []byte", switch_via_var("x" as [byte]), "[]byte")
    check("switchFallsToDefault string", switch_falls_to_default("x"), "string")
    check("switchFallsToDefault []byte", switch_falls_to_default("x" as [byte]), "[]byte")
    check("switchFallsToDefault int", switch_falls_to_default(42), "other")
}

function check(name: string, got: string, want: string) {
    if got != want {
        panic(fmt::sprintf("%s: got %q, want %q", name, got, want))
    }
}

function check_bool(name: string, got: boolean, want: boolean) {
    if got != want {
        panic(fmt::sprintf("%s: got %v, want %v", name, got, want))
    }
}
