// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/poll/iovec_solaris.x
module poll

import syscall
import unsafe

//x:linkname new_iovec_with_base internal/poll.newIovecWithBase
function new_iovec_with_base(base: &byte) -> syscall::Iovec {
    return syscall::Iovec { base: base as unsafe::Pointer as &int8 }
}
