// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.package main

// X 0.0.1 — test/fixedbugs/issue65808.x
module main

export interface Stringer {
    function string() -> string
}

struct Stringer_inner {}

type Stringers = [Stringer_inner; 2]

struct Foo {
    stringers: Stringers,
}

function (self_recv: Foo).to_strings() -> [string] {
    return self_recv.stringers.to_strings()
}

export function (Stringer_inner).string() -> string {
    return ""
}

function to_string(s: Stringer) -> string {
    return s.string()
}

function (v: Stringers).to_strings() -> [string] {
    return [to_string(v[0]), to_string(v[1])]
}

function main() {
    _ = Stringers::zero()
}
