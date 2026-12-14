// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32680b.x
module p

function hash_bytes_raw(b0: byte, b1: byte, b2: byte, b3: byte, b7: byte) -> uint64 {
    return (b0 as uint64) | ((b1 as uint64) << 8) | ((b2 as uint64) << 16) | ((b3 as uint64) << 24)
}

function do_stuff(data: [byte]) -> uint64 {
    return hash_bytes_raw(data[0], data[1], data[2], data[3], data[7])
}
