// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !darwin && !dragonfly && !freebsd && !linux && !netbsd && !openbsd && !solaris && !windows && !zos

// Translated from go1.27.5 src/vendor/golang.org/x/net/nettest/nettest_stub.go
module nettest

function supports_raw_socket() -> boolean {
    return false
}
