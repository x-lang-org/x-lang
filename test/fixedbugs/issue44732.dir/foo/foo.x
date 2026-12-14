// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44732.dir/foo/foo.x
module foo

export struct Foo {
    updatecb: () -> unit,
}

export function new_foo() -> &Foo {
    return &Foo { updatecb: nil }
}
