// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/runtime_boring.x
module runtime

import unsafe as _

//x:linkname boring_runtime_arg0 crypto/internal/boring.runtime_arg0
function boring_runtime_arg0() -> string {
    if argslice.length() == 0 {
        return ""
    }
    return argslice[0]
}
