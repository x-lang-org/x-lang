// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/auth/netrc_test.go
module auth

import reflect
import testing

let test_netrc = "\nmachine incomplete\npassword none\n\nmachine api.github.com\n  login user\n  password pwd\n\nmachine incomlete.host\n  login justlogin\n\nmachine test.host\nlogin user2\npassword pwd2\n\nmachine oneline login user3 password pwd3\n\nmachine ignore.host macdef ignore\n  login nobody\n  password nothing\n\nmachine hasmacro.too macdef ignore-next-lines login user4 password pwd4\n  login nobody\n  password nothing\n\ndefault\nlogin anonymous\npassword gopher@golang.org\n\nmachine after.default\nlogin oops\npassword too-late-in-file\n"

export function test_parse_netrc(mutable t: &testing::T) {
    let lines = parse_netrc(test_netrc)
    let want: [NetrcLine] = [NetrcLine { machine: "api.github.com", login: "user", password: "pwd" }, NetrcLine { machine: "test.host", login: "user2", password: "pwd2" }, NetrcLine { machine: "oneline", login: "user3", password: "pwd3" }, NetrcLine { machine: "hasmacro.too", login: "user4", password: "pwd4" }]
    if not reflect::deep_equal(lines, want) {
        t.common.errorf("parseNetrc:\nhave %q\nwant %q", lines, want)
    }
}
