// errorcheck -d=panic
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22389.x
module p

export struct Foo {}

export function (f: &Foo).call(cb: (&Foo) -> unit) {
    cb(f)
}

function main() {
    let mutable f = &Foo {}
    f.call(function(_: F) {
    })
}
