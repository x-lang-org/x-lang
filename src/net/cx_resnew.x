// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx && !netgo && ((linux && !android) || netbsd || solaris)

// X 0.0.3 — src/net/cx_resnew.x
module net

import "C" as c
import unsafe

function cx_nameinfo_ptr(mutable b: [byte], sa: &c::Struct_sockaddr, salen: c::Socklen_t) -> (integer, Error) {
    let (gerrno, err) = c::getnameinfo(sa, salen, (*c::char)((&b[0]) as unsafe::Pointer), c::socklen_t(b.length()), nil, 0, c::ni_namereqd)
    return (gerrno as integer, err)
}
