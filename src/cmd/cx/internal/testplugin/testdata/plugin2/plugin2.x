// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import reflect
import strings
import testplugin.common

function init() {
    _ = strings::new_replacer()
    C::strerror(C::EIO)
    common::X = 2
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
