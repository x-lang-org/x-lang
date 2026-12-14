// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44732.dir/bar/bar.x
module bar

import "issue44732.dir/foo"

export struct Bar {
    export foo: &foo::Foo,
}
