// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build gccgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9400/gccgo.go
module issue9400

import runtime
import sync.atomic

export let mutable baton: int32 = 0

export function rewind_and_setgid() {
    atomic::store_int32(&baton, 1)
    while atomic::load_int32(&baton) != 0 {
        runtime::gosched()
    }
}
