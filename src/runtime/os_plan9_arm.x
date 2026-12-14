// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/os_plan9_arm.go
module runtime

function checkgoarm() {
    return
}

//go:nosplit
function cputicks() -> int64 {
    return nanotime()
}
