// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

let mutable f_1: &integer

function init() {
    f_1 = new(integer)
    *f_1 = 2503
}

export function f() -> integer {
    return *f_1
}

function main() {
}
