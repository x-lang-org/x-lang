// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.arenas

module main

import arena

function main() {
    let mutable a = arena::new_arena()
    let mutable x = arena::new[[byte; 200]](a)
    x[0] = 9
    a.free()
    println(x[0])
}
