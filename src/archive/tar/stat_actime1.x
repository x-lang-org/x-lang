// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || linux || dragonfly || openbsd || solaris

// X 0.0.1 — src/archive/tar/stat_actime1.x
module tar

import syscall
import time

function stat_atime(mutable st: &syscall::Stat_t) -> time::Time {
    return time::unix(st.atim.unix())
}

function stat_ctime(mutable st: &syscall::Stat_t) -> time::Time {
    return time::unix(st.ctim.unix())
}
