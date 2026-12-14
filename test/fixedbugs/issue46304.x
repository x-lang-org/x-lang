// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This testcase caused a crash when the register ABI was in effect,
// on amd64 (problem with register allocation).

// X 0.0.1 — test/fixedbugs/issue46304.x
module main

export struct Op {
    tag: string,
    x: [string],
    q: [uint64; 20],
    plist: [P],
}

export struct P {
    tag: string,
    x: [uint64; 10],
    b: boolean,
}

export type M = integer

//x:noinline
function (w: &M).walk_p(p: &P) -> &P {
    let mutable np = &P {}
    *np = *p
    np.tag += "new"
    return np
}

function (mutable w: &M).walk_op(mutable op: &Op) -> &Op {
    if op == nil {
        return nil
    }
    let orig = op
    let mutable cloned = false
    let clone = function() {
        if not cloned {
            cloned = true
            op = &Op {}
            *op = *orig
        }
    }
    let mutable p_cloned = false
    for i in 0..<op.plist.length() {
        {
            let s = w.walk_p(&op.plist[i])
            if s != &op.plist[i] {
                if not p_cloned {
                    p_cloned = true
                    clone()
                    op.plist = ([P])::with_length(orig.plist.length())
                    op.plist.copy_from(orig.plist)
                }
                op.plist[i] = *s
            }
        }
    }
    return op
}

function main() {
    let mutable ww: M = 0
    let mutable w = &ww
    let mutable p1 = P { tag: "a" }
    p1.x[1] = 9
    let mutable o = Op { tag: "old", plist: [p1] }
    let no = w.walk_op(&o)
    if no.plist[0].tag != "anew" {
        panic("bad")
    }
}
