// asmcheck -race
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/race.x
module codegen

// Check that we elide racefuncenter/racefuncexit for
// functions with no calls (but which might panic
// in various ways). See issue 31219.
// amd64:-"CALL.*racefuncenter.*"
// arm64:-"CALL.*racefuncenter.*"
// ppc64le:-"CALL.*racefuncenter.*"
export function race_might_panic(a: [integer], i: integer, j: integer, k: integer, s: integer) {
    let b: [integer; 4] = ([integer; 4])::zero()
    _ = b[i]
    _ = a[i..<j]
    _ = a[i..<j].with_max_capacity(k)
    _ = i << s
    _ = i / j
}
