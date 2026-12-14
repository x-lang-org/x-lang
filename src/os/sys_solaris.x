// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/os/sys_solaris.x
module os

import syscall
import unsafe as _

//x:linkname hostname_inner os.hostname
function hostname_inner() -> (string, Error) {
    return syscall::gethostname()
}
