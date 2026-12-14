// asmcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue31618.x
module codegen

// Make sure we remove both inline marks in the following code.
// Both +5 and +6 should map to real instructions, which can
// be used as inline marks instead of explicit nops.
function f(mutable x: integer) -> integer {
    x = g(x) + 5
    x = g(x) + 6
    return x
}

function g(x: integer) -> integer {
    return x >> 3
}
