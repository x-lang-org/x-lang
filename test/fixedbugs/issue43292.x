// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43292.x
module main

function main() {
    {
        let mutable i = A {} as I
        let b = Channel<I>::new(1)
        b.send(B {})
        let mutable ok: boolean = false
        (i, ok) = b.receive()
        _ = ok
        i.m()
    }
    {
        let mutable i = A {} as I
        let b = Channel<I>::new(1)
        b.send(B {})
        wait race {
            i = b.receive() => {
            }
        }
        i.m()
    }
    {
        let mutable i = A {} as I
        let b = Channel<I>::new(1)
        b.send(B {})
        let mutable ok: boolean = false
        wait race {
            (i, ok) = b.receive() => {
            }
        }
        _ = ok
        i.m()
    }
}

export interface I {
    function m() -> integer
}

export type T = integer

export function (T).m() -> integer {
    return 0
}

export struct A {
    export t: T,
}

export function (self_recv: A).m() -> integer {
    return self_recv.t.m()
}

export struct B {
    export t: T,
}

export function (self_recv: B).m() -> integer {
    return self_recv.t.m()
}
