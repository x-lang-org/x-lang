// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 6847: select clauses involving implicit conversion
// of channels trigger a spurious typechecking error during walk.

// X 0.0.1 — test/fixedbugs/issue6847.x
module p

export interface I1 {
    function string()
}

export interface I2 {
    function string()
}

export function f() {
    let mutable cr: Channel<integer> = nil
    let mutable cs: Channel<integer> = nil
    let mutable c: Channel<integer> = nil
    let ccr: Channel<Channel<integer>> = nil
    let ccs: Channel<Channel<integer>> = nil
    let cc: Channel<Channel<integer>> = nil
    let mutable ok: boolean = false
    wait race {
        ccr.send(cr) => {
        }
        ccr.send(c) => {
        }
    }
    wait race {
        ccs.send(cs) => {
        }
        ccs.send(c) => {
        }
    }
    wait race {
        ccr.send(c) => {
        }
        _ => {
        }
    }
    wait race {
        cr = cc.receive() => {
        }
        cs = cc.receive() => {
        }
        c = cc.receive() => {
        }
    }
    wait race {
        cr = cc.receive() => {
        }
        _ => {
        }
    }
    wait race {
        (cr, ok) = cc.receive() => {
        }
        (cs, ok) = cc.receive() => {
        }
        c = cc.receive() => {
        }
    }
    let c1: Channel<I1> = nil
    let c2: Channel<I2> = nil
    let mutable x1: I1 = nil
    let mutable x2: I2 = nil
    wait race {
        c1.send(x1) => {
        }
        c1.send(x2) => {
        }
        c2.send(x1) => {
        }
        c2.send(x2) => {
        }
    }
    wait race {
        x1 = c1.receive() => {
        }
        x1 = c2.receive() => {
        }
        x2 = c1.receive() => {
        }
        x2 = c2.receive() => {
        }
    }
    wait race {
        (x1, ok) = c1.receive() => {
        }
        (x1, ok) = c2.receive() => {
        }
        (x2, ok) = c1.receive() => {
        }
        (x2, ok) = c2.receive() => {
        }
    }
    _ = ok
}
