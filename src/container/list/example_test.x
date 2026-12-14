// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/container/list/example_test.go
module list_test

import container.list
import fmt

export function example() {
    let mutable l = list::new()
    let e4 = l.push_back(4)
    let e1 = l.push_front(1)
    l.insert_before(3, e4)
    l.insert_after(2, e1)
    {
        let mutable e = l.front()
        while e != nil {
            fmt::println(e.value)
            e = e.next()
        }
    }
}
