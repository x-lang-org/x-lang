// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/cxcallback.x
module runtime

function cx_panic_internal(p: &byte) {
    panic(gostringnocopy(p))
}
