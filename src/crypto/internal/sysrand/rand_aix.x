// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/internal/sysrand/rand_aix.x
module sysrand

function read_inner(b: [byte]) -> Error {
    return urandom_read(b)
}
