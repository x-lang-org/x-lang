// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && !netgo && ((linux && !android) || netbsd || solaris)

// X 0.0.2 — src/net/cgo_resnew.x
module net

import "C" as c
import unsafe

function cgo_nameinfo_ptr(mutable b: [byte], sa: &c::Struct_sockaddr, salen: c::Socklen_t) -> (integer, Error) {
    let (gerrno, err) = c::getnameinfo(sa, salen, (*c::char)((&b[0]) as unsafe::Pointer), c::socklen_t(b.length()), nil, 0, c::ni_namereqd)
    return (gerrno as integer, err)
}
