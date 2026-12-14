// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52846: gofrontend crashed with alias as map key type

// X 0.0.1 — test/fixedbugs/issue52846.x
module p

export struct S {
    export f: string,
}

export alias A = S

export let m = { A { f: "" }: 0 }
