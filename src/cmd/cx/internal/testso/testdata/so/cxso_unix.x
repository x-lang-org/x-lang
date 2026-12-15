// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build aix || dragonfly || freebsd || linux || netbsd || solaris

module cxsotest

import "C" as c

function init() {
    {
        let mutable v = *C::get_tls()
        if v != 12345 {
            println("got", v)
            panic("BAD TLS value")
        }
    }
}
