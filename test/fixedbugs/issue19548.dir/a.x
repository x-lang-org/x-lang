// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19548.dir/a.x
module a

export type Mode = uint

export function (m: Mode).string() -> string {
    return "mode string"
}

export function (m: &Mode).addr() -> &Mode {
    return m
}

export interface Stringer {
    function string() -> string
}

let mutable global: Stringer

let mutable m: Mode

function init() {
    global = &m
}

export function string_val() -> string {
    return global.string() + (0 as Mode).string()
}
