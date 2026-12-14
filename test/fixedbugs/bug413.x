// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug413.x
module p

function f(i: integer) -> integer {
    return i
}

let i = function() -> integer {
    let a = f(i)
    return a
}()
