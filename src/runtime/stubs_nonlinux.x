// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !linux

// X 0.0.3 — src/runtime/stubs_nonlinux.x
module runtime

// sbrk0 returns the current process brk, or 0 if not implemented.
function sbrk0() -> uintptr {
    return 0
}
