// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47924.x
module p

export struct Cache<K> {}

function (c: Cache<K>).foo(x: any, f: (K) -> boolean) {
    f(assert_as<K>(x))
}
