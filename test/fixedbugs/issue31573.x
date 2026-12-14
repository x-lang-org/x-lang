// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31573.x
module p

function f(_: [&integer]...) {
}

function g() {
    defer f()
    defer f(&integer::zero())
    defer f(&integer::zero(), &integer::zero())
    defer f(nil...)
    defer f([]...)
    defer f([&integer::zero()]...)
    defer f([&integer::zero(), &integer::zero()]...)
    concurrently { f() }
    concurrently { f(&integer::zero()) }
    concurrently { f(&integer::zero(), &integer::zero()) }
    concurrently { f(nil...) }
    concurrently { f([]...) }
    concurrently { f([&integer::zero()]...) }
    concurrently { f([&integer::zero(), &integer::zero()]...) }
    loop {
        defer f()
        defer f(&integer::zero())
        defer f(&integer::zero(), &integer::zero())
        defer f(nil...)
        defer f([]...)
        defer f([&integer::zero()]...)
        defer f([&integer::zero(), &integer::zero()]...)
        concurrently { f() }
        concurrently { f(&integer::zero()) }
        concurrently { f(&integer::zero(), &integer::zero()) }
        concurrently { f(nil...) }
        concurrently { f([]...) }
        concurrently { f([&integer::zero()]...) }
        concurrently { f([&integer::zero(), &integer::zero()]...) }
    }
}
