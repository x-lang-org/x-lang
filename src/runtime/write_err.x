// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !android

// Translated from go1.27.5 src/runtime/write_err.go
module runtime

import unsafe as _

//go:linkname write_err runtime.writeErr
//go:nosplit
function write_err(mutable b: [byte]) {
    if b.length() > 0 {
        write_err_data(&b[0], b.length() as int32)
    }
}
