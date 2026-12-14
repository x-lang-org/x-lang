// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68526.dir/a/a.x
module a

export alias A<T> = struct { export f: T }

export alias B = struct { export f: integer }

export function f() -> B {
    alias A<T> = struct { export f: T }
    return A<integer> {}
}
