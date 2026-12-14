// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || js || solaris || wasip1

// X 0.0.1 — src/net/sock_stub.x
module net

import syscall

function max_listener_backlog() -> integer {
    return syscall::SOMAXCONN
}
