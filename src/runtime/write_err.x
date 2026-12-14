// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !android

// X 0.0.1 — src/runtime/write_err.x
module runtime

import unsafe as _

//x:linkname write_err runtime.writeErr
//x:nosplit
function write_err(mutable b: [byte]) {
    if b.length() > 0 {
        write_err_data(&b[0], b.length() as int32)
    }
}
