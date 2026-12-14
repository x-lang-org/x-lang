// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/sys_solaris.go
module os

import syscall
import unsafe as _

//go:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    return syscall::gethostname()
}
