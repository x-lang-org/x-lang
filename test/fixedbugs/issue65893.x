// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65893.x
module p

alias S = struct { f: (S1) -> unit }

alias S1 = struct { i: I }

export interface I {
    function s() -> &S
}
