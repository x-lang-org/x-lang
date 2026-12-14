// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// /tmp/x.go:3: internal error: f &p (type *int) recorded as live on entry

// X 0.0.1 — test/fixedbugs/issue7997.x
module p

function f(ch: Channel<integer>) -> &integer {
    wait race {
        let mutable p1x = ch.receive() => {
            return &p1x
        }
        _ => {
        }
    }
    wait race {
        let mutable p1 = ch.receive() => {
            return &p1
        }
        _ => {
        }
    }
    wait race {
        let mutable p2 = ch.receive() => {
            return &p2
        }
        let mutable p3 = ch.receive() => {
            return &p3
        }
        _ => {
        }
    }
    wait race {
        let (mutable p4, ok) = ch.receive() => {
            if ok {
                return &p4
            }
        }
        _ => {
        }
    }
    wait race {
        let (mutable p5, ok) = ch.receive() => {
            if ok {
                return &p5
            }
        }
        let (mutable p6, ok) = ch.receive() => {
            if not ok {
                return &p6
            }
        }
        _ => {
        }
    }
    return nil
}
