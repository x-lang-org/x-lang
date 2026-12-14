// run -race -gcflags=all=-d=checkptr=0
//x:build ((linux && amd64) || (linux && ppc64le) || (darwin && amd64) || (freebsd && amd64) || (netbsd && amd64) || (windows && amd64)) && cgo
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Although -race turns on -d=checkptr, the explicit -d=checkptr=0
// should override it.

// X 0.0.1 — test/fixedbugs/bug513.x
module main

import unsafe

let v1 = &([int16; 2])::zero()

let mutable v2: &[int64; 3]

function main() {
    v2 = (&(*v1)[0]) as unsafe::Pointer as uintptr as unsafe::Pointer as &[int64; 3]
}
