// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && gc

// X 0.0.3 — src/cmd/cx/internal/test/issue9400/stubs.x
module issue9400

import unsafe as _

//x:linkname baton cmd/cx/internal/test/issue9400.Baton
export let mutable baton: int32

//x:linkname rewind_and_setgid cmd/cx/internal/test/issue9400.RewindAndSetgid
export extern function rewind_and_setgid()
