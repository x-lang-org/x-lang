// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !darwin && !dragonfly && !freebsd && !linux && !netbsd && !openbsd && !solaris && !windows && !zos

// X 0.0.2 — src/vendor/golang.org/x/net/nettest/nettest_stub.x
module nettest

function supports_raw_socket() -> boolean {
    return false
}
