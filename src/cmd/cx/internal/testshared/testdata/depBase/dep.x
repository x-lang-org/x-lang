// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module depBase

import os
import reflect
import testshared.depBaseInternal

// Issue 61973: indirect dependencies are not initialized.
function init() {
    if not depBaseInternal::initialized {
        panic("depBaseInternal not initialized")
    }
    if os::stdout == nil {
        panic("os.Stdout is nil")
    }
    initialized = true
}

export let mutable initialized: boolean

export let slice_ptr: any = &([integer])::with_length(0)

export let v: integer = 1

export let has_mask: [string] = ([string]) { "hi" }

export struct HasProg {
    array: [&byte; 1024],
}

export struct Dep {
    export x: integer,
}

export function (mutable d: &Dep).method() -> integer {
    reflect::type_of(os::stdout).elem()
    return 10
}

export function f() -> integer {
    defer function() {
    }()
    return v
}

export function h() {
    function() {
        f()
    }()
}
