// errorcheckwithauto -0 -m -d=inlfuncswithclosures=1
//x:build (386 || amd64 || arm64 || ppc64le || s390x) && !gcflags_noopt
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Similar to inline.go, but only for architectures that can merge loads.

// X 0.0.1 — test/inline_endian.x
module foo

import encoding.binary

// Ensure that simple encoding/binary functions are cheap enough
// that functions using them can also be inlined (issue 42958).
function endian(b: [byte]) -> uint64 {
    return binary::little_endian.uint64(b) + binary::big_endian.uint64(b)
}

function append_little_endian(mutable b: [byte]) -> [byte] {
    b = binary::little_endian.append_uint64(b, 64)
    b = binary::little_endian.append_uint32(b, 32)
    b = binary::little_endian.append_uint16(b, 16)
    return b
}

function append_big_endian(mutable b: [byte]) -> [byte] {
    b = binary::big_endian.append_uint64(b, 64)
    b = binary::big_endian.append_uint32(b, 32)
    b = binary::big_endian.append_uint16(b, 16)
    return b
}
