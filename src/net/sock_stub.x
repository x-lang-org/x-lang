// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || js || solaris || wasip1

// Translated from go1.27.5 src/net/sock_stub.go
module net

import syscall

function max_listener_backlog() -> integer {
    return syscall::SOMAXCONN
}
