// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/vendor/golang.org/x/net/nettest/nettest_windows.x
module nettest

import syscall

function supports_raw_socket_inner() -> boolean {
    for af in (([integer]) { syscall::AF_INET, syscall::AF_INET6 }) {
        let (s, err) = syscall::socket(af, syscall::SOCK_RAW, 0)
        if err != nil {
            continue
        }
        syscall::closesocket(s)
        return true
    }
    return false
}
