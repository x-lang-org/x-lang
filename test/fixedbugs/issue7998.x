// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// /tmp/x.go:5: cannot use _ as value

// X 0.0.1 — test/fixedbugs/issue7998.x
module p

function f(ch: Channel<integer>) -> boolean {
    wait race {
        let (_, ok) = ch.receive() => {
            return ok
        }
    }
    let (_, ok) = ch.receive()
    _ = ok
    wait race {
        (_, _) = ch.receive() => {
            return true
        }
    }
    return false
}
