// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 6269: name collision on method names for function local types.

// X 0.0.1 — test/fixedbugs/issue6269.x
module main

struct Foo {}

export function (Foo).error() -> string {
    return "ok"
}

struct Bar {}

export function (Bar).error() -> string {
    return "fail"
}

function unused() {
    struct Collision {
        bar: Bar,
    }
    _ = Collision {}
}

function main() {
    struct Collision {
        foo: Foo,
    }
    let s = Collision {} as Error
    {
        let str = s.error()
        if str != "ok" {
            println("s.Error() ==", str)
            panic("s.Error() != \"ok\"")
        }
    }
}
