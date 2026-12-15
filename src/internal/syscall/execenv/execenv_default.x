// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.3 — src/internal/syscall/execenv/execenv_default.x
module execenv

import syscall
import unsafe as _

//x:linkname default internal/syscall/execenv.Default
// default will return the default environment
// variables based on the process attributes
// provided.
// Defaults to syscall.Environ() on all platforms
// other than Windows.
export function default(sys: &syscall::SysProcAttr) -> ([string], Error) {
    return (syscall::environ(), nil)
}
