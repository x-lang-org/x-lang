// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/sysrand/rand_aix.go
module sysrand

function read_inner(b: [byte]) -> Error {
    return urandom_read(b)
}
