// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cgocallback.go
module runtime

function cgo_panic_internal(p: &byte) {
    panic(gostringnocopy(p))
}
