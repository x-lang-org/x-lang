// errorcheck -d=panic
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we get a single non-confusing error
// message for embedded fields/interfaces that use
// a qualified identifier with non-existing package.

// X 0.0.1 — test/fixedbugs/issue27938.x
module p

struct _ {
    export f: Mutex,
}

struct _ {
    export mutex: Mutex,
}

interface _ = Mutex
