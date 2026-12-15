// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/sysrand/rand_windows.x
module sysrand

import internal.syscall.windows

function read_inner(b: [byte]) -> Error {
    return windows::process_prng(b)
}
