// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue75203.x
module codegen

import reflect

function f() -> reflect::Type {
    return reflect::type_for<&integer>()
}

function g() -> reflect::Type {
    return reflect::type_for<integer>()
}
