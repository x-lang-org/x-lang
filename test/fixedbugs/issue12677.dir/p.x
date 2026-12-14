// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue12677.dir/p.x
module p

export function baz(f: integer) -> float {
    return 1 / (((1 as integer) << (f as uint)) as float)
}
