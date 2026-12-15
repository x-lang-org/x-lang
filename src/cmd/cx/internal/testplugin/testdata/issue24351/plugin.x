// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt

export function b(mutable c: Channel<boolean>) {
    concurrently { function() {
            fmt::println(1.5)
            c.send(true)
        }() }
}
