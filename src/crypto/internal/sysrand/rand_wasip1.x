// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/sysrand/rand_wasip1.x
module sysrand

import syscall

function read_inner(b: [byte]) -> Error {
    return syscall::random_get(b)
}
