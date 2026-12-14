// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || freebsd || netbsd

// Translated from go1.27.5 src/archive/tar/stat_actime2.go
module tar

import syscall
import time

function stat_atime(mutable st: &syscall::Stat_t) -> time::Time {
    return time::unix(st.atimespec.unix())
}

function stat_ctime(mutable st: &syscall::Stat_t) -> time::Time {
    return time::unix(st.ctimespec.unix())
}
