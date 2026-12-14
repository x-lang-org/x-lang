// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Instantiated method type arguments might refer to a type instantiation that
// ends with the method name. Here, Set is instantiated using a type which
// refers to HashSet[int].

// X 0.0.1 — test/fixedbugs/issue80976.x
module main

export struct TypeMap {}

//x:noinline
export function (tm: &TypeMap).set<T>(v: T) {
}

export struct HashSet<T> {}

struct Res {
    s: HashSet<integer>,
}

function main() {
    (&TypeMap {}).set(Res {})
}
