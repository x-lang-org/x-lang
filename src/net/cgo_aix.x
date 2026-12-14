// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && !netgo

// X 0.0.1 — src/net/cgo_aix.x
module net

import "C" as c
import unsafe

const CGO_ADDR_INFO_FLAGS = c::ai_canonname

function cgo_nameinfo_ptr(mutable b: [byte], sa: &c::Struct_sockaddr, salen: c::Socklen_t) -> (integer, Error) {
    let (gerrno, err) = c::getnameinfo(sa, c::size_t(salen), (*c::char)((&b[0]) as unsafe::Pointer), c::size_t(b.length()), nil, 0, c::ni_namereqd)
    return (gerrno as integer, err)
}
