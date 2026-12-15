// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import reflect
import testplugin.common

export function f() -> integer {
    _ = ([byte])::with_length(1 << 21)
    return 3
}

export function read_commonx() -> integer {
    return common::X
}

export let mutable seven: integer

function call(mutable fn: () -> unit) {
    fn()
}

function g() {
    common::X *= seven
}

function init() {
    seven = 7
    call(g)
}

struct SameNameReusedInPlugins {
    export x: string,
}

struct SameNameHolder {
    export f: &SameNameReusedInPlugins,
}

export function unexported_name_reuse() {
    let mutable h = SameNameHolder {}
    let mutable v = reflect::value_of(&h).elem().field(0)
    let mutable newval = reflect::new(v.type().elem())
    v.set(newval)
}

function main() {
    panic("plugin1.main called")
}
