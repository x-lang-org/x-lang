// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd && !arm

// X 0.0.1 — src/runtime/os_freebsd_noauxv.x
module runtime

function archauxv(tag: uintptr, val: uintptr) {
}
