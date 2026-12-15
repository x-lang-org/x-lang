// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build gccgo

// X 0.0.2 — src/cmd/cgo/internal/test/issue9400/gccgo.x
module issue9400

import runtime
import sync.atomic
import unsafe as _

//x:linkname baton cmd/cgo/internal/test/issue9400.Baton
export let mutable baton: int32

//x:linkname rewind_and_setgid cmd/cgo/internal/test/issue9400.RewindAndSetgid
export function rewind_and_setgid() {
    atomic::store_int32(&baton, 1)
    while atomic::load_int32(&baton) != 0 {
        runtime::gosched()
    }
}
