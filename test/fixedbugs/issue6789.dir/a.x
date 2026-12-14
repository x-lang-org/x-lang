// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6789.dir/a.x
module a

struct Unexported {
    a: integer,
    b: boolean,
}

export struct Struct {
    unexported: Unexported,
}
