// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug118.x
module bug118

export function send(c: Channel<integer>) -> integer {
    wait race {
        _ => {
            return 1
        }
    }
    return 2
}
