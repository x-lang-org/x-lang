// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Triggers a bug in writebarrier, which inserts one
// between (first block) OpAddr x and (second block) a VarDef x,
// which are then in the wrong order and unable to be
// properly scheduled.

// X 0.0.1 — test/fixedbugs/issue26105.x
module q

export let mutable s: any

export function f(n: integer) {
    let fun = function(x: integer) -> integer {
        s = 1
        return n
    }
    let i = fun((nil as [integer])[n])
    let fc: [Channel<integer>; 2] = ([Channel<integer>; 2])::zero()
    s = ([[Channel<integer>; 2]; 1]) { fc }[i][i]
}
