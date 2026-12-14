// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 2086
// was calling makeclosure twice on the closure

// X 0.0.1 — test/fixedbugs/bug354.x
module bug354

export struct Inner {
    export f: () -> Error,
}

export struct Outer {
    export inners: [Inner],
}

export let foo = Outer { inners: [Inner { f: function() -> Error {
    return nil
} }] }
