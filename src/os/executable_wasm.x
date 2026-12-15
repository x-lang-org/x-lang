// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasm

// X 0.0.3 — src/os/executable_wasm.x
module os

import errors
import runtime
import unsafe as _

//x:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    return ("", errors::new("Executable not implemented for " + runtime::GOOS))
}
