// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79960.x
module p

function f<T: [byte] | [character]>() {
    _ = "" as T
}
