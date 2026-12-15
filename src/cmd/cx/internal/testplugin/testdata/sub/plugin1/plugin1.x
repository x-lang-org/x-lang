// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import testplugin.common

export function f() -> integer {
    return 17
}

export let func_var = function() {
}

export function read_commonx() -> integer {
    func_var()
    return common::X
}

function main() {
    panic("plugin1.main called")
}
