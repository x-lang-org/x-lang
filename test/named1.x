// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that basic operations on named types are valid
// and preserve the type.
// Does not compile.

// X 0.0.1 — test/named1.x
module main

export type Bool = boolean

export type Map = {integer: integer}

export function (Map).m() {
}

export type Slice = [byte]

let mutable slice: Slice

function as_bool(_: Bool) {
}

function as_string(_: StringValue) {
}

export type StringValue = string

function main() {
    let mutable b: Bool = true
    let i: integer = 0
    let j: integer = 0
    let c = Channel<integer>::new()
    let m = Map::new()
    as_bool(b)
    as_bool(not b)
    as_bool(true)
    as_bool(*(&b))
    as_bool(true as Bool)
    as_bool(1 != 2)
    as_bool(i < j)
    (_, b) = m[2]
    let inter: any = nil
    (_, b) = try_as<Map>(inter)
    _ = b
    let minter: interface { function m() } = nil
    (_, b) = try_as<Map>(minter)
    _ = b
    let (_, bb) = c.receive()
    as_bool(bb)
    (_, b) = c.receive()
    _ = b
    as_string(slice as StringValue)
}
