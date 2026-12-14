// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/nettest/nettest_windows.go
module nettest

import syscall

function supports_raw_socket_inner() -> boolean {
    for af in [syscall::AF_INET, syscall::AF_INET6] {
        let (s, err) = syscall::socket(af, syscall::SOCK_RAW, 0)
        if err != nil {
            continue
        }
        syscall::closesocket(s)
        return true
    }
    return false
}
