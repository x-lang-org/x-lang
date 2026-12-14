// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug448.dir/pkg1.x
module pkg1

let x = Channel<any>::new()

export function do() -> integer {
    return assert_as<integer>(x.receive())
}
