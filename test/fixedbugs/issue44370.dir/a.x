// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44370.dir/a.x
module a

// A StoppableWaitGroup waits for a collection of tasks to finish.
export struct StoppableWaitGroup {
    i: &int64,
}

// new_stoppable_wait_group returns a new StoppableWaitGroup. When the 'Stop' is
// executed, following 'Add()' calls won't have any effect.
export function new_stoppable_wait_group() -> &StoppableWaitGroup {
    return &StoppableWaitGroup { i: function() -> &int64 {
        let mutable i = 0 as int64
        return &i
    }() }
}
