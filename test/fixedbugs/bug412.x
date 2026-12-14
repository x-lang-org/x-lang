// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug412.x
module p

struct T {
    x: integer,
    x: integer,
}

function f(t: &T) -> integer {
    return t.x
}
