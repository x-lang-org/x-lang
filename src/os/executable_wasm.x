// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasm

// Translated from go1.27.5 src/os/executable_wasm.go
module os

import errors
import runtime
import unsafe as _

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    return ("", errors::new("Executable not implemented for " + runtime::GOOS))
}
