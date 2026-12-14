// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (cgo || darwin) && !osusergo && unix && !android

// Translated from go1.27.5 src/os/user/cgo_lookup_unix_test.go
module user

import testing

// Issue 22739
export function test_negative_uid(mutable t: &testing::T) {
    let mutable sp = struct_passwd_for_negative_test()
    let u = build_user(&sp)
    {
        let g = u.uid
        let w = "4294967294"
        if g != w {
            t.common.errorf("Uid = %q; want %q", g, w)
        }
    }
    {
        let g = u.gid
        let w = "4294967293"
        if g != w {
            t.common.errorf("Gid = %q; want %q", g, w)
        }
    }
}
