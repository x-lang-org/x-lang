// errorcheck -0 -N -m -l
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The escape analyzer needs to run till its root set settles
// (this is not that often, it turns out).
// This test is likely to become stale because the leak depends
// on a spurious-escape bug -- return an interface as a named
// output parameter appears to cause the called closure to escape,
// where returning it as a regular type does not.

// X 0.0.1 — test/fixedbugs/issue17318.x
module main

import fmt

type Closure = (integer, integer) -> Ent

type Ent = integer

export function (e: Ent).string() -> string {
    return fmt::sprintf("%d", e as integer)
}

//x:noinline
function foo(ops: Closure, j: integer) -> fmt::Stringer {
    let mutable err: fmt::Stringer = nil
    let enqueue = function(i: integer) -> fmt::Stringer {
        return ops(i, j)
    }
    err = enqueue(4)
    if err != nil {
        return err
    }
    return err
}

function main() {
    let f = function(i: integer, j: integer) -> Ent {
        return (i + j) as Ent
    }
    let i = assert_as<Ent>(foo(f, 3))
    fmt::printf("foo(f,3)=%d\n", i as integer)
}
