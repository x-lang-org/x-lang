// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43479.dir/a.x
module a

export struct Here {
    stuff: integer,
}

export struct Info {
    export dir: string,
}

export function new() -> Here {
    return Here {}
}

export extern function (h: Here).dir(p: string) -> (Info, Error)

export interface I {
    function m(x: string)
}

export alias T = struct { export here: Here, export i: I }

export let mutable x: T

export let a = (&T)::dir

export let b = T::dir

export let c = x.here.dir

export let d = (&T)::m

export let e = T::m

export let f = x.i.m
