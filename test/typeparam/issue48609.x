// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48609.x
module p

function f<T: Channel<E>, E>(e: E) -> T {
    let ch = T::new()
    concurrently { function() {
        defer ch.close()
        ch.send(e)
    }() }
    return ch
}
