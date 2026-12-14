// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue74788.x
module codegen

function fa(a: [integer; 2]) -> [integer; 2] {
    return a
}

function fb(a: [integer; 4]) -> [integer; 4] {
    return a
}
